import Foundation

/// Stories whose answer is a highest common factor or a lowest common multiple: packs bought so
/// that there's the same of each, ropes cut into equal pieces, things that happen together again;
/// and a number (or two) found from its HCF, its LCM and what else is said of it.
enum FactorWords {
    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func every(_ pattern: String, in text: String) -> [[String]] { NumberQuestion.every(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static let ask = PercentWords.ask

    static func problem(_ question: NumberQuestion) -> Problem? {
        guard !question.form.isRounded, question.form.unit == nil, every(#"\d+"#, in: question.text).count >= 2, !has(#"\d\.\d|\d/\d|%"#, question.text) else { return nil }
        return packs(question.text) ?? squares(question.text) ?? pieces(question.text) ?? again(question.text) ?? puzzle(question.text)
    }

    /// The working that finds the one or the other.
    private static func worked(_ numbers: [Int], wantsFactor: Bool) -> (value: Int, steps: [Step])? {
        guard numbers.allSatisfy({ $0 > 0 && $0 <= 1_000_000 }), let found = NumberWords.common(numbers, wantsFactor: wantsFactor, given: nil, form: NumberQuestion.Form()) else { return nil }
        let value = wantsFactor ? Optional(numbers.dropFirst().reduce(numbers[0]) { Rational.gcd($0, $1) }) : numbers.dropFirst().reduce(Optional(numbers[0])) { a, b in a.flatMap { Rational.lcm($0, b) } }
        guard let value else { return nil }
        return (value, found.lead)
    }

    private static func stem(_ word: String) -> String { let word = word.lowercased().split(separator: " ").last.map(String.init) ?? ""; return word.hasSuffix("s") ? String(word.dropLast()) : word }

    /// "Sausages are sold in packs of 10. Bread rolls are sold in packs of 8. Ali wants the same number of each. What is the smallest number of packs of each he must buy?"
    private static func packs(_ text: String) -> Problem? {
        guard has(#"\b(?:same|equal) number\b|\bone (?:[a-z]+ )?for (?:each|every)\b|\bnone (?:left|over)\b|\bno [a-z ]+ left\b"#, text), has(#"\b(?:smallest|least|minimum|lowest|fewest)\b"#, text) else { return nil }
        let pack = #"(?:packs?|packets?|boxes|box|bags?|cases?|trays?|cartons?|bundles?)"#
        var rest = Telling(text), names: [String] = [], sizes: [Int] = []
        while let found = rest.take(#"\b(?:(?:there are |and )?(\d+) ([a-z]+(?: [a-z]+)?) in (?:a|each|every) (\#(pack))|([a-z]+(?: (?!are|come|is|can)[a-z]+)?) (?:(?:are|is|come|can be) )?(?:only )?(?:sold |bought |packed )?in (\#(pack)) of (\d+)|(\#(pack)) of (\d+) ([a-z]+(?: [a-z]+)?))\b"#, leaving: "¶") {
            guard names.count < 3, let size = Int(found[1] + found[6] + found[8]) else { return nil }
            names.append((found[2] + found[4] + found[9]).lowercased().replacingOccurrences(of: #"^(?:and|the|while|but) "#, with: "", options: .regularExpression)); sizes.append(size)
        }
        guard sizes.count >= 2, Set(names.map(stem)).count == names.count, !rest.has(#"[\d£]"#) else { return nil }
        guard let asked = rest.take(#"(?:\#(ask)|how many) [^.?]*[.?]?$"#)?[0], !has(#"\b(?:cost|spend|pay|more|altogether|total)\b|(?<!none )(?<!nothing )\bleft\b"#, asked + rest.text) else { return nil }
        guard rest.isSpent(allowing: "same|equal|each|every|one|only|both|no|left|none|over|exactly|least|smallest|sold|and"), let (value, lead) = worked(sizes, wantsFactor: false) else { return nil }
        let isPacks = has("\\b\(pack)\\b", asked), wanted = names.indices.filter { has("\\b\(NSRegularExpression.escapedPattern(for: stem(names[$0])))", asked) }
        var steps = lead
        guard isPacks else {
            // How many of the things themselves.
            guard has(#"\bnumber\b|\bhow many\b"#, asked) else { return nil }
            return NumberWords.told("how many of each", "\(value)", steps)
        }
        steps.append(Step("Divide by what's in a pack", "You need that many of each, so divide by how many come in one pack.", names.indices.map { line("\(value) ÷ \(sizes[$0])", "\(value / sizes[$0]) of \(names[$0])") }))
        if wanted.count == 1, !has(#"\beach\b|\bboth\b"#, asked) { return NumberWords.told("how many packs", "\(value / sizes[wanted[0]])", steps) }
        return NumberWords.told("how many packs of each", names.indices.map { "\(value / sizes[$0]) of \(names[$0])" }.joined(separator: ", "), steps)
    }

    /// "Tiles are 12 cm by 15 cm. What is the side of the smallest square they can make?", "A floor is 240 cm by 180 cm. It's covered with square tiles, all whole. Find the largest tile."
    private static func squares(_ text: String) -> Problem? {
        guard has(#"\bsquares?\b"#, text) else { return nil }
        var rest = Telling(text)
        guard let found = rest.take(#"\b(\d+) ?(mm|cm|m|centimetres|metres)? (?:by|×|x) (\d+) ?(mm|cm|m|centimetres|metres)\b|\b(\d+) ?(mm|cm|m) long and (\d+) ?(mm|cm|m) wide\b"#), let a = Int(found[1] + found[5]), let b = Int(found[3] + found[7]), !rest.has(#"\d"#) else { return nil }
        let unit = found[4] + found[8], other = found[2] + found[6]
        guard other.isEmpty || other == unit, a != b, let asked = rest.take(#"(?:\#(ask)|how (?:long|big)) [^.?]*[.?]?$"#)?[0], has(#"\b(?:side|length|long|size|dimensions?|big)\b"#, asked), !has(#"\b(?:area|perimeter|cost|how many|number)\b"#, asked) else { return nil }
        // The smallest square made of rectangles, or the biggest square tile that covers a rectangle.
        let isMade = has(#"\b(?:smallest|least)\b[^.?]*\bsquare\b"#, asked) && has(#"\b(?:tiles?|cards?|rectangles?|bricks?|slabs?)\b"#, text), isCut = has(#"\b(?:largest|biggest|greatest|longest)\b"#, asked) && has(#"\bsquare (?:tiles?|pieces?|cards?|slabs?|carpet tiles?)\b|\bcut into (?:identical |equal )?squares\b"#, text)
        guard isMade != isCut, rest.isSpent(allowing: "square|squares|identical|equal|same|only|whole|all|each|no|left|none|over|without|exactly"), let (value, lead) = worked([a, b], wantsFactor: isCut) else { return nil }
        return NumberWords.told(isMade ? "the side of the smallest square" : "the side of the biggest tile", NumberWords.said(Rational(value), .measure(unit)), [Step(isMade ? "It has to be a multiple of both" : "It has to go into both", isMade ? "A whole number of tiles fits along each side, so the side is the lowest common multiple." : "A whole number of tiles fits along each side, so the tile's side is the highest common factor.", [])] + lead)
    }

    /// "Tom cuts a rope 36 m long and a rope 60 m long into pieces of equal length with none left over. What is the greatest possible length of each piece?", "24 pens and 36 pencils are put
    /// into identical packs with none left over. What is the greatest number of packs?"
    private static func pieces(_ text: String) -> Problem? {
        guard has(#"\b(?:greatest|largest|longest|biggest|highest|maximum|most|as long as possible|as (?:big|large) as possible)\b"#, text), has(#"\b(?:left over|leftover|no waste|without (?:any )?(?:waste|cutting)|none (?:left|over)|nothing left|no [a-z ]+ left|using all|uses all|used up|all (?:of )?(?:the|her|his|their)|exactly)\b|\bidentical\b|\bequal length|\bsame length|\bequal pieces\b"#, text), has(#"\b(?:equal|same|identical)\b"#, text) else { return nil }
        var rest = Telling(text)
        let amounts = rest.takeAmounts()
        guard (2...3).contains(amounts.count), amounts.allSatisfy({ $0.value.isInteger && $0.value.numerator > 1 }), !rest.has(#"[\d£%:]"#) else { return nil }
        guard let asked = rest.take(#"(?:\#(ask)|how many|how long) [^.?§]*[.?]?$"#)?[0], !has(#"\b(?:cost|area|perimeter|altogether|total|left)\b"#, asked) else { return nil }
        guard rest.isSpent(allowing: "each|every|equal|same|two|three|both|no|left|over|none|one|only|all|exactly|takes?|gives?|most|identical|then|without|pieces?"), let (value, lead) = worked(amounts.map { $0.value.numerator }, wantsFactor: true) else { return nil }
        if case .measure(let unit) = amounts[0].unit {
            // Lengths cut up: how long each piece is, all in one unit.
            guard amounts.allSatisfy({ $0.unit == amounts[0].unit }), NumberQuestion.unit(unit)?.kind == "length", has(#"\b(?:cut|cuts|pieces|lengths|divided|sawn)\b"#, text), has(#"\b(?:length|long|longest|size|side)\b"#, asked), !has(#"\brectang|\btiles?\b|\bfloor\b"#, text) || has(#"\bsquares?\b"#, text) else { return nil }
            return NumberWords.told("the longest piece", "\(value) \(unit)", lead)
        }
        // Things shared into identical packs: how many packs there can be.
        guard amounts.allSatisfy({ if case .count = $0.unit { true } else { false } }), has(#"\b(?:number of|how many|most)\b[^.?]*\b(?:packs?|packets?|bags?|boxes|groups?|teams?|parcels?|hampers?|bunches|kits?|sets?|bouquets?|baskets?|plates?|people|children|friends)\b"#, asked) else { return nil }
        return NumberWords.told("the greatest number", "\(value)", lead)
    }

    /// "Two bells ring together at 10 am. One rings every 20 minutes, the other every 25 minutes. After how many minutes will they next ring together?"
    private static func again(_ text: String) -> Problem? {
        guard has(#"\b(?:together|same time|at once|both|simultaneously)\b"#, text), has(#"\b(?:next|again|first)\b"#, text) else { return nil }
        guard let asked = groups(#"\b(?:after how (?:many (seconds|minutes|hours|days)|long)|how (?:many (seconds|minutes|hours|days)|long) (?:will it (?:be|take)|(?:is it|does it take) )[^.?]*?|in how many (seconds|minutes|hours|days)|(?:work out|find) (?:how (?:many (seconds|minutes|hours|days)|long)|the (?:number of (seconds|minutes|hours|days)|time (?:until|before)))) ?[^.?]*[.?]?$"#, in: text) else { return nil }
        var rest = Telling(text.replacingOccurrences(of: asked[0], with: " ")), counts: [Int] = [], unit = ""
        while let found = rest.take(#"\bevery (\d+) (seconds?|minutes?|hours?|days?)\b"#) {
            guard let n = Int(found[1]), unit.isEmpty || unit == found[2].lowercased() else { return nil }
            counts.append(n); unit = found[2].lowercased()
        }
        if counts.count >= 1, let more = rest.take(#"(?:,| and) (?:the other |another |one )?(?:every )?(\d+) (?:seconds?|minutes?|hours?|days?)\b"#), let n = Int(more[1]) { counts.append(n) }
        // The time they start from isn't needed for how long it is.
        while rest.take(#"\b(?:at |from )?(?:\d{1,2}(?:[:.]\d\d)? ?(?:am|pm|a\.m\.?|p\.m\.?)|\d{1,2}[:.]\d\d|noon|midday|midnight)"#) != nil {}
        let named = asked[1] + asked[2] + asked[3] + asked[4] + asked[5]
        guard (2...3).contains(counts.count), !rest.has(#"\d"#), rest.isSpent(allowing: "one|two|three|other|another|both|same|first|second|third|and|then|time|again|next"), named.isEmpty || stem(named) == stem(unit), !unit.isEmpty, let (value, lead) = worked(counts, wantsFactor: false) else { return nil }
        return NumberWords.told("when they're next together", "\(value) \(unit.hasSuffix("s") ? unit : unit + "s")", [Step("Find when both happen", "They happen together at every number that's a multiple of \(counts.count == 2 ? "both" : "them all"), so the next time is the lowest common multiple.", [])] + lead)
    }

    /// "The HCF of 24 and x is 8. x is between 30 and 50. x is not 32. Find x", "Two numbers have an HCF of 6 and an LCM of 60. Neither number is 6. Find the two numbers."
    private static func puzzle(_ text: String) -> Problem? {
        guard has(#"\b(?:hcf|highest common factor|lcm|lowest common multiple|least common multiple)\b"#, text) else { return nil }
        let hcf = #"(?:hcf|highest common factor)(?: \(hcf\))?"#, lcm = #"(?:lcm|(?:lowest|least) common multiple)(?: \(lcm\))?"#
        var rest = Telling(text)
        var tests: [(Int, Int) -> Bool] = [], told: [String] = [], other: Int?, isPair = false, top = 0
        func both(_ n: String) -> Int? { Int(n) }
        // About one unknown and a number.
        while let found = rest.take(#"\b(?:the )?(?:(\#(hcf))|(\#(lcm))) of (?:(\d+) and (?-i:([a-z]))|(?-i:([a-z])) and (\d+)) (?:is|=) (\d+)"#) {
            guard let known = Int(found[3] + found[6]), let value = Int(found[7]), known > 0, value > 0, other == nil || other == known else { return nil }
            other = known
            let isFactor = !found[1].isEmpty
            top = isFactor ? top : value
            tests.append { x, _ in isFactor ? Rational.gcd(known, x) == value : Rational.lcm(known, x) == value }
            told.append("The \(isFactor ? "HCF" : "LCM") of \(known) and it is \(value).")
        }
        if other == nil {
            // About two of them.
            guard let found = rest.take(#"\b(?:two (?:different )?(?:whole )?numbers have|the) (?:an? )?(?:\#(hcf)) of (?:two (?:different )?(?:whole )?numbers (?:is|=) )?(\d+),? (?:and|\. ?)? ?(?:their |the |an? )?(?:\#(lcm)) (?:of (?:the (?:same )?two numbers |the (?:two )?numbers |them )?)?(?:(?:is|=) )?(\d+)"#), let h = Int(found[1]), let l = Int(found[2]), h > 0, l % h == 0, l <= 100_000 else { return nil }
            isPair = true; top = l
            tests.append { x, y in x < y && Rational.gcd(x, y) == h && Rational.lcm(x, y) == l }
            told.append("Their HCF is \(h) and their LCM is \(l).")
            if let more = rest.take(#"\b(?:both (?:of the )?numbers are|each number is) (?:greater|more|bigger) than (\d+)"#), let n = Int(more[1]) { tests.append { x, y in x > n && y > n } }
            if let more = rest.take(#"\bneither(?: number| of (?:the numbers|them))? is (\d+)(?: or (\d+))?"#), let n = Int(more[1]) { let m = Int(more[2]) ?? n; tests.append { x, y in x != n && y != n && x != m && y != m } }
            if let more = rest.take(#"\b(?:both (?:of the )?numbers are|each number is) (?:less|smaller) than (\d+)"#), let n = Int(more[1]) { tests.append { x, y in x < n && y < n } }
        } else {
            // What else is said of it.
            while let more = rest.take(#"\b(?-i:[a-z]) is (?:a (?:(?:whole )?number )?)?between (\d+) and (\d+)|\b(\d+) < (?-i:[a-z]) < (\d+)"#), let a = Int(more[1] + more[3]), let b = Int(more[2] + more[4]) { tests.append { x, _ in x > a && x < b }; top = Swift.max(top, b); told.append("It's between \(a) and \(b).") }
            while let more = rest.take(#"(?:\b(?-i:[a-z]) is |\b(?:and|if) (?:it is |(?-i:[a-z]) is )?)(?:(not) )?(?:an? )?(?:(even|odd)|multiple of (\d+)|(\d+)|(greater|more|bigger|less|smaller) than (\d+))\b(?: number)?"#) {
                let isNot = !more[1].isEmpty
                if !more[2].isEmpty { let left = more[2].lowercased() == "odd" ? 1 : 0; tests.append { x, _ in (x % 2 == left) != isNot }; told.append("It's \(isNot ? "not " : "")\(more[2].lowercased()).") }
                else if let n = Int(more[3]), n > 0 { tests.append { x, _ in (x % n == 0) != isNot }; told.append("It's \(isNot ? "not " : "")a multiple of \(n).") }
                else if let n = Int(more[4]) { guard isNot else { return nil }; tests.append { x, _ in x != n }; told.append("It isn't \(n).") }
                else if let n = Int(more[6]) { let isMore = !has("less|smaller", more[5]); tests.append { x, _ in (isMore ? x > n : x < n) != isNot }; if !isMore, !isNot { top = Swift.max(top, n) }; told.append("It's \(isNot ? "not " : "")\(more[5].lowercased()) than \(n).") }
            }
        }
        guard rest.take(#"\b(?:\#(ask)) (?:the )?(?:value of )?(?:(?-i:[a-z])|(?:two )?numbers|possible values? (?:of|for) (?:(?-i:[a-z])|the (?:two )?numbers))[.?]?"#) != nil, !rest.has(#"\d"#), rest.isSpent(allowing: "and|if"), top > 0, top <= 100_000 else { return nil }
        // Every number that could be it. More than one, and the question isn't settled.
        var found: [(Int, Int)] = []
        if isPair {
            for x in 1...top where top % x == 0 { for y in x...top where top % y == 0 && tests.allSatisfy({ $0(x, y) }) { found.append((x, y)) } }
        } else { found = (1...top).filter { x in tests.allSatisfy { $0(x, 0) } }.map { ($0, 0) } }
        guard found.count == 1 else { return nil }
        return NumberWords.told(isPair ? "the two numbers" : "the number", isPair ? "\(found[0].0) and \(found[0].1)" : "\(found[0].0)", [Step("Put together what's told", told.joined(separator: " "), []), Step("Find what fits all of it", isPair ? "Two numbers multiply to make their HCF times their LCM. List the pairs that do, and keep the one that fits." : "List the numbers that fit one of the facts, then cross off any that break another.", isPair ? [line("\(found[0].0) × \(found[0].1)", "\(found[0].0 * found[0].1), the HCF times the LCM")] : [])])
    }
}
