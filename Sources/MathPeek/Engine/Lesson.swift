import Foundation

/// How a question is done, a move at a time, for the card by the pointer: what to do next, and
/// only then what that comes to. Made from the working, less the plain arithmetic, and with
/// anything that would give a move's result away kept out of its hint.
struct Lesson: Sendable, Hashable {
    struct Move: Sendable, Hashable {
        /// What to do: "Factorise".
        var hint: String
        /// How, if that doesn't give it away: "Find two numbers that multiply to 6 and add to −5."
        var detail: String?
        /// What it comes to, as maths, or in words where there's no maths to show.
        var result: [MathLine]
        var said: String?
        /// How many of the working's steps are done once it is.
        var steps: Int
    }

    /// Where the working is before the first move, if there was arithmetic to do first.
    var start: [MathLine] = []
    var moves: [Move]
    /// Whether it's a sum, which is asked for its answer, and not a question with a method.
    var isSum: Bool

    /// The question, as it was asked, where the sum made from it would say how it's done.
    var question: String?

    /// Nil when there's nothing to learn in it: a sum a calculator does, or one with no working.
    init?(_ solution: Solution) {
        guard !solution.answers.isEmpty, solution.problem.undo == nil else { return nil }
        let named = Self.nameGiven(in: solution)
        let isAsked = Self.isInWords(solution.problem.text)
        isSum = named != nil
        if case .evaluate = solution.problem.kind {
            isSum = !isAsked
            if isAsked { question = solution.problem.text }
        }

        // The numbers there already are: the question's, then what each move came to.
        var known = Self.numbers(in: [solution.question.text, solution.problem.text, solution.task].joined(separator: " "), raised: true)
        let answerLines = solution.answerSets?.flatMap { $0 } ?? solution.answers
        let answers = answerLines.map(Self.end)
        let isNumbered = solution.steps.contains { $0.title == "Number the equations" }
        // What's on the page or the card already. A move that only says it again isn't one.
        var shown: Set<String> = Self.asWritten(solution.question).union(Self.asWritten(solution.problem))
        var knownText = Self.plain(solution.question.text + " " + solution.problem.text)
        var moves: [Move] = []
        // For a lesson of one move, all that can be said short of the answer.
        var fuller: String?
        for (index, step) in solution.steps.enumerated() where !Self.given.contains(step.title) {
            // The answer's been reached: what's left is saying it.
            if !moves.isEmpty, !answerLines.isEmpty, answerLines.allSatisfy({ !shown.isDisjoint(with: Self.asWritten($0)) }) { break }
            let title = Self.withoutLabels(step.asked.title, isNumbered), explanation = Self.withoutLabels(step.asked.how, isNumbered)
            let lines = step.lines.map(Self.once)
            if !lines.isEmpty, lines.allSatisfy({ !shown.isDisjoint(with: Self.asWritten($0)) || Self.isWritten($0, in: solution.problem.text) }) {
                if !moves.isEmpty { moves[moves.count - 1].steps = index + 1 }
                continue
            }
            defer { for line in lines { shown.formUnion(Self.asWritten(line)) } }
            let isArithmetic = Self.arithmetic.contains(step.title) || named.map { ["Get \($0) on its own", "Collect the \($0) terms"].contains(step.title) } ?? false
            // What this move is to find: where its lines end, or with no lines, the numbers its words bring in.
            let ends = step.lines.map(Self.end) + answers
            var found = Self.numbers(in: ends.joined(separator: " ")).subtracting(["0", "1", "2"])
            if step.lines.isEmpty, step.hint?.how == nil { found.formUnion(Self.numbers(in: step.explanation)) }
            found.formUnion(answers.map(Self.plain))
            func givesAway(_ text: String) -> Bool {
                if !Self.numbers(in: text).subtracting(known).subtracting(Self.general(text)).isDisjoint(with: found) { return true }
                let said = Self.plain(text)
                return ends.map(Self.plain).contains { $0.count > 3 && said.contains($0) && !knownText.contains($0) }
            }
            /// The answer can be one of the question's own numbers: the mode, the largest.
            func names(_ text: String) -> Bool {
                let values = answers.map(Self.plain)
                // (Of an equation's numbers, only where it's said to be the answer: "f(−2) = 0", "x = 3". Two numbers that multiply to 3 are fine.)
                if case .solve = solution.problem.kind {
                    let said = Self.plain(text.replacingOccurrences(of: "f(", with: "="))
                    return values.contains { value in value != "0" && said.range(of: "=" + NSRegularExpression.escapedPattern(for: value) + "(?![\\d.])", options: .regularExpression) != nil }
                }
                return !Self.numbers(in: text).subtracting(Self.general(text)).subtracting(["0"]).isDisjoint(with: values.map { $0.hasPrefix("−") ? String($0.dropFirst()) : $0 })
            }
            /// A title can have a number in it that turns up in the result too, "Multiply both sides by 6". Only saying what it comes to gives it away.
            func tells(_ title: String) -> Bool {
                givesAway(title) && (title.contains("=") || title.first?.isNumber == true || title.contains(" is ") || title.contains(" are ")
                    || ends.map(Self.plain).contains { $0.count > 3 && Self.plain(title).contains($0) })
            }

            let sentences = Self.sentences(explanation)
            let told = sentences.filter { !givesAway($0) && !names($0) }
            let kept = sentences.filter { !told.contains($0) }.joined(separator: " ")
            if !isArithmetic, !tells(title) {
                let detail = told.joined(separator: " ")
                let endings = Self.numbers(in: ends.joined(separator: " "))
                fuller = sentences.filter { Self.numbers(in: $0).isDisjoint(with: endings) }.joined(separator: " ")
                // Without maths to show, what it came to is what the working says that the hint didn't.
                let said = step.hint.map { $0.title == nil ? step.explanation : step.title } ?? kept
                moves.append(Move(hint: title, detail: detail.contains { $0.isLetter } ? detail : nil, result: Self.gathered(lines),
                                  said: lines.isEmpty && !said.isEmpty ? said : nil, steps: index + 1))
            } else if !step.lines.isEmpty {
                // Arithmetic is the calculator's: it only moves the working on.
                if moves.isEmpty { start = lines } else {
                    moves[moves.count - 1].result = Self.gathered(lines)
                    moves[moves.count - 1].said = nil
                    moves[moves.count - 1].steps = index + 1
                }
            }
            let now = (step.lines.map(\.text) + [step.explanation]).joined(separator: " ")
            known.formUnion(Self.numbers(in: now, raised: true))
            knownText += " " + Self.plain(now)
        }
        if moves.count == 1, moves[0].detail == nil, let fuller, fuller.contains(where: \.isLetter) {
            moves[0].detail = fuller
            moves[0].said = nil
        }
        guard moves.contains(where: { !Self.isPlain($0) }) else { return nil }
        self.moves = moves
    }

    /// Where the working has got to, with `done` moves made: the last thing found.
    func reached(after done: Int) -> (maths: [MathLine], words: String?) {
        for move in moves.prefix(done).reversed() {
            // (A long list of parts comes down to its last line.)
            if !move.result.isEmpty { return (move.result.count > 3 ? move.result.suffix(1) : move.result, nil) }
            if let said = move.said { return ([], said) }
        }
        return (start.suffix(1), nil)
    }

    /// How many of the working's steps are done with `done` moves made.
    func steps(after done: Int) -> Int { done > 0 && moves.indices.contains(done - 1) ? moves[done - 1].steps : 0 }

    // MARK: The working's own words

    /// Steps that are only arithmetic.
    private static let arithmetic: Set<String> = ["Powers and roots", "Brackets first", "Multiply and divide", "Add and subtract", "Work it out"]
    /// Not something to do: what the picture says, and seeing that the answer's right.
    private static let given: Set<String> = ["From the diagram", "Check", "Number the equations"]

    /// Whether a move is nothing to learn by itself: rounding, putting numbers in, or a fact that's known or isn't.
    private static func isPlain(_ move: Move) -> Bool {
        if move.hint.hasPrefix("Round") || move.hint.hasPrefix("Standard ") { return true }
        guard move.detail == nil else { return false }
        return move.hint.hasPrefix("Put the numbers in") || move.hint == "Put it in" || move.hint == "Put them in" || move.hint.hasPrefix("Use the exact value")
            || move.hint.hasPrefix("Get ") && move.hint.hasSuffix(" on its own")
    }

    /// Whether it's asked in words, "Work out 3/4 + 2/5", or is just the sum.
    private static func isInWords(_ text: String) -> Bool {
        let asking: Set<String> = ["find", "work", "calculate", "evaluate", "simplify", "write", "express", "round", "convert", "estimate",
                                   "what", "how", "increase", "decrease", "show", "give", "change", "state", "share", "divide"]
        let words = text.lowercased().split { !$0.isLetter }.filter { $0.count >= 3 && !functions.contains(String($0)) }
        return words.count > 3 || words.contains { asking.contains(String($0)) }
    }

    private static let functions: Set<String> = ["sin", "cos", "tan", "sec", "cosec", "cot", "log", "arcsin", "arccos", "arctan", "sinh", "cosh", "tanh", "mod", "rad"]

    /// Where a line ends up: what's after its last sign.
    private static func end(of line: MathLine) -> String {
        (line.parts.last.map(Format.text) ?? line.text).components(separatedBy: CharacterSet(charactersIn: "=≈→")).last ?? ""
    }

    /// "KE = ½ × 70 × 8²": a sum with a name in front. The name.
    private static func nameGiven(in solution: Solution) -> String? {
        guard case .solve(let equations, _) = solution.problem.kind, equations.count == 1 else { return nil }
        for (one, other) in [(equations[0].left, equations[0].right), (equations[0].right, equations[0].left)] {
            if case .symbol(let name) = one, other.symbols.isEmpty { return name }
        }
        return nil
    }

    /// The numbers written in some words, each as it's written: "2.5", "−5" as "5". Powers only when they count.
    static func numbers(in text: String, raised counts: Bool = false) -> Set<String> {
        var found: Set<String> = [], number = ""
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9"]
        func close() {
            while number.hasSuffix(".") { number.removeLast() }
            if !number.isEmpty { found.insert(number) }
            number = ""
        }
        for character in text {
            if ("0"..."9").contains(character) || character == "." && !number.isEmpty { number.append(character) }
            else {
                close()
                if counts, let digit = raised[character] { found.insert(String(digit)) }
            }
        }
        close()
        return found
    }

    /// Numbers that belong to a rule and not to the question: "sine repeats every 360°", "multiply by 100".
    private static func general(_ text: String) -> Set<String> {
        var all: Set<String> = []
        for (number, ways) in [("180", ["180°"]), ("360", ["360°"]), ("90", ["90°"]), ("100", ["by 100"]), ("1000", ["by 1000", "is 1000 "]), ("60", ["by 60"])]
        where ways.contains(where: { text.contains($0) }) && !text.contains("= \(number)") { all.insert(number) }
        if text.contains("4ac") { all.insert("4") }
        return all
    }

    /// A line as it could be written, either way round, to see if it's been seen before.
    private static func asWritten(_ line: MathLine) -> Set<String> {
        func spaceless(_ text: String) -> String {
            text.filter { !" \u{2009}\u{00A0}".contains($0) }.replacingOccurrences(of: "½", with: "1/2").replacingOccurrences(of: "1/2×", with: "1/2")
        }
        guard line.parts.count > 1, line.relation == "=" || line.relation == "≈" else { return [spaceless(line.text)] }
        let sides = line.parts.map(Format.text).map(spaceless)
        // (Each step of a chain has been seen too: the answer x = 5 in x = 10/2 = 5.)
        return Set([spaceless(line.text)] + sides.dropFirst().flatMap { ["\(sides[0])=\($0)", "\($0)=\(sides[0])"].map { $0 + (line.suffix ?? "") } })
    }

    /// "Find x if x² = 49" has x² = 49 in it. (Not the end of something longer: 2x = 8 hasn't x = 8.)
    private static func isWritten(_ line: MathLine, in text: String) -> Bool {
        guard line.parts.count == 2 else { return false }
        let words = text.replacingOccurrences(of: "-", with: "−")
        // It has to be the whole of it: 2 = x is only a piece of 2 = x + 2, and x = 3 of 6 − x = 3.
        func isEdge(_ text: Substring, before: Bool) -> Bool {
            let rest = text.trimmingCharacters(in: .whitespaces)
            guard let next = before ? rest.last : rest.first else { return true }
            if ",;:?".contains(next) || next == "." { return true }
            let word = before ? String(rest.reversed().prefix { $0.isLetter }) : String(rest.prefix { $0.isLetter })
            return word.count >= 2 && !functions.contains(word.lowercased()) && !functions.contains(String(word.lowercased().reversed()))
        }
        return asWritten(line).contains { way in
            let spaced = way.map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s*")
            guard let found = words.range(of: spaced, options: .regularExpression) else { return false }
            return isEdge(words[..<found.lowerBound], before: true) && isEdge(words[found.upperBound...], before: false)
        }
    }

    private static func asWritten(_ problem: Problem) -> Set<String> {
        switch problem.kind {
        case .solve(let equations, _): equations.reduce(into: []) { $0.formUnion(asWritten(MathLine($1.left, $1.right))) }
        default: []
        }
    }

    /// "18 = 18" as "18".
    private static func once(_ line: MathLine) -> MathLine {
        guard line.parts.count == 2, line.relation == "=", Format.text(line.parts[0]) == Format.text(line.parts[1]) else { return line }
        return MathLine(parts: [line.parts[0]], suffix: line.suffix)
    }

    /// More than three values of one thing on one line: "x = 30°, 150°, 390°, 510°".
    private static func gathered(_ lines: [MathLine]) -> [MathLine] {
        guard lines.count > 3, let name = lines[0].parts.first.map(Format.text), lines.allSatisfy({ $0.parts.count == 2 && Format.text($0.parts[0]) == name }) else { return lines }
        return [MathLine(parts: [lines[0].parts[0], .symbol(lines.map { Format.text($0.parts[1]) + ($0.suffix ?? "") }.joined(separator: ", "))], relation: lines[0].relation)]
    }

    /// "(1)" is the working's own name for an equation.
    private static func withoutLabels(_ text: String, _ isNumbered: Bool) -> String {
        guard isNumbered else { return text }
        return [("(1)", "the first equation"), ("(2)", "the second equation"), ("(3)", "the third equation")].reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// Without spaces or brackets, to look for one piece of maths in another.
    private static func plain(_ text: String) -> String { text.filter { !" ()\u{2009}\u{00A0}".contains($0) } }

    private static func sentences(_ text: String) -> [String] {
        var all: [String] = [], one = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            one.append(character)
            guard character == ".", index + 1 == characters.count || characters[index + 1] == " " else { continue }
            all.append(one.trimmingCharacters(in: .whitespaces))
            one = ""
        }
        let rest = one.trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? all : all + [rest]
    }
}
