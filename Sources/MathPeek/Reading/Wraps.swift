import CoreGraphics
import Foundation

/// Maths too long for its line, going on under it: "Find the gradient of the line 5y = 10" and "− 3x",
/// "5 × 9.8 × sin 30° − 0.2 × 5 =" and "5a". Read as two lines, the first is a different sum.
extension ScreenReader {
    static func rejoined(_ lines: [Line]) -> [Line] {
        func text(_ line: Line) -> String { line.pieces.compactMap(\.readings.first).joined(separator: " ").trimmingCharacters(in: .whitespaces) }
        func matches(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        let written = lines.map(text), signed = #"^(?:[-−–] |[+×÷] ?)(?=[-−]?[\d.(√∛π]|[a-z](?![a-z]))"#
        var result = lines, gone: Set<Int> = []
        for (index, line) in lines.enumerated() where !line.isLabel {
            let goesOn = matches(written[index], signed)
            // (On its own after an equals sign, only what an equation ends with: a number could be its answer, written in.)
            let isTerm = matches(written[index], #"^[-−–]?\d*(?:\.\d+)?[a-z](?:\^\d)?[.,]?$"#), isOperand = matches(written[index], #"^[-−–]?(?:[\d.(√∛π]|[a-z](?![a-z]))"#)
            guard goesOn || isTerm || isOperand else { continue }
            let tall = line.box.height
            let over = lines.indices.filter { other in
                let box = lines[other].box
                return other != index && !lines[other].isLabel && !gone.contains(other) && box.midY < line.box.minY && line.box.minY - box.maxY < min(tall, box.height) * 0.9
                    && abs(box.minX - line.box.minX) < tall * 1.2 && box.width > line.box.width * 1.2 && max(box.height, tall) < min(box.height, tall) * 1.7
            }.max { lines[$0].box.midY < lines[$1].box.midY }
            guard let over, let last = lines[over].pieces.last, let first = line.pieces.first else { continue }
            let above = written[over], end = above.split(separator: " ").last.map(String.init) ?? ""
            if goesOn {
                // (Not two numbers one over the other to be added up, nor a list with a dash before each thing in it.)
                guard matches(above, #"[=+×÷]| [-−] |[A-Za-z]{3,} "#), matches(end, #"^(?:[^A-Za-z]*\d[^A-Za-z]{0,3}[a-z]?|.*[)²³π°]|[-−]?\d*[a-z](?:\^\(?[-−\d]+\)?)?)$"#),
                      !lines.indices.contains(where: { other in
                          other != index && matches(written[other], signed) && abs(lines[other].box.minX - line.box.minX) < tall * 0.8 && abs(lines[other].box.midY - line.box.midY) < tall * 4
                      }) else { continue }
            } else if isTerm, end.hasSuffix("=") {
                guard !matches(above, #"\b[a-z]\b ?="#) else { continue }
            } else {
                guard matches(above, #"[\d)a-zπ²³] ?[+−×÷]$"#), above.count > 6 else { continue }
            }
            // The two read as one, each way the first was read and each way the second was.
            var readings: [String] = [], words: [[Word]] = []
            for (a, b) in [(0, 0)] + last.readings.indices.dropFirst().map({ ($0, 0) }) + first.readings.indices.dropFirst().map({ (0, $0) }) {
                let shift = last.readings[a].count + 1
                readings.append(last.readings[a] + " " + first.readings[b])
                words.append(last.words[a] + first.words[b].map { word in
                    var moved = word
                    moved.range = (word.range.lowerBound + shift)..<(word.range.upperBound + shift)
                    return moved
                })
            }
            let tallest = [last.tall, first.tall].compactMap { $0 }.min()
            let whole = Piece(readings: readings, words: words, box: last.box.union(first.box), tall: tallest, isFlattened: last.isFlattened || first.isFlattened)
            result[over].pieces = Array(lines[over].pieces.dropLast()) + [whole] + line.pieces.dropFirst()
            result[over].box = lines[over].box.union(line.box)
            gone.insert(index)
        }
        return result.indices.filter { !gone.contains($0) }.map { result[$0] }
    }
}
