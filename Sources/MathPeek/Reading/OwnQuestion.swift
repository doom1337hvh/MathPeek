import CoreGraphics
import Foundation

/// Whose question something on a page is: "(4) Two fair coins are thrown…" pointed at isn't answered by what "(3) V = …" comes to.
struct OwnQuestion {
    private struct Label {
        var height: CGFloat, left: CGFloat, isLetter: Bool
        /// The number itself, and how it's written: "(#)", "Q#", "#.".
        var number: Int, style: String
        /// "O12", "013": a Q read as a round letter or a nought, in a list with other Qs. (Its number is no surer.)
        var isGuess = false
    }

    private let labels: [Label]
    /// The label of what's pointed at, by its place in `labels`.
    private let own: Int?
    /// The numbers alone, and which is over what's pointed at.
    private let numbers: [Label], ownNumber: Int?

    init(rows: [(text: String, height: CGFloat, left: CGFloat)], pointer: CGPoint) {
        let hasQ = rows.contains { $0.text.range(of: #"^\s*Q\s?\d{1,2}[.):]?\s"#, options: .regularExpression) != nil }
        labels = rows.compactMap { row in
            if hasQ, row.text.range(of: #"^\s*[O0]\d{2}[.):]?\s+\S"#, options: .regularExpression) != nil {
                return Label(height: row.height, left: row.left, isLetter: false, number: 0, style: "Q#", isGuess: true)
            }
            guard let found = row.text.range(of: #"^\s*(?:Q\s?\d{1,2}[.):]?|\(\d{1,2}\)|\d{1,2}[.)]|\([a-h]\))(?=\s|$)"#, options: .regularExpression) else { return nil }
            // (By itself, "(3)", it may be the marks: a question's number has its question beside it.)
            if row.text[found.upperBound...].allSatisfy({ $0 == " " }), !rows.contains(where: { abs($0.height - row.height) <= 8 && $0.left > row.left && $0.text.count > 3 }) { return nil }
            let label = row.text[found].filter { !$0.isWhitespace }
            return Label(height: row.height, left: row.left, isLetter: label.contains { $0.isLowercase }, number: Int(label.filter(\.isNumber)) ?? 0,
                         style: label.replacingOccurrences(of: #"\d+"#, with: "#", options: .regularExpression))
        }.sorted { ($0.height, $0.left) < ($1.height, $1.left) }
        let row = rows.filter { $0.left <= pointer.x + 40 }.min { abs($0.height - pointer.y) < abs($1.height - pointer.y) }
        let place = row.map { CGPoint(x: max(pointer.x, $0.left), y: $0.height) }
        let found = labels, numbered = found.filter { !$0.isLetter }
        own = place.flatMap { Self.owner($0, found) }
        numbers = numbered
        ownNumber = place.flatMap { Self.owner($0, numbered) }
    }

    /// The last label over a place or beside it.
    private static func owner(_ place: CGPoint, _ labels: [Label]) -> Int? {
        let before = labels.indices.filter { labels[$0].height <= place.y + 8 && labels[$0].left <= place.x + 8 }
        guard let nearest = before.map({ labels[$0].height }).max() else { return nil }
        return before.filter { labels[$0].height >= nearest - 8 }.max { labels[$0].left < labels[$1].left }
    }

    /// Whether what's at a place belongs to another question than the one pointed at. (What's before the first
    /// label, and what a numbered question says before its lettered parts, is for all that follows.)
    func isAnothers(_ place: CGPoint) -> Bool {
        guard let own, let other = Self.owner(place, labels), other != own else { return false }
        return !(labels[own].isLetter && !labels[other].isLetter && other < own && !labels[(other + 1)..<own].contains { !$0.isLetter })
    }

    /// Whether a line belongs to a question with another number, going on from the pointed one's as a list's do:
    /// "(5) Make x the subject of…" says nothing about the sum of (6). (A number that starts a line of a
    /// sentence, "…is / 21. Find…", goes on from nothing.)
    func isUnderAnotherNumber(_ place: CGPoint) -> Bool {
        guard let ownNumber else { return false }
        // (Over the first number in view it's the end of a question whose own number is further up, or wasn't read.)
        guard let other = Self.owner(place, numbers) else {
            return isInList && numbers.allSatisfy { place.y < $0.height - 8 }
        }
        return other != ownNumber && goOn(numbers[ownNumber], numbers[other])
    }

    /// Whether another number in view goes on from the pointed question's.
    private var isInList: Bool {
        guard let ownNumber else { return false }
        return numbers.indices.contains { $0 != ownNumber && goOn(numbers[ownNumber], numbers[$0]) }
    }

    private func goOn(_ mine: Label, _ its: Label) -> Bool {
        if mine.style.hasPrefix("Q"), its.style.hasPrefix("Q"), mine.isGuess || its.isGuess { return true }
        guard mine.style == its.style, mine.number != its.number, abs(mine.number - its.number) <= 5 else { return false }
        return abs(mine.height - its.height) <= 8 || (mine.height < its.height) == (mine.number < its.number)
    }

    /// The pointed question's own line without its number, once the other questions are left out: "(6) tan(1.1 rad)"
    /// by itself could be six times that. (With no other question in view, only at the top and before a letter,
    /// "(9) s = vt − ½at²", where it can't be the end of a sentence from the line above.)
    func withoutNumber(_ text: String, at place: CGPoint, isFirst: Bool) -> String {
        guard let ownNumber, numbers[ownNumber].height == place.y, numbers[ownNumber].left == place.x,
              let label = text.range(of: numbers[ownNumber].isGuess ? #"^\s*[O0]\d{2}[.):]?\s+(?=\S)"# : #"^\s*(?:Q\s?\d{1,2}[.):]?|\(\d{1,2}\)|\d{1,2}[.)])\s+(?=\S)"#, options: .regularExpression),
              isInList || (isFirst && text[label.upperBound].isLetter) else { return text }
        return String(text[label.upperBound...])
    }

    /// The lines of the lettered part pointed at, without its letter, where it can be a question by itself: "(c) ⅔ of 36"
    /// in a list of sums with nothing said over (a). Nil where there's only the one, and where it speaks of the others.
    func lettered<Row>(_ rows: [Row], _ line: (Row) -> (text: String, height: CGFloat, left: CGFloat), _ with: (Row, String) -> Row) -> [Row]? {
        guard let own, labels[own].isLetter, labels.filter(\.isLetter).count > 1, let top = labels.map(\.height).min(),
              !rows.contains(where: { line($0).height < top - 8 }) else { return nil }
        let mine = rows.compactMap { row -> Row? in
            let (text, height, left) = line(row)
            guard Self.owner(CGPoint(x: left, y: height), labels) == own else { return nil }
            guard labels[own].height == height, labels[own].left == left else { return row }
            guard let label = text.range(of: #"^\s*\([a-h]\)\s*"#, options: .regularExpression) else { return row }
            return label.upperBound == text.endIndex ? nil : with(row, String(text[label.upperBound...]))
        }
        let words = mine.map { line($0).text }.joined(separator: " ")
        guard !mine.isEmpty, words.range(of: #"(?i)\b(?:hence|parts?|your|above|same|this|these|that|those|its?|also|other|now|therefore|using|use)\b"#, options: .regularExpression) == nil else { return nil }
        return mine
    }
}
