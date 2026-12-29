import Foundation

extension Collection where Self: Sendable, Element: Sendable, Index == Int {
    /// `map` with each element worked on at the same time as the others, over the processor's cores,
    /// and the results in order. For work on one line of a page that has nothing to do with the next.
    func mapAtOnce<Result: Sendable>(_ work: @escaping @Sendable (Element) -> Result) -> [Result] {
        // (The debug view follows what's read a line at a time.)
        guard count > 1, ScreenReader.trace == nil, SecondReader.trace == nil else { return map(work) }
        let first = startIndex, results = Results<Result>(count)
        DispatchQueue.concurrentPerform(iterations: count) { step in
            results.set(step, work(self[first + step]))
        }
        return results.all
    }
}

/// Results that come in from several threads, each to its own place.
private final class Results<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Value?]

    init(_ count: Int) { values = Array(repeating: nil, count: count) }

    func set(_ index: Int, _ value: Value) {
        lock.lock()
        values[index] = value
        lock.unlock()
    }

    var all: [Value] { values.compactMap { $0 } }
}
