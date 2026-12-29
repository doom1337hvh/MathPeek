import Foundation

/// Rounding the way it's taught: on the digits as they're written, a 5 going up. A computer's
/// 1.005 is a hair under 1.005, and rounded as it stands gives 1.00; written out first, it
/// gives 1.01. The noughts that show how accurate an answer is are kept: 19.96 to 1 decimal
/// place is 20.0.
enum RoundedNumber {
    /// A number's digits as they'd be written down, without the noise after the twelfth.
    static func digits(_ value: Double) -> Decimal { Decimal(string: String(format: "%.12g", value), locale: nil) ?? Decimal(value) }

    /// To so many places after the point; fewer than none is to the nearest 10, 100, 1000…
    static func places(_ value: Double, _ places: Int) -> Decimal { cut(digits(value), places, .plain) }

    /// Cut off after so many places, however big the next digit is.
    static func truncated(_ value: Double, _ places: Int) -> Decimal { cut(digits(value), places, value < 0 ? .up : .down) }

    private static func cut(_ value: Decimal, _ places: Int, _ mode: NSDecimalNumber.RoundingMode) -> Decimal {
        // (Away from nought for a half below nought too: −2.5 is −3.)
        var from = value < 0 && mode == .plain ? -value : value, to = Decimal()
        NSDecimalRound(&to, &from, places, mode)
        return value < 0 && mode == .plain ? -to : to
    }

    /// How many places after the point so many significant figures of a number come to.
    static func places(ofFigures figures: Int, in value: Double) -> Int {
        guard value != 0 else { return max(figures - 1, 0) }
        func first(_ value: Double) -> Int {
            // (From the digits, not a logarithm, which can fall just the wrong side of a power of ten.)
            let written = String(format: "%.11e", abs(value))
            return Int(written.split(separator: "e").last ?? "0") ?? 0
        }
        let count = figures - 1 - first(value)
        // 9.996 to 3 figures is 10.0: rounding up made another digit in front.
        let rounded = NSDecimalNumber(decimal: places(value, count)).doubleValue
        return rounded == 0 ? count : min(count, figures - 1 - first(rounded))
    }

    /// Written out with every place it was rounded to.
    static func text(_ value: Decimal, places: Int) -> String {
        let written = String(format: "%.\(max(places, 0))f", NSDecimalNumber(decimal: value).doubleValue)
        return written.replacingOccurrences(of: "-", with: "−")
    }

    static func text(_ value: Double, places count: Int) -> String { text(places(value, count), places: count) }
    static func text(_ value: Double, figures: Int) -> String { text(value, places: places(ofFigures: figures, in: value)) }

    /// The exact fraction a decimal is, where it stops after a few places: 0.125 is 1/8. (A
    /// computer's 0.125 worked out from 12.5 ÷ 100 has forgotten that.)
    static func exact(_ value: Double) -> Rational? {
        let written = String(format: "%.12g", value)
        guard !written.contains("e") else { return nil }
        let isNegative = written.hasPrefix("-"), body = isNegative ? String(written.dropFirst()) : written
        // (Twelve figures long: cut off there, not finished.)
        guard body.filter(\.isNumber).drop(while: { $0 == "0" }).count <= 10, let size = Rational.parse(body) else { return nil }
        return isNegative ? size.negated : size
    }
}
