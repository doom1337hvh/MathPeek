import CoreGraphics
import Foundation

/// Questions in words on a page that's being looked over for what to point out. The solvers are
/// the ones a question that's clicked on gets; what's different is that nobody has said where
/// the question is. So the lines taken for it have to be the whole of it, and all of them read
/// surely: "Work out the mean number of texts." under a table whose other row was taken for
/// something else would have an answer, and the wrong one.
enum PageQuestions {
    /// The lines one question may be written on.
    struct Block: Sendable {
        var lines: [ScreenReader.Line]
        var box: CGRect
        var text: String
    }

    /// `doubted`: the lines with maths in them that only one reader is behind, to be read again
    /// before the answer counts.
    static func answer(to block: Block, among all: [ScreenReader.Line], _ options: ReadOptions) -> (solution: Solution, doubted: [ScreenReader.Line])? {
        guard asks(block.text) else { return nil }
        guard !pointsElsewhere(block.text), !runsOn(block.text), isWhole(block, among: all) else { ScreenReader.trace?("spot: not the whole question “\(block.text)”"); return nil }
        guard !block.lines.contains(where: hasRunOnWord) else { ScreenReader.trace?("spot: words run into maths “\(block.text)”"); return nil }
        let rows = rows(of: block)
        let everything = Asked.pointed(rows, pointer: block.box.midY, across: block.box.minX, whole: true)
        guard !everything.contains(LineMender.unreadable) else { return nil }
        let answer: Solution?, angles = options.angles
        if let lead = solved(everything, angles) {
            // (In the form the words ask for: "Give your answer to 3 significant figures".)
            answer = Asked.answers(after: lead, [], at: [], lefts: [], lines: rows, pointer: block.box.midY, across: block.box.minX, angles: angles).first
        } else {
            // "F = ma. Find F when m = 5 and a = 3.2", "f(x) = 2x − 1. Find f(4)": the maths of the question put together as its words say.
            let own = instructed(rows, options)
            let asked = Asked.answers(own.map { [$0] } ?? [], at: own == nil ? [] : [block.box.midY], lefts: own == nil ? [] : [block.box.minX], primary: 0, lines: rows, pointer: block.box.midY, across: block.box.minX, angles: angles)
            answer = asked.solutions.isEmpty ? nil : asked.solutions[asked.primary]
        }
        guard let answer, isAnswer(answer), !hasLostLimits(answer, block.text) else { ScreenReader.trace?("spot: no answer in words to “\(everything)” | \(answer?.answerText ?? "none")"); return nil }
        return (answer, block.lines.enumerated().filter { !isSettled($1, isFirst: $0 == 0) }.map(\.element))
    }

    /// "Differentiate x²(x − 5)": an instruction and its maths, which are the whole of a line, worked out.
    private static func instructed(_ rows: [(text: String, height: CGFloat, left: CGFloat)], _ options: ReadOptions) -> Solution? {
        guard rows.count == 1 else { return nil }
        let text = rows[0].text.trimmingCharacters(in: .whitespaces), found = ProblemFinder.problems(in: text)
        guard found.count == 1, let problem = found.first, problem.text.prefix(4).allSatisfy(\.isLetter),
              problem.range.lowerBound == 0, problem.range.upperBound >= text.count - 1 else { return nil }
        return ScreenReader.worked(problem.text, options)
    }

    /// What the question asks of some maths in it that was worked out: only its own words have a say,
    /// where the lines round it are other questions with other things to ask.
    static func answer(to block: Block, with solution: Solution, at box: CGRect, among all: [ScreenReader.Line], angles: AngleUnit) -> Solution? {
        guard asks(block.text), !pointsElsewhere(block.text), !runsOn(block.text), isWhole(block, among: all), !block.lines.contains(where: hasRunOnWord) else { return nil }
        let asked = Asked.answers([solution], at: [box.midY], lefts: [box.minX], primary: 0, lines: rows(of: block), pointer: box.midY, across: box.minX, angles: angles)
        guard !asked.solutions.isEmpty, isAnswer(asked.solutions[asked.primary]), !hasLostLimits(asked.solutions[asked.primary], block.text) else { return nil }
        let answer = asked.solutions[asked.primary]
        // (A pair of equations has two answers: one of them on its own came from half of the pair.)
        return answer.answers.count < 2 && block.text.range(of: "simultaneous", options: .caseInsensitive) != nil ? nil : answer
    }

    /// "Evaluate ∫ 2 f(x) dx" asks for a number, so an answer with a constant in it is to an integral that
    /// lost its limits on the way.
    private static func hasLostLimits(_ solution: Solution, _ question: String) -> Bool {
        guard question.contains("∫"), question.range(of: #"\bevaluate\b|\bvalue of\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return false }
        if case .integrate(_, _, nil, nil) = solution.problem.kind { return true }
        return solution.answers.contains { $0.parts.last?.symbols.contains("C") ?? false }
    }

    /// Whether a solution says something the question didn't.
    static func isAnswer(_ solution: Solution) -> Bool {
        guard !solution.answers.isEmpty, solution.problem.writtenAnswer == nil, !ScreenReader.isInTermsOfMisreadDigit(solution, solution.problem.text) else { return false }
        // (One of two equations said over, "x = (4 − 5y)/3", is no answer to the pair of them.)
        if case .solve = solution.problem.kind, !solution.answers.allSatisfy({ $0.parts.last?.symbols.isEmpty ?? false }) { return false }
        func bare(_ text: String) -> String { text.filter { !$0.isWhitespace } }
        // (A question in words is a sum that comes to its answer already: "2", for a median of 2.)
        return !bare(solution.question.text).contains(where: \.isLetter) || bare(solution.answerText) != bare(solution.question.text)
    }

    /// The lines of a question, without its number and its marks.
    static func rows(of block: Block) -> [(text: String, height: CGFloat, left: CGFloat)] {
        carried(block.lines.enumerated().map { index, line in
            var text = Differentiation.withLogs(AsRead.evened(ProblemFinder.withoutMarks(reading(line))))
            // ("20 The mean height of 12 boys": a number with nothing to it is the question's own only before
            // a word that starts a sentence. "15 French students" starts with how many there are.)
            if index == 0, let number = text.range(of: numbering + #"\s*(?:¦\s*)?"#, options: .regularExpression) {
                text.removeSubrange(number)
            }
            return (text, line.box.midY, line.box.minX)
        })
    }

    /// Whether every bit of maths in a line was read the same by two readers, or surely by one.
    private static func isSettled(_ line: ScreenReader.Line, isFirst: Bool) -> Bool {
        line.pieces.enumerated().allSatisfy { place, piece in
            let characters = Array(piece.readings[0])
            return piece.words[0].enumerated().allSatisfy { at, word in
                if word.isSettled { return true }
                let written = String(characters[word.range])
                // (A letter by itself has only its own ink to go by, and that was all accounted for.)
                let letters = written.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?"))
                if word.isChecked, letters.count == 1, letters.first?.isLetter == true { return true }
                return LineMender.isEnglish(written) || isMargin(written) || (isFirst && place == 0 && at == 0 && isLabel(written))
            }
        }
    }

    /// "ande−f": a word with the maths after it run into it, which leaves that maths out of the question.
    private static func hasRunOnWord(_ line: ScreenReader.Line) -> Bool {
        AsRead.evened(reading(line)).range(of: #"(?<![A-Za-z])(?!(?:sin|cos|tan|log)[a-z]?\b)[A-Za-z]{3,}(?:[−+=]|-(?![A-Za-z]{2}))"#, options: .regularExpression) != nil
    }

    /// The question worked out, by the solvers of words in the order a click tries them.
    private static func solved(_ question: String, _ angles: AngleUnit) -> Solution? {
        func worked(_ problem: Problem?) -> Solution? {
            guard let problem = problem.map({ WordProblems.signed($0, for: question) }), let solution = Engine.solve(problem, angles: angles), !solution.answers.isEmpty,
                  !ScreenReader.isInTermsOfMisreadDigit(solution, question) else { return nil }
            return solution
        }
        // (What the readers of whole questions have turned down, about calculus, angles, or statistics and
        // mechanics, isn't one for anything else. An integral is a sum to look at a second time, like any other.)
        if IntegralReading.sum(in: Array(CalculusQuestions.prepared(question))) == nil {
            switch CalculusQuestions.read(question) {
            case .answer(let problem): return Engine.solve(problem, angles: angles).flatMap { $0.answers.isEmpty ? nil : $0 }
            case .nothing: return nil
            case nil: break
            }
        }
        switch WordedTrig.read(question) {
        case .answer(let problem): return Engine.solve(problem, angles: angles)
        case .refused: return nil
        case nil: break
        }
        switch ALevel.read(question, pointedAt: question.split(separator: "\n").last.map(String.init)) {
        case .answer(let problem): return Engine.solve(problem, angles: angles)
        case .refused: return nil
        case nil: break
        }
        let sentences = question.replacingOccurrences(of: "\n", with: " ")
        if let problem = WordProblems.problem(sentences), let solution = Engine.solve(problem, angles: angles), !solution.answers.isEmpty { return solution }
        return worked(Worded.problem(question)) ?? worked(WordedTopics.problem(question))
    }

    /// Whether the line some maths has to itself is a question of its own: numbered, "20. sin(π/2)", in a
    /// list where the one before or after it says for itself what to do. So there's no instruction over
    /// the list that this one would come under ("Which of these are identities?").
    static func isNumberedAlone(at box: CGRect, among all: [ScreenReader.Line]) -> Bool { numberedAlone(at: box, among: all) != nil }

    /// The lines level with some maths, from the question's number on, where it's one of those.
    private static func numberedAlone(at box: CGRect, among all: [ScreenReader.Line]) -> [ScreenReader.Line]? {
        func number(_ text: String) -> (Int, rest: String)? {
            guard let label = text.range(of: #"^\s*(?:Q\s*\d{1,2}[.):]?|\d{1,2}[.):](?!\d)|\(\d{1,2}\))\s*(?:¦\s*)?"#, options: .regularExpression),
                  let value = Int(text[label].filter(\.isNumber)) else { return nil }
            return (value, String(text[label.upperBound...]))
        }
        let level = all.filter { abs($0.box.midY - box.midY) < box.height * 0.5 && $0.box.minX < box.maxX }.sorted { $0.box.minX < $1.box.minX }
        guard let own = number(level.map(reading).joined(separator: " ")) else { return nil }
        let saysForItself = all.contains { line in
            guard let other = number(reading(line)), abs(other.0 - own.0) == 1 else { return false }
            return other.rest.range(of: "^(?:" + sentenceStarts + ")\\b", options: .regularExpression) != nil
        }
        return saysForItself ? level : nil
    }

    /// The lines that have a say in what's asked of some maths, where the question has a number of its own in a
    /// list like that. "In the form 1 : n" and "correct to 2 decimal places" in the question over it or under it
    /// are nothing to do with it.
    static func ownRows(at box: CGRect, among all: [ScreenReader.Line]) -> [(text: String, height: CGFloat, left: CGFloat)]? {
        guard let level = numberedAlone(at: box, among: all) else { return nil }
        let middle = CGPoint(x: box.midX, y: box.midY)
        if let block = numbered(in: all).first(where: { $0.box.contains(middle) }) { return rows(of: block) }
        // (More of it under that, which couldn't be told from another question's: then it isn't known what's asked.)
        let whole = level.map(\.box).reduce(CGRect.null) { $0.union($1) }
        let goesOn = all.contains { line in
            let gap = line.box.minY - whole.maxY, text = reading(line)
            return line.box.midY > whole.maxY && gap < whole.height * 1.6 && !isNumbered(text) && !isLabel(text) && !isBareNumber(text) && !isMargin(text)
        }
        return goesOn ? nil : rows(of: Block(lines: level, box: whole, text: level.map(reading).joined(separator: " ")))
    }

    /// "Estimate the value of 19.8 × 5.13": what a line that starts with an instruction asks of the maths in it,
    /// where that's more than working it out as it stands. Nil where it isn't.
    static func asAsked(_ solution: Solution, at box: CGRect, among all: [ScreenReader.Line], angles: AngleUnit) -> Solution? {
        guard let line = all.first(where: { $0.box.insetBy(dx: 0, dy: -1).contains(CGPoint(x: box.midX, y: box.midY)) }) else { return nil }
        let own = rows(of: Block(lines: [line], box: line.box, text: reading(line)))
        guard own[0].text.range(of: #"^\s*(?:Estimate|Write|Express|Round|Convert|Rationali[sz]e)\b"#, options: .regularExpression) != nil, !runsOn(own[0].text) else { return nil }
        let asked = Asked.answers([solution], at: [box.midY], lefts: [box.minX], primary: 0, lines: own, pointer: box.midY, across: box.minX, angles: angles)
        guard !asked.solutions.isEmpty else { return nil }
        let answer = asked.solutions[asked.primary]
        return answer.answerText != solution.answerText && isAnswer(answer) ? answer : nil
    }

    /// "… When x = 2, y =" with "40. Find y when x = 3" under it: a sentence that stops on its equals sign goes on
    /// with the value at the start of the next line, which isn't the number of a question. (With a letter in it:
    /// "Work out 3 × 4 =" is a sum to do, and what's under it is another.)
    static func stopsOnEquals(_ text: String) -> Bool {
        text.range(of: #"(?<![A-Za-z\d]|\d )[A-Za-z](?![A-Za-z])[^=,]*[=≈]\s*$"#, options: .regularExpression) != nil
            && text.split(separator: " ").filter { $0.count >= 3 && $0.allSatisfy { $0.isLetter || ",.".contains($0) } }.count >= 2
    }

    /// Those values put back on the lines they belong to. (`isDoubted`: lines that nothing is to be taken from.
    /// With another numbered question under the first line, whose words those are isn't settled yet, so they're left.)
    static func carried(_ rows: [(text: String, height: CGFloat, left: CGFloat)], isDoubted: [Bool]? = nil) -> [(text: String, height: CGFloat, left: CGFloat)] {
        guard rows.contains(where: { stopsOnEquals($0.text) }) else { return rows }
        // (The number after another question's, or before it, is a question's.)
        let labels = rows.compactMap { row in
            row.text.range(of: #"^\s*(?:Q\s*|\()?\d{1,2}(?=[.):]?(?:\s|$))"#, options: .regularExpression).flatMap { Int(row.text[$0].filter(\.isNumber)) }
        }
        guard !rows.indices.dropFirst().contains(where: { isNumbered(rows[$0].text) && !stopsOnEquals(rows[$0 - 1].text) }) else { return rows }
        var rows = rows
        for index in rows.indices.dropLast() where stopsOnEquals(rows[index].text) && !(isDoubted?[index + 1] ?? false) {
            // (Not a sum of its own under it, "3 × 4 =", nor "3x + 1": the value and then the end, or a new sentence.)
            guard let value = rows[index + 1].text.range(of: #"^\s*[−-]?£?\d+(?:\.\d+)?\s*(?:[a-zA-Z]{1,3}(?:[²³]|\^\d)?)?(?:[.,](?=\s+[A-Z])|\.?\s*$)"#, options: .regularExpression) else { continue }
            if let number = Int(rows[index + 1].text[value].filter { !" .,".contains($0) }), labels.contains(number - 1) || labels.contains(number + 1) { continue }
            rows[index].text += " " + rows[index + 1].text[value].trimmingCharacters(in: .whitespaces)
            rows[index + 1].text.removeSubrange(value)
        }
        return rows
    }

    /// Words a question starts with, which can't follow a number that's part of it.
    private static let sentenceStarts = "The|This|These|An?|In|On|If|When|Given|Let|Each|Here|There|Work|Find|Solve|Calculate|Simplify|Expand|Factori[sz]e|Differentiate|Integrate|Evaluate|Estimate|Express|Write|Round|Convert|Change|Divide|Share|Make|Rearrange|Rationali[sz]e|Determine|Complete|Use|Show|Prove|State|Give|What|How|Which|One|Two|Three|Four|Five|Six|Seven|Eight|Nine|Ten"

    /// The questions of a numbered page, each with every line from its number down to the next one's:
    /// a table, a list of values, an equation on a line of its own, and what's asked about them.
    static func numbered(in lines: [ScreenReader.Line]) -> [Block] {
        func startsQuestion(_ line: ScreenReader.Line) -> Bool { let text = reading(line); return isNumbered(text) || isLabel(text) }
        let lines = lines.sorted { $0.box.midY < $1.box.midY }
        return lines.indices.compactMap { first -> Block? in
            let label = lines[first]
            guard startsQuestion(label), !isBareNumber(reading(label)) else { return nil }
            let height = label.box.height
            var own = [label]
            for line in lines where line.box != label.box && line.box.midY > label.box.midY - height * 0.5 {
                let isLevel = abs(line.box.midY - label.box.midY) < height * 0.5
                if isMargin(reading(line)) { continue }
                let bottom = own.map(\.box.maxY).max() ?? label.box.maxY
                if line.box.minY - bottom > height * 1.6 { break }
                // (A number by itself out to the right is one of the question's.)
                if isBareNumber(reading(line)), line.box.minX > label.box.minX + height * 1.5 { own.append(line); continue }
                if startsQuestion(line), !stopsOnEquals(own.max { $0.box.midY < $1.box.midY }.map(reading) ?? "") {
                    // The next question; or another beside this one, or a part of it: then there's no saying whose the lines are.
                    if abs(line.box.minX - label.box.minX) < height * 1.5, !isLevel { break }
                    return nil
                }
                guard line.box.minX > label.box.minX - height * 0.5 else { return nil }
                own.append(line)
            }
            guard own.count > 1 else { return nil }
            own.sort { abs($0.box.midY - $1.box.midY) < min($0.box.height, $1.box.height) * 0.5 ? $0.box.minX < $1.box.minX : $0.box.minY < $1.box.minY }
            return Block(lines: own, box: own.map(\.box).reduce(CGRect.null) { $0.union($1) }, text: own.map(reading).joined(separator: " "))
        }
    }

    static func reading(_ line: ScreenReader.Line) -> String { line.pieces.map { $0.readings.first ?? "" }.joined(separator: " ") }

    private static let asking = #"\b(?:work out|find|calculate|solve|simplify|expand|factori[sz]e|differentiate|integrate|evaluate|estimate|express|write|round|convert|change|divide|share|make|rearrange|rationali[sz]e|determine|give|state|complete the square|what|how (?:many|much|long|far|fast)|which|is|are|does)\b"#

    /// Whether something is asked: an instruction, or a question.
    private static func asks(_ text: String) -> Bool {
        text.contains(where: \.isNumber) && text.range(of: asking, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Part of the question is somewhere else: a drawing, or what was worked out before.
    private static func pointsElsewhere(_ text: String) -> Bool {
        text.range(of: #"\b(?:diagrams?|graphs?|figure \d|charts?|pictures?|drawings?|grid|shown|above|hence|part \(?[a-z]\)|previous|opposite|your answers? to|using your|same)\b"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// It stops in the middle: on a comma or a sign, or a word that has something after it.
    private static func runsOn(_ text: String) -> Bool {
        let end = ProblemFinder.withoutMarks(text).trimmingCharacters(in: .whitespaces)
        return end.range(of: #"[,+\-−×÷/(:;]$|\b(?:of|the|a|an|and|or|to|in|by|with|when|for|from|at|its|that|per|than|less|more|between)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// What numbers a question or a part of one: "7.", "(b)", "Q3". A number with nothing to it, "20", is
    /// one before a word that starts a sentence; before anything else it's a row of a table, "5 4".
    private static let label = #"(?:Q(?:uestion)?\s*\d{1,2}[.):]?|\(\d{1,2}\)|\d{1,2}[.):](?!\d)|\(?[A-Ha-h]\)|\([ivx]{1,4}\))"#
    private static let numbering = #"^\s*(?:\#(label)(?:\s*\(?[a-z]\))?|\d{1,2}(?=\s+(?:¦|(?:\#(sentenceStarts))\b)))"#

    private static func isNumbered(_ text: String) -> Bool { text.range(of: numbering + #"\s*\S"#, options: .regularExpression) != nil }
    private static func isLabel(_ text: String) -> Bool { text.range(of: #"^\s*(?:\#(label)(?:\s*\(?[a-z]\))?|\d{1,2})\s*$"#, options: .regularExpression) != nil }
    private static func isBareNumber(_ text: String) -> Bool { text.range(of: #"^\s*\d{1,2}\s*$"#, options: .regularExpression) != nil }
    /// "[2 marks]", "(3)", and the dots an answer goes on.
    private static func isMargin(_ text: String) -> Bool {
        text.range(of: #"^\s*(?:[\[(]\s*(?:total\s*)?\d{1,2}\s*(?:m\w*)?\s*[\])]?|[._…·\-–—\s]+)\s*$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Whether there's nothing set close to these lines that could belong with them: every line
    /// near enough to be read on from them, or to them, starts another question or is only a number, its marks or an answer line.
    private static func isWhole(_ block: Block, among all: [ScreenReader.Line]) -> Bool {
        let own = block.lines, box = block.box
        let height = own.map(\.box.height).min() ?? box.height
        for other in all where !own.contains(where: { $0.box == other.box }) {
            let text = reading(other)
            let level = min(other.box.maxY, box.maxY) - max(other.box.minY, box.minY)
            if level > min(other.box.height, height) * 0.4 {
                let gap = max(other.box.minX - box.maxX, box.minX - other.box.maxX)
                guard gap < height * 3 else { continue }
                if isMargin(text) || (isLabel(text) && other.box.midX < box.minX) { continue }
                return false
            }
            guard other.box.minX < box.maxX, box.minX < other.box.maxX else { continue }
            let below = other.box.minY - box.maxY, above = box.minY - other.box.maxY
            if below > -height * 0.5, below < height * 1.1 {
                if isMargin(text) || isNumbered(text) { continue }
                return false
            }
            if above > -height * 0.5, above < height * 1.1 {
                if isMargin(text) || isNumbered(reading(own[0])) { continue }
                return false
            }
        }
        return true
    }
}
