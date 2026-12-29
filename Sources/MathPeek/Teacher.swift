import Foundation

/// The way to an answer, for the bubble to show a move at a time.
struct BubbleLesson {
    var lesson: Lesson
    /// The question as it was asked.
    var question: String
    /// Whether the bubble starts with the first move, and not with the answer.
    var isFirst: Bool
    /// Told how it went.
    var onUse: (LessonUse) -> Void
    /// Opens the working with the steps from this one on still covered.
    var open: (Int) -> Void
}

enum LessonUse {
    /// Straight to the answer, without time to have tried it.
    case skipped
    /// Took the steps, or a while over the first.
    case followed
    /// Asked for the steps, having been given the answer.
    case asked
}

/// Decides which comes first by the pointer, the steps or the answer, and learns from how that
/// goes. A sum is asked for its answer; a question with a method is worth a go first. An answer
/// that's written there already, or a question asked again, wants checking. And skipping the
/// steps of one kind of question a few times running, or asking for them, changes what that
/// kind starts with.
@MainActor
final class Teacher {
    private let prefs: Preferences
    /// Questions asked lately, and when.
    private var asked: [String: Date] = [:]

    private static let lately: TimeInterval = 30 * 60
    private static let skipsBeforeAnswers = 3

    init(prefs: Preferences) {
        self.prefs = prefs
    }

    /// Nil if there are no steps to show, or they're turned off.
    func lesson(for solution: Solution, question: String, open: @escaping (Int) -> Void) -> BubbleLesson? {
        guard prefs.showsSteps, !DemoStage.isFilming, let lesson = Lesson(solution) else { return nil }
        let topic = Self.topic(of: solution, lesson)
        let question = lesson.question ?? question
        let now = Date()
        asked = asked.filter { now.timeIntervalSince($0.value) < Self.lately }
        // (All of it, not only what's asked for: two circles can both want "the area of the circle".)
        let isAgain = asked.updateValue(now, forKey: solution.problem.text + " " + String(describing: solution.problem.kind)) != nil
        let habit = prefs.stepHabits[topic] ?? 0
        // A sum starts with its answer until its steps are asked for; a question with its steps
        // until they've been skipped a few times running.
        let startsWithSteps = lesson.isSum ? habit > 0 : habit > -Self.skipsBeforeAnswers
        return BubbleLesson(lesson: lesson, question: question, isFirst: startsWithSteps && !isAgain && solution.problem.writtenAnswer == nil,
                            onUse: { [weak self] use in self?.learn(use, topic) }, open: open)
    }

    private func learn(_ use: LessonUse, _ topic: String) {
        switch use {
        case .skipped: prefs.stepHabits[topic] = min(prefs.stepHabits[topic] ?? 0, 0) - 1
        case .followed, .asked: prefs.stepHabits[topic] = 1
        }
    }

    /// What kind of question it is: for one in words, how it starts.
    private static func topic(of solution: Solution, _ lesson: Lesson) -> String {
        switch solution.problem.kind {
        case .worded: break
        case .evaluate where !lesson.isSum: break
        default: if let topic = History.topic(for: solution) { return topic }
        }
        return String(lesson.moves[0].hint.filter { !$0.isNumber })
    }
}
