import Foundation

/// What a pure function made of a piece of text, kept for the next time it's asked: one read of a
/// screen looks at the same line many times over.
final class Memo<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var known: [String: Value] = [:]

    func value(for key: String, _ make: () -> Value) -> Value {
        lock.lock()
        if let found = known[key] { lock.unlock(); return found }
        lock.unlock()
        let made = make()
        lock.lock()
        if known.count > 3000 { known.removeAll() }
        known[key] = made
        lock.unlock()
        return made
    }
}

/// Regular expressions, each built once: building one takes far longer than using it, and a
/// read goes through hundreds.
enum Patterns {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var built: [String: NSRegularExpression] = [:]

    static func expression(pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression? {
        let key = options.isEmpty ? pattern : "\(options.rawValue) " + pattern
        lock.lock()
        defer { lock.unlock() }
        if let known = built[key] { return known }
        guard let new = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        // (Patterns with a question's own numbers in them would pile up for ever.)
        if built.count > 4000 { built.removeAll() }
        built[key] = new
        return new
    }
}

/// Looking for a pattern in a string, with the pattern kept once it's built. These stand in for
/// Foundation's methods of the same names throughout MathPeek, which build it afresh every time.
extension String {
    func range(of pattern: String, options: String.CompareOptions) -> Range<String.Index>? {
        guard let regex = Patterns.kept(pattern, options) else {
            return Range((self as NSString).range(of: pattern, options: options), in: self)
        }
        return regex.firstMatch(in: self, range: NSRange(startIndex..., in: self)).flatMap { Range($0.range, in: self) }
    }

    func replacingOccurrences(of pattern: String, with replacement: String, options: String.CompareOptions) -> String {
        let all = NSRange(startIndex..., in: self)
        guard let regex = Patterns.kept(pattern, options) else {
            return (self as NSString).replacingOccurrences(of: pattern, with: replacement, options: options, range: all)
        }
        return regex.stringByReplacingMatches(in: self, range: all, withTemplate: replacement)
    }
}

extension Substring {
    func range(of pattern: String, options: String.CompareOptions) -> Range<Substring.Index>? {
        let text = String(self)
        guard let found = text.range(of: pattern, options: options) else { return nil }
        let from = text.utf16.distance(from: text.startIndex, to: found.lowerBound), length = text.utf16.distance(from: found.lowerBound, to: found.upperBound)
        let start = utf16.index(startIndex, offsetBy: from)
        return start..<utf16.index(start, offsetBy: length)
    }
}

extension Patterns {
    /// The expression for a search, or nil if it isn't for a pattern, or is one of the kinds left
    /// to Foundation (from the end, or only at the start).
    fileprivate static func kept(_ pattern: String, _ options: String.CompareOptions) -> NSRegularExpression? {
        guard options.contains(.regularExpression), options.isSubset(of: [.regularExpression, .caseInsensitive]) else { return nil }
        return expression(pattern: pattern, options: options.contains(.caseInsensitive) ? .caseInsensitive : [])
    }
}
