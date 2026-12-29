import Foundation

/// A table of two rows or two columns, read out of a question's lines: what's counted, and how many (or how likely) there are of each.
///
///     Goals 0 1 2 3            Number of pets Frequency
///     Frequency 6 9 3 2        0 8
///                              1 12
///
/// It's only taken when every value has its number, so a cell that was lost on the way can't move the rest along.
struct TableRows {
    enum Heading { case frequency, cumulative, probability, relative }
    enum Cell: Equatable {
        case number(Rational)
        /// 2x is (2, "x").
        case letter(Rational, String)
        case blank
    }

    struct Row {
        /// As it's written: "3", "Red", "0 < t ≤ 5".
        var name: String
        /// The number, where it's one.
        var value: Rational?
        /// A class's ends, and whether each is in it.
        var low: Rational?, high: Rational?, hasLow = false, hasHigh = false
        /// "11-20" of whole numbers.
        var isWhole = false
        var cell: Cell

        var number: Rational? { if case .number(let n) = cell { return n }; return nil }
    }

    /// What the values are of: "Number of pets", "Time, t (minutes)".
    var label: String
    /// What the counts are of: "Frequency", "Number of students".
    var counted: String
    var heading: Heading
    var rows: [Row]
    /// The total the table gives itself.
    var total: Rational?
    /// The question's other lines.
    var rest: [String]

    var isGrouped: Bool { rows.allSatisfy { $0.low != nil || $0.high != nil } }
    var isNumeric: Bool { rows.allSatisfy { $0.value != nil } }

    private static let heads = #"(cumulative frequency|relative frequency|frequency|probability|number of [a-z]+(?: [a-z]+)?|f)(?: ?\([a-z]\))?"#
    private static let cell = #"(?:\d+(?:\.\d+)?(?:/\d+)?|\.\d+|\d*[a-z]|_+|\?|-|\.{3,})"#
    private static let number = #"-?\d+(?:\.\d+)?"#
    private static let element = #"(?:\#(number) ?[<≤] ?[a-zA-Z] ?[<≤] ?\#(number)|[a-zA-Z] ?[<≤] ?\#(number)|\d+(?:\.\d+)? ?(?:-|to) ?\d+(?:\.\d+)?|\#(number))"#

    static func read(_ given: [String]) -> TableRows? {
        // (An x on its own between values, "0.35 x x", can come in as a times sign: a row of values hasn't got one.)
        let lines = parted(given.map { line in line.contains("×") && Words.has("^[A-Z][a-z]+(?: [a-z]+)*(?: ?\\([a-zA-Z]\\))?(?: (?:×|\(cell)))+$", line) ? line.replacingOccurrences(of: "×", with: "x") : line })
        for at in lines.indices {
            if let found = across(lines, at) ?? down(lines, at) ?? inline(lines, at) { return found }
        }
        return nil
    }

    /// A table run on into the lines around it, as text copied off a page can be, put back on lines of its own.
    private static func parted(_ lines: [String]) -> [String] {
        lines.flatMap { line -> [String] in
            var text = line
            text = text.replacingOccurrences(of: #"(?<=[\d.]) (?=(?:Work out|Find|Calculate|What|How|Write down|Estimate|One of|In which|In how)\b)"#, with: "\n", options: .regularExpression)
            guard let m = Words.groups("^(.*?)((?:[A-Z][a-z]+)(?: [a-z]+){0,4}(?: ?\\([^()]*\\))? \(element)(?: \(element))+) ((?:Frequency|Probability|Cumulative frequency) \(cell)(?: \(cell))+)(.*)$", in: text, exact: true) else { return text.components(separatedBy: "\n") }
            return [m[1], m[2], m[3], m[4]].flatMap { $0.components(separatedBy: "\n") }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "." }
        }
    }

    private static func heading(_ words: String) -> Heading {
        let lower = words.lowercased()
        return lower.hasPrefix("cumulative") ? .cumulative : lower.hasPrefix("relative") ? .relative : lower.hasPrefix("probability") ? .probability : .frequency
    }

    private static func cell(_ text: String) -> Cell? {
        if let m = Words.groups(#"^(\d*)([a-z])$"#, in: text, exact: true) { return .letter(m[1].isEmpty ? Rational(1) : Words.value(m[1]) ?? Rational(1), m[2]) }
        if text.isEmpty || text.allSatisfy({ "_?-.".contains($0) }) { return .blank }
        return Words.value(text).map { .number($0) }
    }

    /// A value, a class or a name, with its cell still to come.
    private static func row(_ text: String, _ cell: Cell) -> Row? {
        let words = text.trimmingCharacters(in: .whitespaces)
        if let m = Words.groups("^(\(number)) ?([<≤]) ?([a-zA-Z]) ?([<≤]) ?(\(number))$", in: words), let low = Words.value(m[1]), let high = Words.value(m[5]), low < high {
            return Row(name: "\(m[1]) \(m[2]) \(m[3]) \(m[4]) \(m[5])", low: low, high: high, hasLow: m[2] == "≤", hasHigh: m[4] == "≤", cell: cell)
        }
        if let m = Words.groups("^([a-zA-Z]) ?([<≤]) ?(\(number))$", in: words), let high = Words.value(m[3]) { return Row(name: "\(m[1]) \(m[2]) \(m[3])", high: high, hasHigh: m[2] == "≤", cell: cell) }
        if let m = Words.groups(#"^(\d+(?:\.\d+)?) ?(?:-|to) ?(\d+(?:\.\d+)?)$"#, in: words), let low = Words.value(m[1]), let high = Words.value(m[2]), low < high {
            return Row(name: "\(m[1])–\(m[2])", low: low, high: high, hasLow: true, hasHigh: true, isWhole: low.isInteger && high.isInteger, cell: cell)
        }
        if let value = Words.value(words), words.range(of: "^\(number)$", options: .regularExpression) != nil { return Row(name: words, value: value, cell: cell) }
        guard words.range(of: #"^[A-Za-z][A-Za-z' -]*$"#, options: .regularExpression) != nil else { return nil }
        return Row(name: words, cell: cell)
    }

    // MARK: Across the page

    private static let single: Set<String> = ["colour", "color", "outcome", "number", "score", "result", "letter", "sport", "flavour", "section", "side", "face", "prize", "type", "day", "fruit", "pet", "drink", "subject", "transport", "activity", "animal", "goals", "x", "grade", "age", "mark", "size", "total"]

    private static func across(_ lines: [String], _ at: Int) -> TableRows? {
        guard at + 1 < lines.count, let m = Words.groups("^\(heads):? ((?:\(cell),? )*\(cell))$", in: lines[at + 1]) else { return nil }
        var cells = m[2].replacingOccurrences(of: ",", with: "").split(separator: " ").compactMap { cell(String($0)) }
        guard cells.count >= 2 || (cells.count == 1 && heading(m[1]) == .probability) else { return nil }
        let top = lines[at].replacingOccurrences(of: #"(?<=\d),(?= )"#, with: "", options: .regularExpression)
        var label = "", names: [String] = []
        // Numbers and classes, from the first place where nothing else follows.
        if let found = Words.groups("^([A-Za-z][^\\d<≤]*?(?: ?\\([^()]*\\))?):? ((?:\(element) )+(?:\(element)|Total))$", in: top) {
            label = found[1]
            var rest = found[2]
            var hasTotal = false
            if rest.hasSuffix(" Total") { rest = String(rest.dropLast(6)); hasTotal = true }
            names = Words.every("(?:^|(?<= ))\(element)(?= |$)", in: rest).map { $0[0] }
            guard names.joined(separator: " ") == rest else { return nil }
            if hasTotal { names.append("Total") }
        } else {
            // Names: how many words are the label's own is told by how many numbers there are.
            let words = top.split(separator: " ").map(String.init)
            guard words.allSatisfy({ $0.range(of: #"^[A-Za-z][A-Za-z'-]*$"#, options: .regularExpression) != nil }), let first = words.first?.lowercased() else { return nil }
            if words.count - 1 == cells.count || ((2...3).contains(words.count - cells.count) && heading(m[1]) == .probability && single.contains(first)) { label = words[0]; names = Array(words.dropFirst()) }
            else if words.count - 3 == cells.count, words[1].lowercased() == "of" { label = words[0...2].joined(separator: " "); names = Array(words.dropFirst(3)) }
            else { return nil }
        }
        // One probability short: which one it is has to be told by the question.
        // (Two short, and how the two compare has to be told.)
        if [1, 2].contains(names.count - cells.count), names.count >= 3, heading(m[1]) == .probability { while cells.count < names.count { cells.append(.blank) }; return finish(label, m[1], names, cells, lines, at...(at + 1), isLoose: true) }
        guard cells.count == names.count else { return nil }
        return finish(label, m[1], names, cells, lines, at...(at + 1))
    }

    // MARK: Down the page

    private static func down(_ lines: [String], _ at: Int) -> TableRows? {
        var label = "", counted = "", next = at + 1
        if let m = Words.groups("^([A-Za-z].*?) \(heads)$", in: lines[at]), !Words.has(#"[.?!]|\bshows?\b|\bgives\b"#, m[1]) { (label, counted) = (m[1], m[2]) }
        else if at + 1 < lines.count, let m = Words.groups("^\(heads)$", in: lines[at + 1]), Words.has(#"^[A-Za-z][a-z]*(?: [a-z]+){0,4}(?:, [a-z])?(?: ?\([^()]*\))?$"#, lines[at]) { (label, counted) = (lines[at], m[1]); next = at + 2 }
        else { return nil }
        var names: [String] = [], cells: [Cell] = []
        while next < lines.count {
            if let m = Words.groups("^(\(element)|[A-Za-z][A-Za-z'-]*(?: [A-Za-z'-]+){0,2}) (\(cell))$", in: lines[next]), let one = cell(m[2]) { names.append(m[1]); cells.append(one) }
            else if let m = Words.groups("^(\(element)|[A-Z][a-z]+)$", in: lines[next], exact: true) { names.append(m[1]); cells.append(.blank) } else { break }
            next += 1
        }
        guard names.count >= 2 else { return nil }
        return finish(label, counted, names, cells, lines, at...(next - 1))
    }

    // MARK: In a sentence

    /// "x: 1, 2, 3, 4  f: 5, 8, 4, 3."
    private static func inline(_ lines: [String], _ at: Int) -> TableRows? {
        guard let m = Words.groups(#"(?:^|(?<= ))([a-z]|[A-Z][a-z]+)(?::| =)? ?((?:-?\d+(?:\.\d+)?,? )+-?\d+(?:\.\d+)?)[;,.]? (?:and )?(f|[Ff]requency|[Ff]requencies)(?::| =)? ?((?:\d+,? )+\d+)(?![\d,])\.?"#, in: lines[at], exact: true) else { return nil }
        let names = m[2].replacingOccurrences(of: ",", with: "").split(separator: " ").map(String.init), cells = m[4].replacingOccurrences(of: ",", with: "").split(separator: " ").compactMap { cell(String($0)) }
        guard names.count == cells.count, names.count >= 2 else { return nil }
        var lines = lines
        let left = lines[at].replacingOccurrences(of: m[0], with: " ").trimmingCharacters(in: .whitespaces)
        lines.insert(left, at: at + 1)
        return finish(m[1], "frequency", names, cells, lines, at...at)
    }

    /// Whether the empty cell's place isn't known.
    var isLoose = false

    private static func finish(_ label: String, _ counted: String, _ names: [String], _ cells: [Cell], _ lines: [String], _ used: ClosedRange<Int>, isLoose: Bool = false) -> TableRows? {
        var rows: [Row] = [], total: Rational?
        for (name, cell) in zip(names, cells) {
            if name.lowercased() == "total" { guard case .number(let n) = cell, rows.count == names.count - 1 else { return nil }; total = n; continue }
            guard let one = row(name, cell) else { return nil }
            rows.append(one)
        }
        guard rows.count >= 2, Set(rows.map(\.name)).count == rows.count else { return nil }
        // All numbers, all classes or all names; the numbers going up, and the classes meeting.
        let isNumeric = rows.allSatisfy { $0.value != nil }, isGrouped = rows.allSatisfy { $0.high != nil }
        guard isNumeric || isGrouped || rows.allSatisfy({ $0.value == nil && $0.high == nil }) else { return nil }
        if isNumeric { for (a, b) in zip(rows, rows.dropFirst()) { guard a.value! < b.value! else { return nil } } }
        if isGrouped {
            for (a, b) in zip(rows, rows.dropFirst()) {
                if let low = b.low { guard a.low != nil, a.isWhole == b.isWhole, a.isWhole ? a.high! < low : (a.high! == low && a.hasHigh != b.hasLow) else { return nil } } else { guard a.low == nil, a.high! < b.high! else { return nil } }
            }
            // "1-10, 11-20": each starts one after the last ends.
            if rows[0].isWhole { for (a, b) in zip(rows, rows.dropFirst()) { guard let gap = b.low! - a.high!, gap == Rational(1) else { return nil } } }
        }
        let kind = heading(counted)
        if kind == .frequency || kind == .cumulative { guard rows.allSatisfy({ $0.number == nil || ($0.number!.isInteger && $0.number!.numerator >= 0) }) else { return nil } }
        var rest = Array(lines[..<used.lowerBound])
        rest += lines[(used.upperBound + 1)...]
        return TableRows(label: label.trimmingCharacters(in: CharacterSet(charactersIn: " :,")), counted: counted, heading: kind, rows: rows, total: total, rest: rest.filter { !$0.isEmpty }, isLoose: isLoose)
    }
}
