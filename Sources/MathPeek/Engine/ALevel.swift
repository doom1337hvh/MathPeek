import Foundation

/// A-level statistics and mechanics asked in words, each kind in a file of its own. They're tried before the other kinds, on every
/// line of the part pointed at: most of them turn on a line of notation (X ~ B(10, 0.3)) that isn't a sentence.
enum ALevel {
    enum Reading: Sendable {
        case answer(Problem)
        /// One of these questions, with something in it that isn't accounted for: nothing else is to answer the part of it that it knows.
        case refused
    }

    static func read(_ input: String) -> Reading? { known.value(for: input) { reading(input) } }

    /// The same for a part of a page, with the line of it that's pointed at. Where that line asks for something by itself ("Integrate sin 2x")
    /// and the rest is a question without it, two questions ran together, and this isn't the one that's meant.
    static func read(_ part: String, pointedAt line: String?) -> Reading? {
        guard let found = read(part) else { return nil }
        guard let line, part != line, line.range(of: PaperText.asking + #"|\b(?:solve|simplify|expand|factorise|differentiate|integrate|convert|round|write)\b|=\s*\??$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return found }
        var others = part.components(separatedBy: "\n")
        guard let place = others.firstIndex(of: line), others.count > 1 else { return found }
        others.remove(at: place)
        return read(others.joined(separator: "\n")) == nil ? found : nil
    }

    private static let known = Memo<Reading?>()

    private static let kinds: [@Sendable (String) -> Problem?] = [
        { NamedSums.problem($0) }, { Arrangements.problem($0) }, { Catching.problem($0) }, { Intervals.problem($0) }, { StraightLine.problem($0) }, { Stretches.problem($0) }, { ThenSteady.problem($0) }, { HeightAtSpeed.problem($0) }, { Chances.problem($0) }, { PlaneVectors.problem($0) }, { VectorMotion.problem($0) },
        { ChangingMotion.problem($0) }, { Turning.problem($0) }, { Projected.problem($0) }, { Forces.problem($0) }, { ForceWords.problem($0) },
    ]

    private static func reading(_ input: String) -> Reading? {
        guard input.count >= 3, input.count <= 1500 else { return nil }
        for kind in kinds { if let problem = kind(input) { return .answer(problem) } }
        // An amount that's only a letter, asked for by it.
        if let problem = LetterWords.problem(input, by: { text in for kind in kinds { if let problem = kind(text) { return problem } }; return nil }) { return .answer(problem) }
        switch GivenFormula.read(input) {
        case .answer(let problem)?: return .answer(problem)
        case .cannot?: return .refused
        case nil: break
        }
        // (A GCSE question with the same words in it, and every one of its numbers used, is the science reader's.)
        if StraightLine.isItsKind(input) { return Science.problem(input).map { .answer($0) } ?? .refused }
        return Chances.isItsKind(input) ? .refused : nil
    }
}
