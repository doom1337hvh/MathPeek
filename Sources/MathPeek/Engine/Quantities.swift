import Foundation

/// Sums written with units or money: "£3.50 × 4", "26 cm + 9 cm", "180 km ÷ 12 h", "£5 − 80p".
/// The units are taken out for the working, and what the answer is measured in is worked out
/// alongside: cm × cm is cm², km ÷ h is km/h, A × V is W. Amounts in different sizes of the same thing are
/// put in the first one's ("3 km + 400 m" is 3.4 km). Units that can't be added ("3 kg + 2 cm")
/// mean it isn't a sum, or something in it was misread.
enum Quantities {
    /// What an answer is measured in.
    enum Unit: Sendable, Hashable {
        case money(String)
        case measure(String)
    }

    struct Sum {
        /// The sum in numbers alone, with any amounts turned into the first one's size.
        var text: String
        var unit: Unit?
        /// The answer already written after the =, "= 36 W": its number in the answer's unit, and as it's written.
        var written: (value: Double, text: String)?
    }

    /// What a line with units in it is.
    enum Line {
        case sum(Sum)
        /// Amounts told, with nothing to work out ("V = 12 V", "m = 3 kg, a = 2 m/s²", "1 kW = 1000 W"), or units
        /// that make no sense together. The letters of its units are never unknowns to solve for.
        case told
    }

    static func isUnit(_ word: String) -> Bool { Measure.isUnit(word) }

    private struct Mismatch: Error {}

    /// A line with units or money in it, or nil if it has none.
    static func line(_ input: String) -> Line? {
        guard input.contains(where: \.isNumber), input.contains(where: { $0.isLetter || "£$€°".contains($0) }) else { return nil }
        // (10 C 3 is choosing 3 from 10, not a charge.)
        guard SumText.choices(in: input).isEmpty else { return nil }
        let input = SumText.withBigWords(withHalvesAsDecimals(input))
        // Several amounts told on one line, each with its name: "m = 12 kg, v = 5 m/s".
        let pieces = input.replacingOccurrences(of: #"[,;]\s|\s+and\s+"#, with: "\n", options: .regularExpression).split(separator: "\n").map(String.init)
        if pieces.count > 1, pieces.contains(where: { isTold($0) }) {
            // (With a formula among them it's a question about the formula, and never a set of equations.)
            return pieces.allSatisfy({ isTold($0) || $0.contains(where: { "=×÷".contains($0) }) }) ? .told : nil
        }
        var sides = input.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        var isOpen = false
        // "= ", "= ?", "= ______ J": what it comes to is asked for.
        if sides.count > 1, let last = sides.last, last.isEmpty || last.range(of: #"^(?:\?|[_.…]+)(?:\s*[A-Za-zΩ°%][^=]{0,8})?$"#, options: .regularExpression) != nil { sides.removeLast(); isOpen = true }
        guard let end = sides.last else { return nil }
        if sides.count == 1 {
            if let found = sum(of: end, named: nil) { return .sum(found.sum) }
            return isAllMeasured(end) ? .told : nil
        }
        if isTold(input) { return .told }
        // "£20 − £7.45 = £13.55": a sum in money with its answer.
        if !isOpen, sides.count == 2, input.contains(where: { "£$€".contains($0) }) || isPence(input), let paid = money(end) {
            guard var left = sum(of: sides[0], named: nil) else { return nil }
            // (Pence are hundredths of the pounds the sum comes to.)
            switch left.sum.unit {
            case .money?: left.sum.written = (paid.isPence ? paid.value / 100 : paid.value, end)
            case .measure("p")?: left.sum.written = (paid.isPence || !paid.isMoney ? paid.value : paid.value * 100, end)
            default: if !paid.isMoney { left.sum.written = (paid.value, end) }
            }
            return .sum(left.sum)
        }
        // "0.2 × 9.8 × 50 = 98 J", "P = I × V = 3 × 12 = 36 W": a sum with its answer.
        if !isOpen, let (value, measure, text) = amount(end), sides.count >= 2 {
            let before = sides[sides.count - 2]
            guard sides.count == 2 || isName(sides[0]) || sides[0].count == 1 else { return nil }
            if var left = sum(of: before, named: sides.count > 2 ? sides[0] : nil) {
                if let measure, let mine = left.measure {
                    if mine.isLike(measure) { left.sum.written = (value * measure.size / mine.size, text) }
                } else if left.sum.unit == nil { left.sum.written = (value, text) }
                return .sum(left.sum)
            }
            guard let measure else { return nil }
            // A sum in numbers alone: the unit is the one its answer has.
            guard !before.contains(where: { $0.isLetter && $0 != "π" && $0 != "x" }), hasWork(before), let size = Parser.expression(before)?.evaluate() else { return isAmount(before) ? .told : nil }
            var result = Sum(text: before, unit: .measure(measure.name), written: (value, text))
            // (Left in smaller units, "0.5 × 4200 × 20 = 42 kJ": the number is right and the unit isn't this one's.)
            let ratio = abs(size / value)
            if [1e3, 1e6, 1e9, 100, 1e4, 60, 3600, 3.6, 1e-3, 1e-6, 1e-9, 0.01, 1e-4, 1.0 / 60, 1.0 / 3600, 1 / 3.6].contains(where: { abs(ratio / $0 - 1) < 0.02 }) { result.unit = nil; result.written = nil }
            return .sum(result)
        }
        // "F = 30.7 kg × 9.8 =", "mean rate = 45 cm³ ÷ 30 s": the name of what's worked out stays in front.
        guard isName(sides[0]) || sides[0].range(of: #"^[A-Za-zθρλΔ][A-Za-z]?[₀-₉0-9]?$"#, options: .regularExpression) != nil else { return nil }
        if let found = sum(of: end, named: sides[0]) { return .sum(found.sum) }
        return isAllMeasured(end) ? .told : nil
    }

    /// 2½ kg is 2.5 kg. (A third isn't a decimal that ends.)
    private static func withHalvesAsDecimals(_ input: String) -> String {
        var text = input
        // 3/4 kg is three quarters of a kilogram, not 3 divided by 4 kg.
        if text.contains("/") {
            let unit = #"(\d{1,2})/(\d{1,2}) ?(kg|g|km|m|cm|mm|ml|l|litres?|miles?|hours?|h)\b(?![²³/^])"#
            // (2 1/2 kg is two of them and a half.)
            text = text.replacingOccurrences(of: #"(?<![\w./)²³£$€]|\d )(\d{1,3}) "# + unit, with: "($1 $4 + $2 $4/$3)", options: .regularExpression)
                .replacingOccurrences(of: #"(?<![\w./)²³£$€]|\d )"# + unit, with: "($1 $3/$2)", options: .regularExpression)
        }
        // "£2 1/2 × 4": and the same written along the line.
        if text.contains("/") {
            for (written, decimal) in [("1/2", ".5"), ("1/4", ".25"), ("3/4", ".75")] {
                text = text.replacingOccurrences(of: #"(?<![\d./^])(\d{1,2}) "# + written + #"(?![\d/^.])"#, with: "$1" + decimal, options: .regularExpression)
            }
        }
        guard text.contains(where: { "½¼¾".contains($0) }) else { return text }
        for (character, decimal) in [("½", ".5"), ("¼", ".25"), ("¾", ".75")] {
            text = text.replacingOccurrences(of: #"(?<![\d.])(\d+) ?"# + character, with: "$1" + decimal, options: .regularExpression)
                .replacingOccurrences(of: character, with: "0" + decimal)
        }
        return text
    }

    /// Whether every amount in a sum is in pence, "35p × 6".
    private static func isPence(_ input: String) -> Bool {
        input.range(of: #"\dp\b"#, options: .regularExpression) != nil
            && input.replacingOccurrences(of: #"(?<=\d)p\b|(?<=\d) ?kWh\b|(?<=[\d) ])[xX](?=[ \d(])"#, with: " ", options: .regularExpression).allSatisfy { !$0.isLetter && !"£$€".contains($0) }
    }

    /// "£7", "210p", "6": an answer in money, or the number of one.
    private static func money(_ input: String) -> (value: Double, isMoney: Bool, isPence: Bool)? {
        let text = input.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        guard text.range(of: #"^[-−]?[£$€]?\s?\d[\d,]*(?:\.\d+)?\s?p?$"#, options: .regularExpression) != nil, !(text.hasSuffix("p") && text.contains("£")),
              let value = Double(text.filter { $0.isNumber || $0 == "." }) else { return nil }
        let isNegative = "-−".contains(text.first!)
        return (isNegative ? -value : value, text.contains(where: { "£$€p".contains($0) }), text.hasSuffix("p"))
    }

    /// The sum with its units taken out, or nil if it has none, or they make no sense.
    static func sum(_ input: String) -> Sum? {
        if case .sum(let sum)? = line(input) { return sum }
        return nil
    }

    /// Whether every letter of a line belongs to an amount's unit, so that none of them is an unknown.
    static func isAllMeasured(_ input: String) -> Bool {
        let text = Array(input)
        guard !input.contains(where: { "£$€".contains($0) }) else { return false }
        var index = 0, sawSure = false, seen = Set<String>(), isHardUp = false
        while index < text.count {
            let character = text[index]
            if character.isASCII, character.isNumber {
                while index < text.count, text[index].isASCII && text[index].isNumber || (".,".contains(text[index]) && index + 1 < text.count && text[index + 1].isNumber) { index += 1 }
                index = pastPower(text, index)
                let start = index < text.count && text[index] == " " ? index + 1 : index
                guard start < text.count, text[start].isLetter || "°℃".contains(text[start]) else { continue }
                if "xX".contains(text[start]), start + 1 >= text.count || !text[start + 1].isLetter { index = start + 1; continue }
                if text[start] == "o", start + 1 < text.count, text[start + 1] == "f", start + 2 >= text.count || !text[start + 2].isLetter { index = start + 2; continue }
                // (28p, in a sum with units of electricity.)
                if text[start] == "p", start + 1 >= text.count || !text[start + 1].isLetter, input.contains("kWh") { index = start + 1; continue }
                guard let (measure, end) = Measure.read(text, at: start) else { return false }
                // (Hard up against its number, one letter is as likely algebra, and so is its power: "3m²", "10C³".)
                if start > index || text[start..<end].filter(\.isLetter).count > 1 { sawSure = true } else { isHardUp = true }
                seen.insert(measure.name)
                index = end
            } else if character.isLetter, character != "π" {
                if "xX".contains(character), index + 1 >= text.count || !text[index + 1].isLetter { index += 1; continue }
                // "15% of 60 kg"
                if character == "o", index + 1 < text.count, text[index + 1] == "f", index + 2 >= text.count || !text[index + 2].isLetter { index += 2; continue }
                return false
            } else {
                index += 1
            }
        }
        // (Letters hard up against their numbers may be algebra, "3m × 4m". Two different ones with a capital among
        // them, "12V ÷ 3A", are volts and amps.)
        return sawSure || (isHardUp && seen.count >= 2 && seen.contains { $0.count == 1 && $0 == $0.uppercased() })
    }

    /// Past a power written after a number: ², ⁻¹⁹, ^3, ^(-19).
    private static func pastPower(_ text: [Character], _ start: Int) -> Int {
        var index = start
        while index < text.count, "⁰¹²³⁴⁵⁶⁷⁸⁹⁻".contains(text[index]) { index += 1 }
        guard index == start, index < text.count, text[index] == "^" else { return index }
        index += 1
        while index < text.count, text[index].isASCII && text[index].isNumber || "()-−–{}".contains(text[index]) { index += 1 }
        return index
    }

    /// An amount and nothing else: "36 W", "4.2 × 10³ J", "80%", "17.7".
    static func amount(_ input: String) -> (value: Double, measure: Measure?, text: String)? {
        let text = input.trimmingCharacters(in: CharacterSet(charactersIn: " .,;"))
        guard let number = text.range(of: #"^[-−+±]?\s?\d[\d,]*(?: \d{3})*(?:\.\d+)?(?:\s?[×x*]\s?10\s?(?:\^\s?[({]?\s?[-−]?\s?\d+\s?[)}]?|[⁰¹²³⁴⁵⁶⁷⁸⁹⁻]+))?"#, options: .regularExpression) else { return nil }
        guard let value = Parser.expression(String(text[number]).replacingOccurrences(of: "±", with: ""))?.evaluate() else { return nil }
        let rest = String(text[number.upperBound...]).trimmingCharacters(in: .whitespaces)
        if rest.isEmpty || rest == "%" { return (value, nil, text) }
        guard let (measure, end) = Measure.read(Array(rest), at: 0), end == rest.count else { return nil }
        return (value, measure, text)
    }

    private static func isAmount(_ text: String) -> Bool { amount(text)?.measure != nil }

    /// "V = 12 V", "c = 4200 J/kg °C", "1 kW = 1000 W": what something is, with its unit, and nothing to work out.
    static func isTold(_ statement: String) -> Bool {
        let sides = statement.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard sides.count == 2, let (_, measure, text) = amount(sides[1]), let measure else { return false }
        if isAmount(sides[0]) { return true }
        guard sides[0].contains(where: \.isLetter), !sides[0].contains(where: { "+×÷/√^".contains($0) }), sides[0].first?.isNumber == false else { return false }
        // ("y = 5m" is a formula. "V = 12 V", "d = 5 cm" and "I = 2A" are amounts.)
        return measure.parts.count > 1 || measure.name.count > 1 || text.contains(" ") || "AVWJNCΩKT".contains(measure.name)
    }

    /// Whether the front of a line is the name of a quantity: "Ek", "Weight", "mean rate", "Mr of H₂O", "F₁".
    static func isName(_ text: String) -> Bool {
        guard text.count <= 60, let first = text.first, first.isLetter || first == "%" || first == "[" else { return false }
        return text.range(of: #"[A-Za-zΔ]{2}|^[A-Za-zθρλΔ][₀-₉]|^% "#, options: .regularExpression) != nil && !text.contains(where: { "+×÷√^<>≤≥".contains($0) })
    }

    /// Whether there's something to do in a sum besides reading it back.
    private static func hasWork(_ text: String) -> Bool {
        text.range(of: #"[\d)½¼¾²³%]\s*(?:[×*·÷/+(]|[-−–](?=\s*[\d(.]))|[xX]\s*\d|\^|√|[²³]|\bof\b"#, options: .regularExpression) != nil
    }

    private static func sum(of input: String, named name: String?) -> (sum: Sum, measure: Measure?)? {
        let hasMoney = input.contains(where: { "£$€".contains($0) })
        guard hasMoney || isPence(input) || isAllMeasured(input) else { return nil }
        var reader = Reader(Array(input))
        guard let dimension = try? reader.whole(), reader.sawUnit, hasMoney || hasWork(String(reader.output)) || input.contains("%") else { return nil }
        var result = Sum(text: String(reader.output), unit: nil)
        if let money = reader.money {
            // (£45 ÷ £9: how many times one goes into the other.)
            if dimension.isEmpty { return (result, Measure.none) }
            guard dimension == ["£": 1] else { return nil }
            result.unit = .money(money)
            return (result, nil)
        }
        guard dimension["£"] == nil else { return nil }
        guard let (measure, factor) = settled(dimension, named: name) else { return nil }
        if abs(factor - 1) > 1e-12 { result.text = "(" + result.text + ")*" + plain(factor) }
        if measure.parts.isEmpty { return (result, Measure.none) }
        // A number with no unit of its own may be turning one size into another ("250 cm³ ÷ 1000"), or stand for an
        // amount whose unit was left out ("43.5 kg × 9.8"): then what the answer is measured in can't be told.
        if reader.isBare, isUntold(measure, reader.bare, name) { return (result, nil) }
        // "Density = 540/200 g/cm³", "Time = 150/60 km/h": a bare number over the only unit there is. It may be the answer's own.
        if reader.isBare, let slash = input.firstIndex(where: { "/÷".contains($0) }), input[..<slash].contains(where: \.isNumber), !input[..<slash].contains(where: { $0.isLetter && $0 != "x" }), Parser.expression(String(input[..<slash]))?.evaluate() != 1 { return (result, nil) }
        result.unit = .measure(measure.name)
        return (result, measure)
    }

    private static func isUntold(_ measure: Measure, _ bare: [Double], _ name: String?) -> Bool {
        if bare.contains(where: { value in [60, 100, 1000, 3600, 1e4, 1e6, 3.6, 273, 9.8, 9.81, 0.001, 0.01, 1e-6, 1e-9].contains { abs(value - $0) < 1e-12 } }) { return true }
        if measure.parts.contains(where: { $0.symbol == "mol" && $0.power == 1 }), bare.contains(where: { $0 > 6 }) { return true }
        guard let name, let kind = kind(of: name) else { return false }
        return !measure.isLike(Measure(kind))
    }

    /// What a quantity with that name is measured in, where a name says.
    private static func kind(of name: String) -> String? {
        let small = name.lowercased()
        if name.range(of: #"^(?:Δ?E[a-zₖₚₑ₀-₉]{0,2}|[KGE]?PE|G\.?P\.?E|KE)$"#, options: .regularExpression) != nil || small.contains("energy") || small.contains("work") { return "J" }
        if small == "power" { return "W" }
        if ["force", "weight"].contains(small) || name == "F" { return "N" }
        return nil
    }

    // MARK: What the answer is measured in

    /// The unit an answer is given in, and what its number is multiplied by for it: A V is W, kJ/min is W, N/kg stays.
    private static func settled(_ dimension: [String: Int], named name: String?) -> (Measure, Double)? {
        let measure = Measure(dimension.sorted { $0.key < $1.key }.map { Measure.Part(symbol: $0.key, power: $0.value) })
        // A ratio: joules over joules has no unit left.
        if measure.base.isEmpty { return (.none, measure.size) }
        // Pence for so many units of electricity.
        if let pence = dimension["p"], pence == 1, Set(dimension.keys) == ["p", "kWh"] { return (Measure("p"), 1) }
        func has(_ powers: [(units: [String], power: Int)]) -> Bool {
            dimension.count == powers.count && powers.allSatisfy { want in want.units.contains { dimension[$0] == want.power } }
        }
        let kind = name.flatMap(kind(of:)), small = name?.lowercased() ?? ""
        // Moles times litres, amps squared: nothing is measured in those, so what was left out can't be told.
        if dimension["mol"] == 1, dimension.contains(where: { $0.key != "mol" && $0.value > 0 }) { return nil }
        if dimension.count == 1, let (symbol, power) = dimension.first, abs(power) > 1, Measure(symbol).base != ["m": 1], Measure(symbol).base != ["s": 1] { return nil }
        // As they are: units there are no shorter name for, or that are usual as they stand.
        let lengths = ["m", "cm", "mm", "km"], times = ["s", "min", "h", "ms"]
        if dimension.count == 1, let (symbol, power) = dimension.first, power > 0 || !(["s", "Hz", "ms"].contains(symbol)) { return (measure, 1) }
        if has([(["kW"], 1), (["h"], 1)]) { return (measure, 1) }
        if kind != "J", has([(["N", "kN"], 1), (lengths, 1)]) { return (measure, 1) }
        if has([(["N", "kN"], 1), (["m", "cm", "mm"], -2)]) || has([(["m", "km", "miles", "cm", "mm"], 1), (times, -1)]) || has([(["m"], 1), (["s"], -2)]) { return (measure, 1) }
        if has([(["N"], 1), (["kg"], -1)]) { return small == "a" || small.contains("accel") ? (Measure([.init(symbol: "m", power: 1), .init(symbol: "s", power: -2)]), 1) : (measure, 1) }
        for wanted in ["W", "V", "Ω", "A", "C", "J", "N", "Pa", "Hz", "m", "s", "kg", "mol", "°C"].map({ Measure($0) })
            + [Measure([.init(symbol: "m", power: 1), .init(symbol: "s", power: -1)]), Measure([.init(symbol: "m", power: 1), .init(symbol: "s", power: -2)]), Measure("m", 2), Measure("m", 3)] where wanted.isLike(measure) {
            return (wanted, measure.size / wanted.size)
        }
        return (measure, 1)
    }

    /// Reads a sum keeping track of what each part is measured in.
    private struct Reader {
        let characters: [Character]
        var index = 0
        var output: [Character] = []
        var money: String?
        var sawUnit = false
        /// Numbers multiplied or divided by that have no unit written.
        var bare: [Double] = []
        var isBare: Bool { !bare.isEmpty }
        /// The size of unit used first for each kind of thing, which the others are turned into.
        var chosen: [String] = []

        init(_ characters: [Character]) { self.characters = characters }

        private var current: Character? { index < characters.count ? characters[index] : nil }
        private mutating func skipSpaces() { while current == " " { output.append(" "); index += 1 } }
        private mutating func copy() { output.append(characters[index]); index += 1 }

        mutating func whole() throws -> [String: Int] {
            let result = try sum()
            skipSpaces()
            guard current == nil else { throw Mismatch() }
            return result ?? [:]
        }

        /// Nil: a percentage, which can be taken off or added to anything.
        private mutating func sum() throws -> [String: Int]? {
            var result = try term()
            while true {
                skipSpaces()
                guard let sign = current, "+-−–".contains(sign) else { return result }
                copy()
                let next = try term()
                if let known = result, let next, known != next { throw Mismatch() }
                result = result ?? next
            }
        }

        private mutating func term() throws -> [String: Int]? {
            var result = try factor()
            while true {
                skipSpaces()
                guard let sign = current else { return result }
                var sense = 1
                if "×*·xX⋅".contains(sign) { copy() }
                else if "÷/".contains(sign) { copy(); sense = -1 }
                else if sign == "o", index + 1 < characters.count, characters[index + 1] == "f" { copy(); copy() }
                else if sign == "(" { }
                else { return result }
                let next = try factor() ?? [:]
                var joined = result ?? [:]
                for (unit, power) in next { joined[unit, default: 0] += sense * power }
                result = joined.filter { $0.value != 0 }
            }
        }

        private mutating func factor() throws -> [String: Int]? {
            skipSpaces()
            guard let first = current else { throw Mismatch() }
            if "-−–+".contains(first) { copy(); return try factor() }
            var dimension: [String: Int]?
            if "£$€".contains(first) {
                if let money, money != String(first) { throw Mismatch() }
                money = String(first)
                sawUnit = true
                index += 1
                skipSpaces()
                guard try number() == false else { throw Mismatch() }
                dimension = ["£": 1]
            } else if first == "√" || first == "∛" {
                copy()
                let inside = try factor() ?? [:]
                let root = first == "√" ? 2 : 3
                guard inside.values.allSatisfy({ $0 % root == 0 }) else { throw Mismatch() }
                dimension = inside.mapValues { $0 / root }
            } else if first == "(" || first == "[" {
                copy()
                dimension = try sum() ?? [:]
                skipSpaces()
                guard let last = current, ")]".contains(last) else { throw Mismatch() }
                copy()
            } else if first == "π" {
                copy()
                dimension = [:]
            } else if first.isNumber {
                let start = index
                if try number() { return nil }
                // (10³ kg: the power is the number's, and the unit comes after it.)
                let after = Quantities.pastPower(characters, index)
                if after > index { while index < after { copy() } }
                // 6 × 10¹⁴ Hz is one number, and it's all of it that has the unit and is divided by.
                if after == index, let last = powerOfTen() {
                    let opening = output.count - (index - start)
                    while index < last { copy() }
                    if opening >= 0 { output.insert("(", at: opening); output.append(")") }
                }
                let written = String(characters[start..<index])
                dimension = try units()
                if dimension?.isEmpty == true, let value = Parser.expression(written)?.evaluate() { bare.append(value) }
                return dimension
            } else {
                throw Mismatch()
            }
            // A power of the whole thing: (3 cm)².
            let after = Quantities.pastPower(characters, index)
            if after > index {
                let written = String(characters[index..<after])
                while index < after { copy() }
                guard let power = Self.power(written) else { throw Mismatch() }
                dimension = dimension?.mapValues { $0 * power }.filter { $0.value != 0 }
            }
            return dimension
        }

        /// Where "× 10¹⁴" ends, if that's what comes next.
        private func powerOfTen() -> Int? {
            var at = index
            if at < characters.count, characters[at] == " " { at += 1 }
            guard at < characters.count, "×*xX·".contains(characters[at]) else { return nil }
            at += 1
            if at < characters.count, characters[at] == " " { at += 1 }
            guard at + 2 < characters.count, characters[at] == "1", characters[at + 1] == "0" else { return nil }
            let end = Quantities.pastPower(characters, at + 2)
            return end > at + 2 ? end : nil
        }

        private static func power(_ written: String) -> Int? {
            let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-", "−": "-", "–": "-"]
            return Int(String(written.compactMap { "^(){}".contains($0) ? nil : raised[$0] ?? $0 }))
        }

        /// A number, copied out. Whether it's a percentage.
        private mutating func number() throws -> Bool {
            let start = index
            func isDigit(_ at: Int) -> Bool { at < characters.count && characters[at].isASCII && characters[at].isNumber }
            while let digit = current {
                if isDigit(index) || "½¼¾.".contains(digit) { copy() }
                else if digit == "," { index += 1 }
                // 334 000 is one number: groups of three with gaps between.
                else if digit == " ", index - start <= 3 || characters[start..<index].contains(" "), !characters[start..<index].contains("."), isDigit(index + 1), isDigit(index + 2), isDigit(index + 3), !isDigit(index + 4) { index += 1 }
                else { break }
            }
            guard index > start else { throw Mismatch() }
            if current == "%" { copy(); return true }
            return false
        }

        /// The units straight after a number (or a space after it): cm, cm², km/h, m/s², p.
        private mutating func units() throws -> [String: Int] {
            let at = current == " " ? index + 1 : index
            guard at < characters.count, characters[at].isLetter || "°℃".contains(characters[at]) else { return [:] }
            var end = at
            while end < characters.count, characters[end].isLetter { end += 1 }
            let word = String(characters[at..<end])
            // (x between numbers is a times sign, not a unit.)
            if word == "x" || word == "X" || word == "of" { return [:] }
            if word == "p" {
                sawUnit = true
                index = end
                if characters.contains("£") {
                    // 80p in a sum with pounds. (Kept together: "£5 ÷ 80p" divides by all of it.)
                    output += Array("*0.01")
                    wrap()
                    return ["£": 1]
                }
                guard String(characters).contains("kWh") || Quantities.isPence(String(characters)) else { throw Mismatch() }
                return ["p": 1]
            }
            guard let (measure, after) = Measure.read(characters, at: at) else { throw Mismatch() }
            sawUnit = true
            index = after
            var result: [String: Int] = [:]
            var factor = Measure.none
            for part in measure.parts {
                if let first = chosen.first(where: { Measure.isSameKind($0, part.symbol) }) {
                    if first != part.symbol { factor = Measure(factor.parts + [part, .init(symbol: first, power: -part.power)]) }
                    result[first, default: 0] += part.power
                } else {
                    chosen.append(part.symbol)
                    result[part.symbol, default: 0] += part.power
                }
            }
            if abs(factor.size - 1) > 1e-12 {
                output += Array("*" + Quantities.plain(factor.size))
                wrap()
            }
            return result.filter { $0.value != 0 }
        }

        /// Puts brackets round the number just written and what it's multiplied by.
        private mutating func wrap() {
            var start = output.count - 1
            while start >= 0, output[start].isNumber || ".*".contains(output[start]) { start -= 1 }
            output.insert("(", at: start + 1)
            output.append(")")
        }
    }

    /// 0.001, not 1e-3.
    static func plain(_ value: Double) -> String {
        var text = String(format: value < 1e-6 ? "%.18f" : "%.12f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// An answer in numbers, given what it's measured in: £16.18, 1200 cm², 15 km/h.
    static func dressed(_ solution: Solution, _ unit: Unit) -> Solution {
        guard solution.answers.count == 1, let value = solution.answers[0].parts.last?.evaluate(), value.isFinite else { return solution }
        var solution = solution
        switch unit {
        case .measure(let name):
            solution.answers[0].suffix = name
            solution.approximation = solution.approximation.map { $0 + (MathLine.isHardUp(name) ? "" : " ") + name }
        case .money(let sign):
            let pence = (value * 100).rounded() / 100
            let isExact = abs(value * 100 - (value * 100).rounded()) < 1e-6
            let written = abs(pence - pence.rounded()) < 1e-9 && isExact ? String(Int(abs(pence).rounded())) : String(format: "%.2f", abs(pence))
            solution.answers = [MathLine(.symbol((pence < 0 ? "−" : "") + sign + written))]
            solution.approximation = nil
            if !isExact { solution.note = "To the nearest penny." }
            // The price of one, less than 10p and not a whole number of pence: £0.0052, where £0.01 says nothing.
            if !isExact, abs(value) < 0.1, abs(value) > 1e-7 {
                func figures(_ size: Double) -> String { var text = String(format: "%.\(max(0, 2 - Int(floor(log10(size)))))f", size); while text.contains("."), text.hasSuffix("0") || text.hasSuffix(".") { text.removeLast() }; return text }
                solution.answers = [MathLine(.symbol((value < 0 ? "−" : "") + sign + figures(abs(value))))]
                solution.note = sign == "£" ? "That's \(figures(abs(value) * 100))p." : nil
            }
        }
        return solution
    }
}
