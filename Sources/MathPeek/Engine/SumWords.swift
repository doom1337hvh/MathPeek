import Foundation

/// Sums said in words, "the product of 6 and 9", "Subtract 18 from 45", "three quarters of 60", "20% off £65". Each is
/// taken only where it's all there is to the question, with nothing in front or after that would change it.
enum SumWords {
    static func problem(_ input: String) -> Problem? {
        let words = input.lowercased()
        if words.contains("remainder"), let found = SumLines.remainder(input.replacingOccurrences(of: #"[\s⏎]+"#, with: " ", options: .regularExpression)) { return found }
        // "Fill in the missing number." with the sum after it, on its line or the next.
        if input.contains("="), input.contains(where: { "?□▢☐◻⬜_".contains($0) }) {
            let line = input.replacingOccurrences(of: #"[\s⏎]+"#, with: " ", options: .regularExpression)
            if SumLines.hasGap(line), let found = SumLines.problem(line) { return found }
        }
        guard ["product", "sum of", "total of", "difference", "half", "halve", "double", "twice", "treble", "triple", "third", "quarter", "fift", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "square of", "cube of", "power",
               "subtract", "take", "divide", "multiply", "add ", "quotient", "increase", "decrease", "reduce", "percentage", "percent of", "per cent", "% of", "% off", "/", "lots of", "share", "how much is", "what do you get", "index", "indices", "root of", "base ", "square ", "cube ", "er than ", "less than ", "more than "].contains(where: words.contains), let line = onlyLine(input) else { return nil }
        if let power = asPower(line) {
            var problem = power
            problem.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
            return problem
        }
        guard let found = read(line), var problem = Parser.problem(found.sum), case .evaluate = problem.kind else { return nil }
        problem.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        problem.lead = [Step(found.title, found.why)] + problem.lead
        if found.isPercentage {
            problem.unit = .measure("%")
            problem.usesDecimals = true
        }
        return problem
    }

    /// The question's one line, without its number, its marks and the space for its answer.
    private static func onlyLine(_ input: String) -> String? {
        let lines = input.replacingOccurrences(of: "⏎", with: "\n").components(separatedBy: "\n").map { line in
            line.replacingOccurrences(of: #"\s*(?:[\[(]\s*\d{1,2}(?:\s*marks?)?\s*[\])])\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"^\s*(?:Q ?)?(?:\d{1,2}(?:[.)]|(?=\s+[A-Z(]))\s*)?(?:\(?[a-h]\)|\((?:i{1,3}|iv|v)\))?\s*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"^[_.…\s]+$|^(?:answer\b)?[\s:=_.…]*$"#, with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        return lines.count == 1 ? lines[0] : nil
    }

    /// "Write 3 × 3 × 3 × 3 as a power", "Write 5 × 5 × 2 × 2 × 2 in index form": the same numbers gathered up, not worked out.
    private static func asPower(_ line: String) -> Problem? {
        guard let found = groups(#"^(?:write|express|simplify|give) (\d{1,3}(?: ?[×x*] ?\d{1,3})+),? (?:as a (?:single )?power(?: of \d{1,3})?|as (?:a product of )?powers|(?:in|using) (?:index (?:form|notation)|indices|powers))"# + end, line) else { return nil }
        let numbers = found[1].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        var order: [Int] = [], counts: [Int: Int] = [:]
        for number in numbers {
            if counts[number] == nil { order.append(number) }
            counts[number, default: 0] += 1
        }
        // (A single power has one number in it, the one that's asked for.)
        let named = line.range(of: #"power of \d+"#, options: [.regularExpression, .caseInsensitive]).flatMap { Int(line[$0].filter(\.isNumber)) }
        let isSingle = line.range(of: #"as a (?:single )?power"#, options: [.regularExpression, .caseInsensitive]) != nil
        guard counts.values.contains(where: { $0 > 1 }), !isSingle || order.count == 1, named == nil || named == order[0] else { return nil }
        let answer = order.map { number in "\(number)" + (counts[number]! > 1 ? String(String(counts[number]!).map { ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"][Int(String($0))!] }) : "") }.joined(separator: " × ")
        var problem = Problem(kind: .worded(question: found[1].replacingOccurrences(of: #" ?[x*×] ?"#, with: " × ", options: .regularExpression), answers: [MathLine(.symbol(answer))]), text: line, usesDecimals: false)
        problem.lead = [Step("Count how many of each number are multiplied", order.map { "\($0) is there \(counts[$0]! == 1 ? "once" : counts[$0]! == 2 ? "twice" : "\(counts[$0]!) times")" }.joined(separator: ", ") + ". That count is its power.")]
        return problem
    }

    private struct Found {
        var sum: String, title: String, why: String
        var isPercentage = false
    }

    /// A number with a sign and another number after it, following "the square root of".
    static let sumAfterRoot = #"\s*[-−]?\d[\d.,]*\s*(?:[+×÷*/x]\s*|[-−]\s*(?=\d|\())[-−\d(√]"#

    /// A number as it stands in such a question, with its £ or its unit.
    private static let amount = #"(?:[-−]?(?:£|\$|€)?\d[\d,]*(?:\.\d+)?(?: ?[½¼¾⅓⅔]| \d{1,2}/\d{1,2}(?!\d)|/\d+)?(?:\^\d+|[²³⁴])?(?: ?(?:cm|mm|km|m|kg|g|ml|l|p))?(?![\w/]|\.\d))"#
    private static let ask = #"^(?:(?:please )?(?:work out|calculate|find|what is|what's|write down|evaluate|give|state)(?: the value of)? )?(?:the )?"#
    private static let end = #"\s*[.?]?$"#

    private static func groups(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: .caseInsensitive), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]).trimmingCharacters(in: .whitespaces) } ?? "" }
    }

    /// Kept together where it's more than a number: (−3), (2/3).
    private static func held(_ amount: String) -> String {
        amount.contains(where: { "-−/^ ".contains($0) }) && !amount.contains(where: \.isLetter) ? "(\(amount))" : amount
    }

    private static func read(_ raw: String) -> Found? {
        let line = raw.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).replacingOccurrences(of: #"(?<=\d) ?per ?cent\b"#, with: "%", options: [.regularExpression, .caseInsensitive])
        // "How much is 15% of £80?", "What do you get when you multiply 7 by 8?": the same sums, asked another way.
        if let found = groups(#"^how much is (.*\d.*?)"# + end, line) {
            if let known = read(found[1]) { return known }
            if found[1].range(of: #"^(?:£?\d[\d,]*(?:\.\d+)?%?|[ ()+\-−×÷*/]| of | x )+$"#, options: .regularExpression) != nil {
                if let share = groups(#"^(\d+(?:\.\d+)?)% of [^%]+$"#, found[1]) { return Found(sum: found[1], title: "Find 1%, then \(share[1])%", why: "Divide by 100 for 1%, then multiply by \(share[1]).") }
                return Found(sum: found[1], title: "Work it out in the right order", why: "Brackets first, then × and ÷, then + and −.")
            }
            return nil
        }
        if let found = groups(#"^what do you get (?:if|when) you (.*\d.*?)"# + end, line) { return read(found[1]) }
        // The 4th root of 16, log base 2 of 8.
        if let found = groups(ask + #"(\d{1,2})(?:th|rd|nd) root of (\#(amount))"# + end, line), let root = Int(found[1]), root > 1, !found[2].contains(where: { $0.isLetter || "£$€".contains($0) }) {
            return Found(sum: "\(held(found[2]))^(1/\(root))", title: root == 3 ? "Find the number that cubes to make \(found[2])" : "Find the number whose power \(root) is \(found[2])", why: "\(root) of it multiplied together make \(found[2]).")
        }
        if let found = groups(ask + #"(?:positive )?(square|cube) root of (\#(amount))"# + end, line), !found[2].contains(where: { $0.isLetter || "£$€".contains($0) }) {
            let isCube = found[1].lowercased() == "cube"
            return Found(sum: "\(isCube ? "∛" : "√")(\(found[2]))", title: "Find the number that \(isCube ? "cubes" : "squares") to make \(found[2])", why: isCube ? "Three of it multiplied together make \(found[2])." : "Multiplied by itself, it makes \(found[2]).")
        }
        if let found = groups(ask + #"log(?:arithm)?,? (?:to )?(?:the )?base (\d{1,2}) of (\#(amount))"# + end, line), !found[2].contains(where: \.isLetter) {
            return Found(sum: "log_\(found[1])(\(found[2]))", title: "Find which power of \(found[1]) makes \(found[2])", why: "A log is the power the base is raised to.")
        }
        // 5 more than −3, "Write down the number that is 10 less than 304".
        if let found = groups(#"^(?:(?:what(?: number)? is|what's|work out|find|write down|calculate|give)(?: the)?(?: number| value| temperature)?(?: that is| that's| which is)? )?(\#(amount)) (more|less|greater|bigger|smaller|fewer|lower|higher) than (\#(amount))"# + end, line), unit(found[1]) == unit(found[3]) {
            let word = found[2].lowercased(), isMore = ["more", "greater", "bigger", "higher"].contains(word)
            // ("9 greater than 4" by itself only says which is larger.)
            guard ["more", "less"].contains(word) || !line.first!.isNumber else { return nil }
            return Found(sum: "\(held(found[3])) \(isMore ? "+" : "−") \(held(found[1]))", title: "Start from \(found[3]) and \(isMore ? "add" : "take away") \(found[1])", why: isMore ? "“More than” means add it on." : "“Less than” means take it away.")
        }
        // The product of 6 and 9, the sum of 3, 4 and 5.
        if let found = groups(ask + #"(product|sum|total) of (\#(amount)(?:, ?\#(amount))*),? and (\#(amount))"# + end, line) {
            let isProduct = found[1].lowercased() == "product"
            let parts = found[2].components(separatedBy: ", ") + [found[3]]
            return Found(sum: parts.map(held).joined(separator: isProduct ? " × " : " + "), title: isProduct ? "Multiply the numbers" : "Add the numbers", why: isProduct ? "The product is what they multiply to." : "The \(found[1].lowercased()) is what they add up to.")
        }
        if let found = groups(ask + #"difference (?:between|of) (\#(amount)) and (\#(amount))"# + end, line) {
            // (Which is larger is only plain where they're in the same unit.)
            guard unit(found[1]) == unit(found[2]), let first = size(found[1]), let second = size(found[2]) else { return nil }
            return Found(sum: first < second ? "\(held(found[2])) − \(held(found[1]))" : "\(held(found[1])) − \(held(found[2]))", title: "Take the smaller from the larger", why: "The difference is how far apart they are.")
        }
        // The sum of 3 × 4 and 5: each part is worked out first.
        let part = #"([-−(√]*\d[\d.()+\-−×÷*/^²³√ ]*?)"#
        // (And 4 more than 3 × 5.)
        if let found = groups(#"^(?:(?:what(?: number)? is|what's|work out|find|write down|calculate|give)(?: the)?(?: number| value)?(?: that is| that's| which is)? )?(\#(amount)) (more|less) than "# + part + end, line), !found[1].contains(where: \.isLetter), Parser.expression(found[3]) != nil {
            let isMore = found[2].lowercased() == "more"
            return Found(sum: "(\(found[3])) \(isMore ? "+" : "−") \(held(found[1]))", title: "Work out \(found[3].count <= 14 ? found[3] : "the sum"), then \(isMore ? "add" : "take away") \(found[1])", why: isMore ? "“More than” means add it on." : "“Less than” means take it away.")
        }
        if let found = groups(ask + "(product|sum|total|difference) (?:of|between) " + part + " and " + part + end, line), (found[2] + found[3]).contains(where: { "+×÷*²³√^".contains($0) }) {
            guard let first = Parser.expression(found[2])?.evaluate(), let second = Parser.expression(found[3])?.evaluate() else { return nil }
            switch found[1].lowercased() {
            case "product": return Found(sum: "(\(found[2])) × (\(found[3]))", title: "Work out each part, then multiply them", why: "The product is what they multiply to.")
            case "difference": return Found(sum: first < second ? "(\(found[3])) − (\(found[2]))" : "(\(found[2])) − (\(found[3]))", title: "Work out both, then take the smaller away", why: "The difference is how far apart they are.")
            default: return Found(sum: "(\(found[2])) + (\(found[3]))", title: "Work out each part, then add them", why: "The \(found[1].lowercased()) is what they add up to.")
            }
        }
        if let found = groups(ask + #"quotient (?:of|when) (\#(amount)) (?:and|is divided by) (\#(amount))"# + end, line) {
            return Found(sum: "\(held(found[1])) ÷ \(held(found[2]))", title: "Divide \(found[1]) by \(found[2])", why: "The quotient is what dividing gives.")
        }
        // Half of 86, three quarters of 60, double 37.
        if let found = groups(ask + #"(half(?: of)?|(?:(?:a|one|two|three|four|five|six|seven|eight|nine)[ -])?(?:thirds?|quarters?|fifths?|sixths?|sevenths?|eighths?|ninths?|tenths?) of|double|twice|treble|triple) (\#(amount))"# + end, line) {
            let word = found[1].lowercased()
            if word.hasPrefix("half") { return Found(sum: "\(held(found[2])) ÷ 2", title: "Divide \(found[2]) by 2", why: "That's what half of something is.") }
            if ["double", "twice"].contains(word) { return Found(sum: "\(held(found[2])) × 2", title: "Multiply \(found[2]) by 2", why: "That's what doubling means.") }
            if ["treble", "triple"].contains(word) { return Found(sum: "\(held(found[2])) × 3", title: "Multiply \(found[2]) by 3", why: "That's what trebling means.") }
            let names = ["third": 3, "quarter": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10], counts = ["a": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9]
            guard let bottom = names.first(where: { word.contains($0.key) })?.value, let name = names.first(where: { $0.value == bottom })?.key else { return nil }
            let top = word.split(whereSeparator: { " -".contains($0) }).first.flatMap { counts[String($0)] } ?? 1
            guard top < bottom, (top > 1) == word.contains(name + "s") else { return nil }
            return Found(sum: "\(held(found[2])) ÷ \(bottom)" + (top > 1 ? " × \(top)" : ""), title: top > 1 ? "Find one \(name), then \(top) of them" : "Find one \(name)", why: "Divide by \(bottom)" + (top > 1 ? ", then multiply by \(top)." : "."))
        }
        if let found = groups(ask + #"(square|cube) of (\#(amount))"# + end, line), !found[2].contains(where: { "²³⁴^£$€".contains($0) || $0.isLetter }) {
            let isSquare = found[1].lowercased() == "square"
            return Found(sum: "\(held(found[2]))\(isSquare ? "²" : "³")", title: isSquare ? "Multiply \(found[2]) by itself" : "Multiply three copies of \(found[2]) together", why: isSquare ? "That's what squaring means." : "Cubing is multiplying a number by itself, and by itself again.")
        }
        if let found = groups(ask + #"(\#(amount)) (?:raised )?to the power(?: of)? (\d{1,2}|[-−]\d)"# + end, line), !found[1].contains(where: { "²³⁴^£$€".contains($0) || $0.isLetter }) {
            return Found(sum: "\(held(found[1]))^(\(found[2]))", title: (Int(found[2]) ?? 0) > 1 ? "Multiply \(found[2]) copies of \(found[1]) together" : "Think what the power means", why: (Int(found[2]) ?? 0) > 1 ? "That's what the power says to do." : found[2].hasPrefix("0") ? "Any number except 0 to the power 0 comes to the same thing." : "A minus in a power turns the number upside down.")
        }
        if let found = groups(#"^(square|cube) (\#(amount))"# + end, line), !found[2].contains(where: { "²³⁴^£$€".contains($0) || $0.isLetter }) {
            let isSquare = found[1].lowercased() == "square"
            return Found(sum: "\(held(found[2]))\(isSquare ? "²" : "³")", title: isSquare ? "Multiply \(found[2]) by itself" : "Multiply three copies of \(found[2]) together", why: isSquare ? "That's what squaring means." : "Cubing is multiplying a number by itself, and by itself again.")
        }
        // Subtract 18 from 45, divide 156 by 12.
        if let found = groups(#"^from (\#(amount)),? (?:subtract|take(?: away)?) (\#(amount))"# + end, line) {
            return Found(sum: "\(held(found[1])) − \(held(found[2]))", title: "Start from \(found[1]) and take \(found[2]) away", why: "")
        }
        if let found = groups(#"^multiply (\#(amount)) by itself"# + end, line), !found[1].contains(where: \.isLetter) {
            return Found(sum: "\(held(found[1])) × \(held(found[1]))", title: "Multiply \(found[1]) by \(found[1])", why: "“By itself” means the same number twice.")
        }
        if let found = groups(ask + #"(\d+) lots of (\#(amount))"# + end, line) {
            return Found(sum: "\(found[1]) × \(held(found[2]))", title: "Multiply \(found[2]) by \(found[1])", why: "“Lots of” means multiplied by.")
        }
        // Shared equally between 6 friends, divided into 3 equal parts.
        if let found = groups(#"^(?:share|divide|split) (\#(amount)) equally (?:between|among|amongst|by) (\d+)(?: [a-z]+)?"# + end, line) ?? groups(#"^(?:share|divide|split) (\#(amount)) into (\d+) equal (?:parts|shares|amounts|groups|pieces)"# + end, line) {
            return Found(sum: "\(held(found[1])) ÷ \(found[2])", title: "Divide \(found[1]) by \(found[2])", why: "Sharing equally is dividing.")
        }
        if let found = groups(#"^(?:subtract|take(?: away)?) (\#(amount)) (?:away )?from (\#(amount))"# + end, line) {
            return Found(sum: "\(held(found[2])) − \(held(found[1]))", title: "Start from \(found[2]) and take \(found[1]) away", why: "Taking away “from \(found[2])” means \(found[2]) comes first.")
        }
        if let found = groups(#"^(divide|multiply) (\#(amount)) by (\#(amount))"# + end, line) {
            let isDivided = found[1].lowercased() == "divide", first = found[2], second = found[3], (title, why) = way(isDivided: isDivided, first, second)
            return Found(sum: "\(held(first)) \(isDivided ? "÷" : "×") \(held(second))", title: title, why: why)
        }
        if let found = groups(#"^halve (\#(amount))"# + end, line) { return Found(sum: "\(held(found[1])) ÷ 2", title: "Divide \(found[1]) by 2", why: "That's what halving means.") }
        if let found = groups(#"^add (?:together )?(\#(amount)(?:, ?\#(amount))*),? (?:and|to) (\#(amount))"# + end, line) {
            return Found(sum: (found[1].components(separatedBy: ", ") + [found[2]]).map(held).joined(separator: " + "), title: "Add the numbers", why: line.contains("/") || line.contains("^") ? "" : "Line up the units, tens and hundreds (and any decimal points), and carry what's over 9.")
        }
        // Increase £240 by 12%, 20% off £65.
        let percent = #"(\d+(?:\.\d+)?|\d* ?[½¼¾⅓⅔]) ?%"#
        if let found = groups(#"^(?:work out |calculate |find )?(increase|raise|decrease|reduce) (\#(amount)) by \#(percent)"# + end, line) {
            let isUp = ["increase", "raise"].contains(found[1].lowercased())
            return Found(sum: "\(held(found[2])) \(isUp ? "+" : "−") \(found[3])%", title: isUp ? "Find the percentage and add it on" : "Find the percentage and take it off", why: "\(found[3])% of \(found[2]) is \(found[2]) × \(found[3]) ÷ 100.")
        }
        // Decrease £60 by a quarter of it, written 1/4.
        if let found = groups(#"^(?:work out |calculate |find )?(increase|raise|decrease|reduce) (\#(amount)) by (\d{1,2})/(\d{1,2})"# + end, line), let top = Int(found[3]), let bottom = Int(found[4]), top < bottom {
            let isUp = ["increase", "raise"].contains(found[1].lowercased())
            return Found(sum: "\(held(found[2])) \(isUp ? "+" : "−") \(held(found[2])) ÷ \(bottom) × \(top)", title: isUp ? "Find the fraction of it and add it on" : "Find the fraction of it and take it off", why: "\(top)/\(bottom) of \(found[2]) is \(found[2]) ÷ \(bottom) × \(top).")
        }
        // 2/3 of 45 kg, 15% of 60 m: so much of an amount is measured as the amount is. (Of a plain number they're sums as they stand.)
        if let found = groups(ask + #"(\d{1,2})/(\d{1,2}) of (\#(amount))"# + end, line), found[3].contains(where: \.isLetter), found[2] != "0" {
            return Found(sum: "\(held(found[3])) ÷ \(found[2]) × \(found[1])", title: found[1] == "1" ? "Divide \(found[3]) by \(found[2])" : "Divide by \(found[2]), then multiply by \(found[1])", why: "The bottom of the fraction says how many equal parts to make, and the top says how many of them you want.")
        }
        if let found = groups(ask + percent + #" of (\#(amount))"# + end, line), found[2].contains(where: \.isLetter) || line != raw {
            return Found(sum: "\(held(found[2])) × \(found[1]) ÷ 100", title: "Find 1%, then \(found[1])%", why: "Divide by 100 for 1%, then multiply by \(found[1]).")
        }
        if let found = groups(ask + percent + #" off (\#(amount))"# + end, line) {
            return Found(sum: "\(held(found[2])) − \(found[1])%", title: "Find the percentage and take it off", why: "\(found[1])% of \(found[2]) is \(found[2]) × \(found[1]) ÷ 100.")
        }
        // 40 as a percentage of 160.
        if let found = groups(#"^(?:(?:work out|calculate|find|what is|what's|write|express|give) )?(\#(amount)) as a percentage of (\#(amount))"# + end, line), !(found[1] + found[2]).contains("%") {
            return Found(sum: "\(held(found[1])) ÷ \(held(found[2])) × 100", title: "Write one over the other, then turn it into hundredths", why: "Divide by the amount it's a percentage of, and multiply by 100.", isPercentage: true)
        }
        // What percentage of 80 is 20?
        if let found = groups(#"^(?:work out |calculate |find )?what (?:percentage|percent|per cent) of (\#(amount)) is (\#(amount))"# + end, line) {
            return Found(sum: "\(held(found[2])) ÷ \(held(found[1])) × 100", title: "Write one over the other, then turn it into hundredths", why: "Divide by the amount it's a percentage of, and multiply by 100.", isPercentage: true)
        }
        return nil
    }

    /// How two numbers are multiplied or divided on paper.
    static func way(isDivided: Bool, _ first: String, _ second: String) -> (title: String, why: String) {
        let both = first + second
        if both.contains(where: { "/½¼¾⅓⅔^²³⁴%-−".contains($0) }) { return (isDivided ? "Divide \(first) by \(second)" : "Multiply \(first) by \(second)", "") }
        if isDivided {
            if second.contains(".") { return ("Make \(second) a whole number first", "Multiply both numbers by 10, or by 100. What one divided by the other comes to stays the same.") }
            return ("Divide \(first) by \(second)", "Divide a digit at a time from the left, carrying what's left over.")
        }
        if both.allSatisfy(\.isNumber) { return ("Multiply \(first) by \(second)", both.count > 2 ? "Split one of the numbers up, multiply each part, then add the parts." : "") }
        return ("Multiply \(first) by \(second)", both.contains(".") ? "Leave the points out while you multiply, then put back as many digits after the point as there were altogether." : "")
    }

    private static func unit(_ amount: String) -> String { amount.filter { $0.isLetter || "£$€".contains($0) } }

    private static func size(_ amount: String) -> Double? { Parser.expression(amount.filter { !$0.isLetter && !"£$€".contains($0) })?.evaluate() }
}
