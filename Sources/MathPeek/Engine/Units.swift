import Foundation

/// What an amount is measured in: units multiplied and divided, like km/h or J/kg °C. Knows how the units of
/// science and everyday measures are written (symbols, words, "per", raised negative powers), what each is
/// made of, and how many of one make another.
struct Measure: Hashable, Sendable {
    struct Part: Hashable, Sendable {
        var symbol: String
        var power: Int
    }

    var parts: [Part]

    init(_ parts: [Part]) {
        // The same unit twice is that unit with the powers added: m × m is m².
        var joined: [Part] = []
        for part in parts {
            if let place = joined.firstIndex(where: { $0.symbol == part.symbol }) { joined[place].power += part.power } else { joined.append(part) }
        }
        self.parts = joined.filter { $0.power != 0 }
    }

    init(_ symbol: String, _ power: Int = 1) { self.init([Part(symbol: symbol, power: power)]) }

    static let none = Measure([])

    // MARK: What units are made of

    /// Each unit in terms of the ones nothing simpler is behind: kilograms, metres, seconds, amps, kelvin and moles.
    /// Miles, years and money are kept apart, since what they come to in the others is never taken as known.
    private static let made: [String: (of: [String: Int], size: Double)] = {
        let length = ["m": 1], area = ["m": 3], energy = ["kg": 1, "m": 2, "s": -2], power = ["kg": 1, "m": 2, "s": -3], force = ["kg": 1, "m": 1, "s": -2]
        let volts = ["kg": 1, "m": 2, "s": -3, "A": -1], ohms = ["kg": 1, "m": 2, "s": -3, "A": -2], charge = ["A": 1, "s": 1], pressure = ["kg": 1, "m": -1, "s": -2]
        return [
            "m": (length, 1), "km": (length, 1000), "cm": (length, 0.01), "mm": (length, 0.001), "μm": (length, 1e-6), "nm": (length, 1e-9), "dm": (length, 0.1), "pm": (length, 1e-12),
            "kg": (["kg": 1], 1), "g": (["kg": 1], 0.001), "mg": (["kg": 1], 1e-6), "μg": (["kg": 1], 1e-9), "tonnes": (["kg": 1], 1000),
            "s": (["s": 1], 1), "ms": (["s": 1], 0.001), "μs": (["s": 1], 1e-6), "ns": (["s": 1], 1e-9), "min": (["s": 1], 60), "h": (["s": 1], 3600), "days": (["s": 1], 86400), "weeks": (["s": 1], 604800),
            "years": (["year": 1], 1), "months": (["month": 1], 1),
            "A": (["A": 1], 1), "mA": (["A": 1], 0.001), "μA": (["A": 1], 1e-6), "kA": (["A": 1], 1000),
            "V": (volts, 1), "mV": (volts, 0.001), "kV": (volts, 1000), "MV": (volts, 1e6),
            "Ω": (ohms, 1), "kΩ": (ohms, 1000), "MΩ": (ohms, 1e6),
            "C": (charge, 1), "mC": (charge, 0.001), "μC": (charge, 1e-6), "nC": (charge, 1e-9), "kC": (charge, 1000),
            "J": (energy, 1), "kJ": (energy, 1000), "MJ": (energy, 1e6), "GJ": (energy, 1e9), "mJ": (energy, 0.001), "kWh": (energy, 3_600_000), "Wh": (energy, 3600),
            "W": (power, 1), "kW": (power, 1000), "MW": (power, 1e6), "GW": (power, 1e9), "mW": (power, 0.001),
            "N": (force, 1), "kN": (force, 1000), "MN": (force, 1e6), "mN": (force, 0.001),
            "Pa": (pressure, 1), "kPa": (pressure, 1000), "MPa": (pressure, 1e6), "hPa": (pressure, 100),
            "Hz": (["s": -1], 1), "kHz": (["s": -1], 1000), "MHz": (["s": -1], 1e6), "GHz": (["s": -1], 1e9), "Bq": (["s": -1], 1), "kBq": (["s": -1], 1000), "MBq": (["s": -1], 1e6),
            "l": (area, 0.001), "ml": (area, 1e-6), "cl": (area, 1e-5),
            "°C": (["K": 1], 1), "K": (["K": 1], 1), "mol": (["mol": 1], 1), "mmol": (["mol": 1], 0.001),
            "T": (["kg": 1, "s": -2, "A": -1], 1), "mT": (["kg": 1, "s": -2, "A": -1], 0.001),
            "miles": (["mile": 1], 1), "£": (["£": 1], 1), "p": (["£": 1], 0.01),
        ]
    }()

    /// What it comes to in the simplest units, with their powers.
    var base: [String: Int] {
        var result: [String: Int] = [:]
        for part in parts { for (unit, power) in Self.made[part.symbol]?.of ?? [part.symbol: 1] { result[unit, default: 0] += power * part.power } }
        return result.filter { $0.value != 0 }
    }

    /// How many of those one of it is: 1 km/h is 1000/3600 m/s.
    var size: Double {
        // (Multiplied out before dividing, so that nothing is lost in the last places.)
        var top = 1.0, bottom = 1.0
        for part in parts {
            let one = Self.made[part.symbol]?.size ?? 1
            for _ in 0..<abs(part.power) {
                if (part.power > 0) == (one >= 1) { top *= one >= 1 ? one : (1 / one).rounded() } else { bottom *= one >= 1 ? one : (1 / one).rounded() }
            }
        }
        return top / bottom
    }

    /// Whether amounts of one can be written in the other.
    func isLike(_ other: Measure) -> Bool { base == other.base }

    static func isKnown(_ symbol: String) -> Bool { made[symbol] != nil }

    /// Units that only differ in size: metres and centimetres, joules and kilojoules (and not joules and newton metres).
    static func isSameKind(_ a: String, _ b: String) -> Bool {
        guard let x = made[a], let y = made[b], x.of == y.of else { return false }
        let countsDecays = ["Bq", "kBq", "MBq"], isVolume = ["l", "ml", "cl"]
        return countsDecays.contains(a) == countsDecays.contains(b) && isVolume.contains(a) == isVolume.contains(b)
    }

    // MARK: Writing one

    /// km/h, N/m², J/kg °C, kg m/s, mph.
    var name: String {
        func raised(_ n: Int) -> String { n == 1 ? "" : String(String(n).map { Self.raisedDigits[$0] ?? $0 }) }
        func has(_ symbol: String, _ power: Int) -> Bool { parts.contains(Part(symbol: symbol, power: power)) }
        if parts.count == 2, has("miles", 1), has("h", -1) { return "mph" }
        if parts.count == 2, has("kW", 1), has("h", 1) { return "kWh" }
        let order = ["kg", "g", "mg", "N", "kN", "J", "kJ", "mol", "km", "m", "cm", "mm"]
        func sorted(_ units: [Part]) -> [Part] {
            units.enumerated().sorted { (order.firstIndex(of: $0.element.symbol) ?? 99, $0.offset) < (order.firstIndex(of: $1.element.symbol) ?? 99, $1.offset) }.map(\.element)
        }
        let over = sorted(parts.filter { $0.power > 0 }).map { $0.symbol + raised($0.power) }.joined(separator: " ")
        let under = sorted(parts.filter { $0.power < 0 }).map { $0.symbol + raised(-$0.power) }.joined(separator: " ")
        if under.isEmpty { return over }
        return (over.isEmpty ? "per " : over + "/") + under
    }

    private static let raisedDigits: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "-": "⁻"]
    private static let digitsRaised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-"]

    // MARK: Reading one

    /// Symbols as they're set or misread: capitals where there's no other unit they could be.
    private static let symbols: [String: [Part]] = {
        var all: [String: [Part]] = [:]
        for symbol in made.keys where !["days", "weeks", "years", "months", "tonnes", "miles", "£", "p"].contains(symbol) { all[symbol] = [Part(symbol: symbol, power: 1)] }
        let other: [String: String] = [
            "Kg": "kg", "KG": "kg", "kgs": "kg", "Km": "km", "KM": "km", "Cm": "cm", "CM": "cm", "MM": "mm", "µm": "μm", "um": "μm", "µA": "μA", "µC": "μC", "µs": "μs", "µg": "μg", "gm": "g",
            "sec": "s", "secs": "s", "mins": "min", "Min": "min", "hr": "h", "hrs": "h",
            "KJ": "kJ", "Kj": "kJ", "kj": "kJ", "KW": "kW", "Kw": "kW", "kw": "kW", "KN": "kN", "KV": "kV", "kv": "kV", "KPa": "kPa", "Kpa": "kPa", "kpa": "kPa", "pa": "Pa", "hz": "Hz", "HZ": "Hz",
            "khz": "kHz", "KHz": "kHz", "kwh": "kWh", "KWh": "kWh", "KWH": "kWh", "kWhr": "kWh", "ohm": "Ω", "ohms": "Ω", "Ohms": "Ω", "Ohm": "Ω", "Ω": "Ω", "kohm": "kΩ", "L": "l", "mL": "ml", "ML": "ml", "cL": "cl",
            "℃": "°C", "ºC": "°C", "mole": "mol", "moles": "mol", "mols": "mol", "amp": "A", "amps": "A", "Amps": "A",
        ]
        for (written, symbol) in other { all[written] = [Part(symbol: symbol, power: 1)] }
        all["mph"] = [Part(symbol: "miles", power: 1), Part(symbol: "h", power: -1)]
        for written in ["kph", "kmh", "Kph", "KMH", "kmph"] { all[written] = [Part(symbol: "km", power: 1), Part(symbol: "h", power: -1)] }
        for written in ["Nm", "NM"] { all[written] = [Part(symbol: "N", power: 1), Part(symbol: "m", power: 1)] }
        for (written, side) in [("cc", "cm")] { all[written] = [Part(symbol: side, power: 3)] }
        return all
    }()

    /// Units written as words, in small letters and in the singular.
    private static let words: [String: String] = {
        var all: [String: String] = [
            "gram": "g", "gramme": "g", "tonne": "tonnes", "second": "s", "minute": "min", "hour": "h", "day": "days", "week": "weeks", "month": "months", "year": "years", "mile": "miles",
            "volt": "V", "watt": "W", "joule": "J", "newton": "N", "pascal": "Pa", "ohm": "Ω", "coulomb": "C", "hertz": "Hz", "becquerel": "Bq", "kelvin": "K", "tesla": "T", "ampere": "A", "amp": "A",
            "kilowatt-hour": "kWh", "litre": "l", "liter": "l", "metre": "m", "meter": "m", "mole": "mol", "milliamp": "mA", "milliampere": "mA", "micron": "μm", "degree celsius": "°C", "degree centigrade": "°C", "celsius": "°C",
        ]
        let prefixes = [("kilo", "k"), ("centi", "c"), ("milli", "m"), ("micro", "μ"), ("nano", "n"), ("mega", "M"), ("giga", "G"), ("deci", "d")]
        for (word, symbol) in all { for (front, letter) in prefixes where made[letter + symbol] != nil { all[front + word] = letter + symbol } }
        return all
    }()

    /// Whether a written word is a unit by itself: "cm", "seconds", "V".
    static func isUnit(_ word: String) -> Bool { symbols[word] != nil || spelt(word) != nil }

    private static func spelt(_ word: String) -> String? {
        let small = word.lowercased()
        return words[small] ?? (small.hasSuffix("s") ? words[String(small.dropLast())] : nil)
    }

    /// The unit that starts at a place in the text, and where it ends. Nil if what's there isn't one.
    /// ("9.8 N/kg", "5 m s⁻²", "4200 J/kg °C", "3 kilometres per hour", "20 square metres".)
    static func read(_ text: [Character], at start: Int) -> (measure: Measure, end: Int)? {
        var parts: [Part] = []
        var index = start, end = start, sense = 1, hasSlash = false
        func skipSpace(_ at: Int) -> Int { at < text.count && (text[at] == " " || text[at] == "\u{00A0}" || text[at] == "\u{2009}" || text[at] == "\u{202F}") ? at + 1 : at }
        while true {
            // (In "J/(kg °C)" the bracket holds what it's per.)
            var inside = index
            let isBracketed = hasSlash && sense < 0 && inside < text.count && text[inside] == "("
            if isBracketed { inside += 1 }
            guard let (found, after) = one(text, at: inside) else { break }
            var next = after
            for part in found { parts.append(Part(symbol: part.symbol, power: part.power * sense)) }
            if isBracketed {
                while next < text.count, text[next] != ")" {
                    let at = "·⋅*".contains(text[next]) ? next + 1 : skipSpace(next)
                    guard let (more, later) = one(text, at: at) else { return parts.isEmpty ? nil : (Measure(parts), end) }
                    for part in more { parts.append(Part(symbol: part.symbol, power: -part.power)) }
                    next = later
                }
                next = min(next + 1, text.count)
            }
            end = next
            // What may follow: "/", "per", or another unit it's multiplied by.
            var ahead = skipSpace(next)
            if ahead < text.count, text[ahead] == "/", !(ahead + 1 < text.count && (text[ahead + 1].isNumber || text[ahead + 1] == " " && ahead > next)) {
                ahead = skipSpace(ahead + 1)
                if one(text, at: ahead) != nil || (ahead < text.count && text[ahead] == "(") { sense = -1; hasSlash = true; index = ahead; continue }
                break
            }
            if ahead + 4 < text.count, String(text[ahead..<(ahead + 4)]).lowercased() == "per ", one(text, at: ahead + 4) != nil { sense = -1; hasSlash = true; index = ahead + 4; continue }
            if ahead < text.count, "·⋅".contains(text[ahead]), let more = one(text, at: skipSpace(ahead + 1)), more.end > ahead { index = skipSpace(ahead + 1); continue }
            guard let (more, _) = one(text, at: ahead) else { break }
            if hasSlash {
                // "J/kg °C" is per kilogram and per degree. Nothing else runs on after what it's per.
                guard more.count == 1, ["°C", "K"].contains(more[0].symbol), parts.contains(where: { $0.symbol == "kg" || $0.symbol == "g" }) else { break }
            } else {
                // "m s⁻²", "kg m", "N m", "kW h".
                let isPair = parts.count == 1 && parts[0].power == 1 && more.count == 1 && more[0].power == 1
                    && [["N", "m"], ["N", "cm"], ["kN", "m"], ["kg", "m"], ["kW", "h"], ["g", "cm"], ["A", "h"], ["N", "s"]].contains([parts[0].symbol, more[0].symbol])
                // (The m of "kg m/s" belongs to it; the m of "3 kg m = 2" doesn't.)
                guard more.allSatisfy({ $0.power < 0 }) || (isPair && text[next] == " ") else { break }
            }
            index = ahead
        }
        // "metres per second squared"
        if !parts.isEmpty, parts[parts.count - 1].power == -1 {
            let after = String(text[end..<min(end + 9, text.count)]).lowercased()
            if after.range(of: #"^ squared\b"#, options: .regularExpression) != nil { parts[parts.count - 1].power = -2; end += 8 }
        }
        return parts.isEmpty ? nil : (Measure(parts), end)
    }

    /// One unit with its power: cm³, s^-1, "square metres", "cubic centimetre".
    private static func one(_ text: [Character], at start: Int) -> (parts: [Part], end: Int)? {
        func word(_ at: Int) -> (String, Int) {
            var end = at
            while end < text.count, text[end].isLetter || text[end] == "℃" || (end == at && "°º".contains(text[end])) { end += 1 }
            return (String(text[at..<end]), end)
        }
        guard start < text.count else { return nil }
        var (name, end) = word(start)
        var times = 1
        if ["square", "cubic"].contains(name.lowercased()), end + 1 < text.count, text[end] == " " {
            times = name.lowercased() == "square" ? 2 : 3
            (name, end) = word(end + 1)
        }
        // "degrees Celsius", "kilowatt hours", "° C": two words that are one unit.
        if ["degrees", "degree", "kilowatt", "°", "º"].contains(name.lowercased()), end + 1 < text.count, text[end] == " " || text[end] == "-" {
            let (second, after) = word(end + 1)
            if ["celsius", "centigrade", "c"].contains(second.lowercased()) { return ([Part(symbol: "°C", power: 1)], after) }
            if name.lowercased() == "kilowatt", ["hour", "hours"].contains(second.lowercased()) { return ([Part(symbol: "kWh", power: 1)], after) }
        }
        guard !name.isEmpty, var found = symbols[name] ?? spelt(name).map({ [Part(symbol: $0, power: 1)] }) else { return nil }
        // Its power: ², ^2, ^(-1), or a 2 or 3 that has dropped onto the line ("cm3", "dm3").
        var power = times
        var hasPower = false
        var digits = ""
        var at = end
        while at < text.count, let digit = digitsRaised[text[at]] { digits.append(digit); at += 1 }
        if digits.isEmpty, at < text.count, text[at] == "^" {
            at += 1
            let isBracketed = at < text.count && "({".contains(text[at])
            if isBracketed { at += 1 }
            while at < text.count, text[at].isASCII && text[at].isNumber || (digits.isEmpty && "-−–".contains(text[at])) { digits.append("-−–".contains(text[at]) ? "-" : text[at]); at += 1 }
            if isBracketed { guard at < text.count, ")}".contains(text[at]) else { return nil }; at += 1 }
            guard Int(digits) != nil else { return nil }
        }
        if let n = Int(digits), n != 0, abs(n) <= 4 { power = n; end = at; hasPower = true }
        else if !digits.isEmpty { return nil }
        if !hasPower, times == 1, ["m", "cm", "mm", "dm", "km"].contains(found[0].symbol), found.count == 1, end < text.count, "23".contains(text[end]),
           end + 1 >= text.count || !(text[end + 1].isNumber || text[end + 1].isLetter || (text[end + 1] == "." && end + 2 < text.count && text[end + 2].isNumber)) {
            power = text[end] == "2" ? 2 : 3
            end += 1
        }
        // "ms⁻¹" is metres per second, run together. (A millisecond has no power to it.)
        if name == "ms", power < 0 { return ([Part(symbol: "m", power: 1), Part(symbol: "s", power: power)], end) }
        if hasPower || power != 1 { found = found.map { Part(symbol: $0.symbol, power: $0.power * power) } }
        // A unit has a whole word to itself: not the m of "m2x".
        guard end >= text.count || !text[end].isLetter || "xX".contains(text[end]) && hasPower else { return nil }
        return (found, end)
    }

    /// The unit an answer is wanted in: "in m/s", "in kilograms", "in pascals", "… Pa" where the answer goes. Nil if
    /// the question doesn't say. (The last one said, as "Work out the density. Give your answer in g/cm³." has it.)
    static func asked(in text: String) -> Measure? {
        guard let regex = Patterns.expression(pattern: #"\b(?:in|into|to|as) (?:units of |the units? )?(?=[A-Za-zΩ°μµ£])"#, options: [.caseInsensitive]) else { return nil }
        var found: Measure?
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let rest = Array(text[range.upperBound...].prefix(60))
            guard let (measure, end) = read(rest, at: 0), end >= rest.count || !rest[end].isNumber else { continue }
            // ("in a", "in m" of "in m seconds" aren't units.)
            let word = String(rest[..<end])
            if ["A", "a", "am", "I"].contains(word) && end < rest.count && rest[end] == " " { continue }
            found = measure
        }
        return found
    }
}
