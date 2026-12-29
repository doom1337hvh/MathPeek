import CoreGraphics
import Foundation

/// The numbers questions start with, told from the maths and the words after them: "(7) 3⁴ ÷ 3²",
/// "14. 10% of 50", "Q21 6 × 7", and "12 3/10 × 2/9" under "11 Expand…". Each becomes a line of its
/// own, so that where one question ends and the next starts is known whatever way they're numbered,
/// and no sum has its question's number in it.
extension ScreenReader {
    private enum LabelStyle { case round, half, dot, named, bare }

    private struct Label {
        var line: Int
        var number: Int
        var style: LabelStyle
        /// How many characters, and words, of the line's first piece it is.
        var length: Int, words: Int
        var box: CGRect
        /// What comes after it on its line.
        var rest: String
        var gap: CGFloat
        /// "Q 3", not "Q3".
        var isSpaced = false
    }

    static func itemised(_ lines: [Line]) -> [Line] {
        let labels = lines.indices.compactMap { label(of: lines[$0], at: $0) }
        guard !labels.isEmpty else { return lines }
        /// The numbers that go on from each other down the page, lined up at one side or the other.
        func follows(_ a: Label, _ b: Label) -> Bool {
            let (upper, lower) = a.number < b.number ? (a, b) : (b, a)
            let tall = min(a.box.height, b.box.height)
            return a.style == b.style && (1...2).contains(lower.number - upper.number) && lower.box.midY - upper.box.midY > tall * 0.8
                && (abs(a.box.minX - b.box.minX) < tall * 0.7 || abs(a.box.maxX - b.box.maxX) < tall * 0.5)
        }
        var isLabel: [Int: Label] = [:]
        let left = lines.map(\.box.minX).min() ?? 0
        for (index, item) in labels.enumerated() {
            var chain: Set<Int> = [index], next = [index]
            while let current = next.popLast() {
                for other in labels.indices where !chain.contains(other) && follows(labels[current], labels[other]) { chain.insert(other); next.append(other) }
            }
            let startsWithWord = item.rest.range(of: #"^[A-Z](?:[a-z]+|[a-z]* [a-z])"#, options: .regularExpression) != nil
            // Something to work out, or say: not a row of a table, "2 9" under "1 7".
            func isQuestion(_ rest: String) -> Bool { rest.contains { $0.isLetter || "+-−×÷=/√^%π²³<>≤≥".contains($0) } }
            if item.rest.isEmpty {
                // By itself: where there's something beside it, or it's at the edge of the page.
                guard chain.count >= 2, item.style != .bare || chain.contains(where: { isQuestion(labels[$0].rest) }) else { continue }
                let isBeside = lines.indices.contains { other in
                    other != item.line && lines[other].box.minX > item.box.maxX
                        && min(lines[other].box.maxY, item.box.maxY) - max(lines[other].box.minY, item.box.minY) > item.box.height * 0.4
                }
                guard isBeside || item.box.minX < left + item.box.height * 1.5 else { continue }
            } else {
                // ("(12) × 3", "4. = 7": part of a sum.)
                guard isQuestion(item.rest), item.rest.range(of: #"^(?:[-−+×÷*/=^·.,:;)%°]|[xX] )"#, options: .regularExpression) == nil else { continue }
                // ("14 (b)": the next part of a question, which is known by its letter.)
                if item.style != .round, item.rest.range(of: #"^\(?[a-z]\)"#, options: .regularExpression) != nil { continue }
                switch item.style {
                // ("Q 3 × 4": a magnifier in front of a sum, not question 3.)
                case .named: guard chain.count >= 2 || startsWithWord || !item.isSpaced else { continue }
                case .round, .half: guard chain.count >= 2 || startsWithWord || item.gap > item.box.height * 0.2 else { continue }
                case .dot: guard chain.count >= 2 || startsWithWord || item.gap > item.box.height * 0.35 else { continue }
                case .bare:
                    let others = chain.map { labels[$0] }
                    guard others.count >= 2, others.allSatisfy({ $0.rest.isEmpty || isQuestion($0.rest) }),
                          others.count >= 3 || others.contains(where: { $0.rest.range(of: #"^[A-Z][a-z]+ "#, options: .regularExpression) != nil }) else { continue }
                }
            }
            if chain.count < 2 {
                // ("x/4 + 3. Find …": what comes straight after something on the same row; "A(−1, ⏎ 4) and
                // B(3, −8)": what closes a bracket on the line above.)
                let isRunOn = lines.indices.contains { other in
                    guard other != item.line else { return false }
                    let box = lines[other].box, gap = item.box.minX - box.maxX
                    return min(box.maxY, item.box.maxY) - max(box.minY, item.box.minY) > item.box.height * 0.4 && gap > -item.box.height && gap < item.box.height * 2.5
                }
                guard !isRunOn else { continue }
                // ("When x = 2, y = ⏎ 40. Find y when x = 3": the value a sentence stopped before, not question 40.)
                if item.style == .dot, let over = lines.filter({ $0.box.midY < item.box.minY && item.box.minY - $0.box.maxY < item.box.height * 1.5 && $0.box.minX < item.box.maxX }).max(by: { $0.box.midY < $1.box.midY }),
                   PageQuestions.stopsOnEquals(over.pieces.compactMap(\.readings.first).joined(separator: " ")) { continue }
            }
            if item.style == .half, let over = lines.filter({ $0.box.midY < item.box.minY && item.box.minY - $0.box.maxY < item.box.height * 1.5 }).max(by: { $0.box.midY < $1.box.midY }) {
                let above = over.pieces.compactMap(\.readings.first).joined(separator: " ")
                guard above.filter({ $0 == "(" }).count <= above.filter({ $0 == ")" }).count else { continue }
            }
            isLabel[item.line] = item
        }
        guard !isLabel.isEmpty else { return lines }
        return lines.enumerated().flatMap { index, line -> [Line] in
            guard let label = isLabel[index], let first = line.pieces.first else { return [line] }
            let number = Piece(readings: ["Q\(label.number)"], words: [[Word(range: 0..<("Q\(label.number)").count, box: label.box, isChecked: true)]], box: label.box, tall: first.tall)
            let own = Line(pieces: [number], box: label.box, isLabel: true)
            // What's after it: the readings of the first piece without its first words, then the other pieces.
            var pieces: [Piece] = []
            var readings: [String] = [], words: [[Word]] = []
            for (reading, list) in zip(first.readings, first.words) {
                let characters = Array(reading), after = list.filter { $0.box.midX > label.box.maxX }
                guard let start = after.map(\.range.lowerBound).min(), let end = after.map(\.range.upperBound).max(), end <= characters.count else { continue }
                let text = String(characters[start..<end])
                guard !readings.contains(text) else { continue }
                readings.append(text)
                words.append(after.map { word in
                    var moved = word
                    moved.range = (word.range.lowerBound - start)..<(word.range.upperBound - start)
                    return moved
                })
            }
            if !readings.isEmpty {
                let ink = words[0].reduce(CGRect.null) { $0.union($1.box) }
                pieces.append(Piece(readings: readings, words: words, box: CGRect(x: ink.minX, y: first.box.minY, width: max(first.box.maxX - ink.minX, ink.width), height: first.box.height),
                                    tall: first.tall, isFlattened: first.isFlattened))
            }
            pieces += line.pieces.dropFirst()
            guard !pieces.isEmpty else { return [own] }
            return [own, Line(pieces: pieces, box: pieces.reduce(CGRect.null) { $0.union($1.box) })]
        }
    }

    /// The number a line starts with, if it could be a question's.
    private static func label(of line: Line, at index: Int) -> Label? {
        guard let piece = line.pieces.first, let words = piece.words.first, !words.isEmpty,
              // (A 6 in brackets is often read as the Russian letter that looks like one.)
              let reading = piece.readings.first?.replacingOccurrences(of: "б", with: "6") else { return nil }
        let styles: [(LabelStyle, String)] = [(.round, #"^\(\d{1,2}\)(?=\s|$)"#), (.half, #"^\d{1,2}\)(?=\s|$)"#), (.dot, #"^\d{1,2}\.(?=\s|$)"#),
                                              (.named, #"^(?:Q(?:uestion)? ?\d{1,2}|[O0]\d{2})[.:)]?(?=\s|$)"#), (.bare, #"^\d{1,2}(?=\s|$)"#)]
        for (style, pattern) in styles {
            guard let range = reading.range(of: pattern, options: .regularExpression) else { continue }
            let written = reading[range], length = written.count
            // (Q read as O or 0: "O14", "014".)
            let digits = written.first == "O" || (style == .named && written.first == "0") ? String(written.dropFirst()) : String(written)
            guard let number = Int(digits.filter(\.isNumber)), number >= 1 else { return nil }
            let own = words.filter { $0.range.upperBound <= length }
            guard !own.isEmpty, own.map(\.range.upperBound).max() == length else { return nil }
            let box = own.reduce(CGRect.null) { $0.union($1.box) }
            let after = words.filter { $0.range.lowerBound >= length }.map(\.box.minX).min() ?? line.pieces.dropFirst().first?.box.minX
            let rest = ([String(reading[range.upperBound...])] + line.pieces.dropFirst().compactMap(\.readings.first)).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            return Label(line: index, number: number, style: style, length: length, words: own.count, box: box, rest: rest, gap: (after ?? box.maxX) - box.maxX, isSpaced: written.hasPrefix("Q "))
        }
        return nil
    }
}
