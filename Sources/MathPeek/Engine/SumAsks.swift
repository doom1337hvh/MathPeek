import Foundation

/// A sum said in words, read word by word: "Subtract 3 × 4 from 50", "the square of the sum of 3 and 5", "How much more is 3/5 of 90 than 2/3 of 75?",
/// "Work out 48 ÷ 6. Square your answer." Amounts sit inside one another as the words do, an instruction acts on the whole amounts it names, and one that
/// comes after another goes on from its answer. Every word has to have its place in that: where one hasn't, or where the words could be
/// taken two ways ("half of 6 + 4"), nothing is made of the question.
struct SumAsks {
    static func problem(_ input: String) -> Problem? {
        // ("… and round your answer to the nearest whole number": a sentence of its own.)
        let input = input.replacingOccurrences(of: #",? and (?:round|give) your answer to (?=the nearest)"#, with: ". Round your answer to ", options: .regularExpression)
        guard input.count < 400, input.contains(where: { $0.isNumber || "½¼¾⅓⅔".contains($0) }) else { return nil }
        let lower = input.lowercased()
        guard cues.contains(where: { lower.contains($0) }) else { return nil }
        // (A page's instruction run on into the line under it: the sum is that line by itself.)
        guard input.contains("\n") || !says(#"^\W*(?:answer all|show (?:all )?your)\b|^[^a-z.?]*\d[^a-z.?]*(?:of [^a-z.?]*)?(?<=[\d%)²³ ]) (?:give|show|write|leave) (?:your|all)\b"#, input) else { return nil }
        return known.value(for: input) { read(input) }
    }

    /// "The answer to 14.3 × 5 is 71.5" by itself: something told, with nothing asked yet, so its answer isn't one to give.
    static func isOnlyTold(_ input: String) -> Bool {
        guard input.count < 200, says(#"^\W*the (?:answer|result|value) (?:to|of) .*\d.* is .*\d|\bcalculator\b.*\d"#, input), let sentences = sentences(input), !sentences.isEmpty else { return false }
        return sentences.allSatisfy { sentence in
            guard let tokens = tokens(sentence) else { return false }
            var reader = SumAsks()
            reader.tokens = tokens
            return reader.isFact() || isAside(sentence)
        }
    }

    private static let known = Memo<Problem?>()
    /// Words of which such a question has at least one.
    private static let cues = ["add", "subtract", "take", "taking", "deduct", "multipl", "divid", "increas", "decreas", "reduc", "halv", "half", "doubl", "twice", "treb", "tripl", "squar", "cub", "root", "product", "sum of", "total of", "difference",
                               "quotient", "more", "less", "fewer", "greater", "answer", "result", " times", "remainder", "what number", "reciprocal", "power", " and ", "use ", "using", "shows", "reads", "=", "plus", "minus", "lots of", "third", "quarter", "fifth", " off ",
                               "bigger", "smaller", "larger", "raise", "of what"]

    // MARK: Amounts

    /// How loosely an amount holds together: one number, things multiplied or divided, things added or taken away.
    private enum Hold { case one, product, sum }

    private struct Amount {
        var text: String
        var hold: Hold
        /// Ends in words that what comes next could belong to as well: "half of 20" before "plus 6".
        var isOpen = false
        /// Written as maths in the question, not put together out of words.
        var isTyped = false
        /// It in a sum with others: bracketed unless it's one number.
        var held: String { hold == .one && !text.hasPrefix("−") && !text.hasPrefix("-") ? text : "(\(text))" }
        /// It as the bottom of a power.
        var based: String { text.allSatisfy({ $0.isNumber || $0 == "." }) ? text : "(\(text))" }
        var isPercentage: Bool { text.hasSuffix("%") && text.dropLast().allSatisfy { $0.isNumber || $0 == "." || $0 == " " } }
        var isFraction: Bool { text.range(of: #"^\d{1,4} ?/ ?\d{1,4}$|^[½¼¾⅓⅔]$|^0?\.\d+$"#, options: .regularExpression) != nil }
    }

    private enum Token: Equatable { case word(String), maths(String), comma, equals }

    private typealias Note = (title: String, why: String)

    private var tokens: [Token] = []
    private var index = 0
    /// What has been worked out so far, which "your answer" is.
    private var answer: Amount?
    private var notes: [Note] = []
    private var steps: [Step] = []
    /// Whether the words did more than say "work out" of a sum that's there already.
    private var isSaid = false
    private var usedAnswer = false
    /// "3 + 4 × 5 = 35": what the question tells, true or not.
    private var claims: [(left: Amount, right: Amount)] = []
    private var displayed: Amount?
    /// What someone in the question sets out to work out, before it says what they got.
    private var tried: Amount?

    // MARK: The question as a whole

    private static func read(_ input: String) -> Problem? {
        guard let sentences = sentences(input) else { return nil }
        var reader = SumAsks(), asks: [[Amount]] = [], isWrong = false, isFormed = false, isRounded = false
        for sentence in sentences {
            if isAside(sentence) { continue }
            if says(#"\b(?:is|was|are) (?:wrong|incorrect|not correct|not right)$|\bmade (?:a|an|one) (?:mistake|error)$"#, sentence), !sentence.contains(where: \.isNumber) { isWrong = true; continue }
            if says(#"^(?:here|this|below|look) (?:is|are|at) [^\d]*\b(?:working|answers?|calculations?|sum|method|homework|attempt|solution)$"#, sentence) { continue }
            let bare = withoutForm(sentence)
            if bare != sentence { isFormed = true; isRounded = isRounded || says(#"\b(?:to|off)\b[^.]*\b(?:places?|dp|figures?|figs?|sf|nearest)\b"#, sentence) }
            guard !bare.isEmpty else { continue }
            // (An answer already rounded, or put another way, isn't what the next step goes on from.)
            if isFormed, bare == sentence, !asks.isEmpty, isRounded { return nil }
            guard let tokens = tokens(bare), !tokens.isEmpty else { return nil }
            reader.tokens = tokens
            reader.index = 0
            if reader.isFact() { continue }
            // "Sam is wrong. Work out the correct answer."
            if says(#"^(?:so |now |then )?(?:work out|find|write down|give|calculate|what is|what's|state|what should)(?: be)? (?:the|his|her|their) (?:correct|right|actual|true) (?:answer|value|result|calculation)$"#, bare) {
                guard reader.claims.count == 1, asks.isEmpty, let claim = reader.claims.first, let left = size(claim.left), let right = size(claim.right), abs(left - right) > 1e-9 * max(1, abs(left)) else { return nil }
                reader.notes = [("Work it out in the right order", "Brackets first, then powers, then multiplying and dividing, then adding and taking away.")]
                asks.append([claim.left])
                reader.answer = claim.left
                reader.isSaid = true
                continue
            }
            guard let found = reader.sentence(after: !asks.isEmpty) else { return nil }
            // (Two instructions with nothing to do with each other are two questions, unless the second follows from the first: "Hence write down 1.5 × 1.2".)
            if let first = asks.last, !reader.usedAnswer {
                guard asks.count == 1, first.count + found.count <= 3, says(#"^(?:and )?(?:hence|so|therefore|use (?:this|your)|using (?:this|your))\b"#, bare) else { return nil }
                reader.isSaid = true
                (reader.steps, reader.notes) = ([], [])
                asks = [first + found]
                continue
            }
            asks.append(found)
        }
        _ = isWrong
        if asks.isEmpty, let shown = reader.displayed, isRounded {
            reader.isSaid = true
            asks = [[shown]]
        }
        guard let wanted = asks.last, reader.isSaid || !reader.claims.isEmpty else { return nil }
        return reader.finished(wanted, of: input)
    }

    /// The question's sentences, without its number, its marks and the space for its answer. A line that only carries on the one above is joined to it.
    private static func sentences(_ input: String) -> [String]? {
        let lines = input.replacingOccurrences(of: "⏎", with: "\n").components(separatedBy: "\n").map { line in
            line.replacingOccurrences(of: #"\s*(?:[\[(]\s*\d{1,2}(?:\s*marks?)?\s*[\])])\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"^\s*(?:Q ?)?(?:\d{1,2}(?:[.)](?!\d)|(?=\s+[A-Z(]))\s*)?(?:\(?[a-h]\)|\((?:i{1,3}|iv|v)\))?\s*"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"^[_.…\s]+$|^(?:answer\b)?[\s:=_.…]*$|[_…\s]*(?:_{2,}|\.{3,}|…)[_…\s]*$"#, with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        guard var text = lines.first, lines.count <= 8 else { return nil }
        for line in lines.dropFirst() {
            let isNew = line.first!.isUppercase || ".?!".contains(text.last!) || (line.first!.isNumber && (text.last!.isNumber || ")²³".contains(text.last!)))
            text += (isNew ? " ¶ " : " ") + line
        }
        text = text.replacingOccurrences(of: #"\bd\. ?p\b\.?"#, with: "dp", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"\bs\. ?f\b\.?"#, with: "sf", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"(?<=\d) ?per ?cent\b"#, with: "%", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: "’", with: "'")
        // Three quarters is 3/4, and a half of something a half.
        let bottoms = ["third": 3, "quarter": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10, "half": 2, "halves": 2], tops = ["a": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9]
        // ("Four and a half" is a number by itself, and isn't read here.)
        guard !says(#"\band (?:a|one|three) (?:half|quarters?|thirds?)\b(?! of)"#, text) else { return nil }
        if let regex = Patterns.expression(pattern: #"\b(a|one|two|three|four|five|six|seven|eight|nine)[ -](third|quarter|fifth|sixth|seventh|eighth|ninth|tenth|half)s?\b"#, options: .caseInsensitive) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let a = Range(match.range(at: 1), in: text), let b = Range(match.range(at: 2), in: text),
                      let top = tops[text[a].lowercased()], let bottom = bottoms[text[b].lowercased()], top < bottom else { return nil }
                text.replaceSubrange(whole, with: "\(top)/\(bottom)")
            }
        }
        text = Words.numbered(text).replacingOccurrences(of: #"\bone(?= (?:more|less) than\b)"#, with: "1", options: [.regularExpression, .caseInsensitive])
        return text.replacingOccurrences(of: #"(?<=[^\s\d][.?!]|\d[.?!])\s+"#, with: " ¶ ", options: .regularExpression).components(separatedBy: "¶")
            .map { $0.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .?!:")) }.filter { !$0.isEmpty }
    }

    private static func says(_ pattern: String, _ text: String) -> Bool {
        guard let regex = Patterns.expression(pattern: pattern, options: .caseInsensitive) else { return false }
        return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// What a page says round its sums that asks nothing: "Show your working", "You may use a calculator", "Write down all the figures on your calculator display".
    static func isAside(_ sentence: String) -> Bool {
        guard !sentence.contains(where: \.isNumber) else { return false }
        return says(#"^(?:(?:you|please|remember|make sure|do|don't|always|never) ?(?:must|should|may|can|will|need|not|to|are|allowed|you)*[^.]*|show [^.]*|write (?:down )?all [^.]*|write down [^.]*(?:display|calculator)|without [^.]*|use (?:a|your) calculator|calculators?[^.]*|(?:non-)?calculator|check your answers?|answer all [^.]*)$"#, sentence)
            && !says(#"\b(?:square|cube|halve|double|treble|triple|add|subtract|multiply|divide|half|twice|estimate|explain|why)\b"#, sentence)
    }

    // MARK: What wasn't read

    /// Whether the words round a sum do something with it, or ask something about it, beyond working it out. Nothing was made of them where this is asked, so
    /// the sum by itself isn't the answer: "Add 7 to each number: 3 × 4", "How many digits has the answer to 25 × 4?"
    static func isMoreToDo(_ words: String, _ solution: Solution) -> Bool {
        guard case .evaluate = solution.problem.kind else { return false }
        if AnswerForms.isBeyond(words, solution) { return true }
        guard acting.contains(where: { words.contains($0) }) else { return false }
        func squeezed(_ text: String) -> String {
            text.lowercased().replacingOccurrences(of: "[−–]", with: "-", options: .regularExpression).replacingOccurrences(of: "×", with: "x")
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .?"))
        }
        guard let sentences = sentences(words) else { return false }
        let own = squeezed(solution.problem.text)
        // ("How long will that take?" in a chat round a sum, where nothing but the sum has a number in it, asks nothing of it.)
        let isChat = sentences.allSatisfy { !squeezed($0).replacingOccurrences(of: own, with: " ").contains(where: \.isNumber) }
        return sentences.contains { sentence in
            guard !isAside(sentence), !(isChat && Asked.isSmallTalk(sentence)) else { return false }
            // (What's said inside the sum is part of it: "15% of 80 minus the square of 3".)
            let rest = squeezed(withoutForm(sentence)).replacingOccurrences(of: own, with: " ")
            return says(doing, rest)
        }
    }

    private static let acting = ["add", "subtract", "take", "multipl", "divid", "halv", "half", "doubl", "treble", "triple", "square", "cube", "sum of", "product of", "difference", "quotient", "remainder", "reciprocal", "twice", " than", "how many", "how much", "digit", "decimal place",
                                 "whole number", "mistake", "wrong", "answer", "result", "plus", "minus", "times"]
    private static let doing = #"\b(?:add(?:ed|ing)?|subtract(?:ed|ing)?|taken?|taking|multipl(?:y|ied|ying)|divid(?:e|ed|ing)|halv(?:e|es|ed|ing)|half(?!-)|doubl(?:e|ed|ing)(?! angle)|trebled?|tripled?|squar(?:es?|ed|ing)(?! (?:brackets?|roots?|cm|m|km|mm|met|cent|unit))|cub(?:es?|ed|ing)(?! roots?)|(?:square|cube) roots? of|(?:sum|product|difference|quotient) (?:of|between|when)|remainder|reciprocal|twice|(?:more|less|fewer|greater|bigger|larger|smaller|higher|lower) than|how many|how much(?! is)|digits?|decimal places?|whole number|mistake|wrong|correct answer|(?:does|has) the (?:answer|result)|(?<!circle )(?<!tick )(?<!write )(?<!give )(?<!check )(?<!show )(?<!state )(?<!round )(?:your|this|that|his|her) (?:answer|result)|answers? (?:to|from) part|plus|minus|times)\b"#

    // MARK: The form the answer is to have

    private static let form: String = {
        let count = #"(?:\d{1,2}|one|two|three|four|five|six)"#
        let units = #"(?:(?:square |cubic )?(?:kilo|centi|milli)?(?:grams?|met(?:re|er)s?|lit(?:re|er)s?)|pounds(?: and pence)?|pence|£|p|kg|g|mg|km|m|cm|mm|ml|l|cl|(?:km|m|cm|mm)[²³23]|hours?|minutes?|seconds?|tonnes?|km/h|m/s|mph)"#
        return #"(?:\#(count) ?(?:decimal places?|dp|significant figures?|sig\.? ?figs?|sf)\b|the nearest (?:£ ?\d+|\d+ ?p\b|whole (?:number|pound|one|unit)|[a-z]+|\d+)|(?:an? |its |their |the )?(?:(?:single|simplified|improper|mixed|top-heavy|proper|exact|ordinary|whole|terminating|recurring|full|normal|equivalent) )*(?:fractions?|decimals?|percentages?|numbers?|integers?|surds?|value)\b(?! ?(?:of|\d))|(?:an? |the |its |their )?(?:standard|index|surd|exact|decimal|fraction|fully|simplest|simplified|lowest)(?: simplified| surd| index)? (?:form|terms|notation)|terms of (?:π|pi\b)|(?:the )?form .+|(?:a )?(?:single )?power of \d+|\#(units)(?![a-z]))"#
    }()

    /// The sentence without what it says about how its answer is to be given: ", giving your answer to 2 decimal places", "and round it to the nearest 10".
    static func withoutForm(_ sentence: String) -> String {
        var rest = sentence
        let object = #"(?: (?:(?:your|the|this|each|all|these|that|both) )?(?:final |exact |full )?(?:answers?|results?|numbers?|value|amount|figures?)(?: (?:from|on) (?:your|the|his|her) (?:calculator|display)(?: display)?)?| it| this)?"#
        let how = #"(?:,? ?(?:correct|rounded|truncated|accurate|exactly|only|off))*"#
        // (Not "write 3/8 as a decimal", which has its amount between: that's an instruction of its own.)
        let patterns = [#"(?:^|,? ?\b)(?:(?:and|then|also|but) )*(?:give|giving|write|writing|express|expressing|leave|leaving|round|rounding|truncate|truncating|state|stating|show|showing)\#(object)\#(how) (?:to|as|in|with) \#(form)"#,
                        #"(?:^|,? ?\b)(?:(?:and|then) )*(?:round|rounding|simplify|simplifying)(?: (?:your|the) (?:final )?answer| it)?(?: fully| as (?:far|much) as possible)?$"#,
                        #",?\#(how) (?:to|as|in) \#(form)$"#]
        for _ in 0..<4 {
            let before = rest
            for pattern in patterns {
                guard let regex = Patterns.expression(pattern: pattern, options: .caseInsensitive), let match = regex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)), let range = Range(match.range, in: rest) else { continue }
                rest.replaceSubrange(range, with: "")
            }
            rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.?!"))
            if rest == before { break }
        }
        // (An instruction left with nothing to do: "Write" of "Write your answer…" is gone with it, and this is what's left of "You must give your answer…".)
        return says(#"^(?:you (?:must|should|need to)|please|then|and|now)?$"#, rest) ? "" : rest
    }

    // MARK: Words and maths

    private static func tokens(_ sentence: String) -> [Token]? {
        let text = Array(sentence)
        var found: [Token] = [], maths = "", at = 0
        func flush() -> Bool {
            let sum = maths.trimmingCharacters(in: .whitespaces)
            maths = ""
            guard !sum.isEmpty else { return true }
            guard sum.filter({ $0 == "(" }).count == sum.filter({ $0 == ")" }).count, sum.contains(where: { $0.isNumber || "½¼¾⅓⅔π".contains($0) }) else { return false }
            found.append(.maths(sum))
            return true
        }
        func next(_ from: Int) -> Character? { text[from...].first { $0 != " " } }
        while at < text.count {
            let character = text[at]
            if character == " " { if !maths.isEmpty { maths.append(" ") }; at += 1; continue }
            if character.isLetter, character != "π" {
                var end = at
                while end < text.count, text[end].isLetter || ("'-".contains(text[end]) && end + 1 < text.count && text[end + 1].isLetter) { end += 1 }
                let word = String(text[at..<end]), lower = word.lowercased()
                if let last = maths.last(where: { $0 != " " }) {
                    if lower == "x", let after = next(end), after.isNumber || "(√∛£$€".contains(after) { maths.append("×"); at = end; continue }
                    if lower == "p", last.isNumber { maths.append("p"); at = end; continue }
                    if last.isNumber || "½¼¾".contains(last), !["a", "in", "s"].contains(lower), let (_, stop) = Measure.read(text, at: at), stop >= end { maths.append(String(text[at..<stop])); at = stop; continue }
                }
                if ["sin", "cos", "tan", "log", "ln"].contains(lower) { maths.append(lower); at = end; continue }
                guard flush() else { return nil }
                found.append(.word(lower))
                at = end
                continue
            }
            switch character {
            case ",":
                if maths.last?.isNumber == true, at + 3 < text.count, text[(at + 1)...(at + 3)].allSatisfy(\.isNumber), at + 4 >= text.count || !text[at + 4].isNumber { maths.append(","); at += 1; continue }
                guard flush() else { return nil }
                found.append(.comma)
            case ";": guard flush() else { return nil }; found.append(.comma)
            case "=": guard flush() else { return nil }; found.append(.equals)
            case ":": guard flush(), at + 1 >= text.count || text[at + 1] == " " && !(found.last.map { if case .maths = $0 { true } else { false } } ?? false) else { return nil }
            case "." where at + 1 < text.count && text[at + 1].isNumber: maths.append(character)
            case "'", "\"", "“", "”", "‘": break
            default:
                guard character.isNumber || "+-−–×÷*/·()[]√∛∜^%£$€π½¼¾⅓⅔⅛⅜⅝⅞°⁻".contains(character) else { return nil }
                maths.append(character == "[" ? "(" : character == "]" ? ")" : character)
            }
            at += 1
        }
        guard flush() else { return nil }
        return found
    }

    private mutating func take(_ words: String...) -> Bool {
        var place = index
        for word in words {
            guard place < tokens.count, case .word(let next) = tokens[place], word.split(separator: "|").contains(Substring(next)) else { return false }
            place += 1
        }
        index = place
        return true
    }

    private mutating func takeComma() -> Bool {
        guard index < tokens.count, tokens[index] == .comma else { return false }
        index += 1
        return true
    }

    private var isAtEnd: Bool { index >= tokens.count }
    private var word: String? { if index < tokens.count, case .word(let next) = tokens[index] { next } else { nil } }
    private var isAtMaths: Bool { if index < tokens.count, case .maths = tokens[index] { true } else { false } }

    // MARK: What it comes to

    private static func size(_ amount: Amount) -> Double? {
        // (3 kg by itself is nothing to work out, and is 3 kg.)
        if amount.hold == .one, amount.text.contains(where: \.isLetter), let told = Quantities.amount(amount.text), told.measure != nil { return told.value }
        guard let problem = worked(amount.text), case .evaluate(let sum) = problem.kind, let value = sum.evaluate(), value.isFinite else { return nil }
        return value
    }

    /// A sum made ready to work out, with its unit. (Straight from its signs and its units: it's known to be a sum, and asking the whole of the parser, which asks this
    /// reader first, would go round again inside itself.)
    private static func worked(_ sum: String) -> Problem? {
        if sum.contains(where: { "%°".contains($0) }), let line = SumLines.problem(sum) { return line }
        if sum.contains(where: { $0.isLetter || "£$€".contains($0) }), !sum.contains(where: { "°π".contains($0) }), sum.range(of: #"sin|cos|tan|log|ln"#, options: .regularExpression) == nil {
            guard case .sum(let found)? = Quantities.line(sum), let expr = Parser.expression(found.text), expr.symbols.isEmpty else { return nil }
            var problem = Problem(kind: .evaluate(expr), text: sum, usesDecimals: true)
            problem.unit = found.unit
            return problem
        }
        guard let expr = Parser.expression(sum), expr.symbols.isEmpty else { return nil }
        return Problem(kind: .evaluate(expr), text: sum, usesDecimals: sum.range(of: #"\d\.\d"#, options: .regularExpression) != nil, angles: sum.contains("°") ? .degrees : nil)
    }

    /// How a stretch of typed maths holds together, going by its signs outside any brackets.
    private static func hold(of sum: String) -> Hold {
        var depth = 0, last: Character = "+", hold = Hold.one
        for character in sum where character != " " {
            if character == "(" { if depth == 0, last.isNumber || last == ")" { hold = .product }; depth += 1 }
            else if character == ")" { depth -= 1 }
            else if depth == 0 {
                if "+-−–".contains(character), !"+-−–×÷*/·^(".contains(last) { return .sum }
                if "×÷*/·".contains(character) { hold = .product }
                if "√∛".contains(character), last.isNumber { hold = .product }
            }
            last = character
        }
        // (2 1/2 is one number, but not one to put a power on or divide by without a bracket.)
        return hold
    }

    private static func typed(_ sum: String) -> Amount? {
        guard !"×÷*/·+^".contains(sum.last!), !"×÷*/·+^)".contains(sum.first!) else { return nil }
        let amount = Amount(text: sum, hold: hold(of: sum), isTyped: true)
        guard amount.isPercentage || size(amount) != nil || Quantities.amount(sum)?.measure != nil else { return nil }
        return amount
    }

    private mutating func note(_ title: String, _ why: String = "") {
        isSaid = true
        if !notes.contains(where: { $0.title == title }) { notes.append((title, why)) }
    }

    /// One number, as it's read: 12, −4, £3.50, 2/3, 15%.
    private static func isPlain(_ amount: Amount) -> Bool { amount.text.range(of: #"^[-−]?[£$€]?\d[\d.,]*(?: ?/ ?\d+)?(?: ?[a-z%°]{1,3})?$|^[½¼¾⅓⅔]$"#, options: .regularExpression) != nil }

    /// What's to be done with two amounts, by name: "Now add 12", "Work out 3 × 4, then add 5", "Work out each part, then multiply them".
    private mutating func note(_ sign: Character, _ left: Amount, _ right: Amount) {
        let isGoingOn = usedAnswer && left.text == answer?.text, first = left.text, second = right.text
        let and = switch sign {
        case "+": "add \(second)"
        case "−": "take away \(second)"
        case "×": "multiply by \(second)"
        default: "divide by \(second)"
        }
        guard Self.isPlain(right) else {
            let rest = switch sign {
            case "+": "add them"
            case "−": "take the second from the first"
            case "×": "multiply them"
            default: "divide the first by the second"
            }
            if isGoingOn || Self.isPlain(left) {
                let last = switch sign {
                case "+": "add it to \(isGoingOn ? "your answer" : first)"
                case "−": "take it away from \(isGoingOn ? "your answer" : first)"
                case "×": "multiply \(isGoingOn ? "your answer" : first) by it"
                default: "divide \(isGoingOn ? "your answer" : first) by it"
                }
                return note(second.count <= 14 ? "Work out \(second), then \(last)" : "Work out the second part, then \(last)")
            }
            return note("Work out each part, then \(rest)")
        }
        if isGoingOn { return note("Now \(and)", "Start from the answer you have so far.") }
        if Self.isPlain(left) {
            if sign == "+" || sign == "−" { return note(sign == "+" ? "Add \(second) to \(first)" : "Take \(second) away from \(first)") }
            let way = SumWords.way(isDivided: sign == "÷", first, second)
            return note(way.title, way.why)
        }
        note(first.count <= 18 ? "Work out \(first), then \(and)" : "Work out the first part, then \(and)")
    }

    /// "Subtract 3 × 4 from 50": what comes first isn't what's said first.
    private mutating func noteTaken(_ part: Amount, from whole: Amount) {
        if Self.isPlain(whole), Self.isPlain(part) { return note("Start from \(whole.text) and take \(part.text) away", "Taking away “from \(whole.text)” means \(whole.text) comes first.") }
        if Self.isPlain(whole) { return note(part.text.count <= 12 ? "Work out \(part.text), then take it from \(whole.text)" : "Work it out, then take it from \(whole.text)", "Taking away “from \(whole.text)” means \(whole.text) comes first.") }
        if Self.isPlain(part) { return note(whole.text.count <= 14 ? "Work out \(whole.text), then take away \(part.text)" : "Work out the last part, then take away \(part.text)", "What it's taken from comes first.") }
        note("Work out each part, then take away", "What it's taken from comes first, so it's the second part minus the first.")
    }

    // MARK: Putting amounts together

    private static func added(_ parts: [Amount]) -> Amount { Amount(text: parts.enumerated().map { $0.offset > 0 && $0.element.text.hasPrefix("−") || $0.element.text.hasPrefix("-") ? "(\($0.element.text))" : $0.element.text }.joined(separator: " + "), hold: .sum) }
    private static func taken(_ part: Amount, from whole: Amount) -> Amount { Amount(text: whole.text + " − " + (part.hold == .sum ? "(\(part.text))" : part.hold == .one ? part.held : part.text), hold: .sum) }
    private static func times(_ parts: [Amount]) -> Amount { Amount(text: parts.map(\.held).joined(separator: " × "), hold: .product) }
    private static func over(_ top: Amount, _ bottom: Amount) -> Amount? {
        guard let size = size(bottom), size != 0 else { return nil }
        return Amount(text: "\(top.held) ÷ \(bottom.held)", hold: .product)
    }
    private static func number(_ value: Int) -> Amount { Amount(text: "\(value)", hold: .one) }

    /// Raised or cut by a percentage of itself, a fraction of itself, or by an amount.
    private mutating func changed(_ whole: Amount, by part: Amount, isUp: Bool) -> Amount? {
        // ("By 15% × 2": of what, there's no telling.)
        guard part.isPercentage || !part.text.contains("%") else { return nil }
        if part.isPercentage {
            guard !whole.isPercentage else { return isUp ? Self.added([whole, part]) : Self.taken(part, from: whole) }
            note(isUp ? "Find the percentage and add it on" : "Find the percentage and take it off", whole.hold == .one ? "\(part.text) of \(whole.text) is \(whole.text) × \(part.text.dropLast()) ÷ 100." : "")
            if whole.hold == .one { return Amount(text: "\(whole.text) \(isUp ? "+" : "−") \(part.text)", hold: .sum) }
            return Amount(text: "\(whole.held) \(isUp ? "+" : "−") \(whole.held) × \(part.text.dropLast()) ÷ 100", hold: .sum)
        }
        if part.isFraction, !part.text.contains(".") {
            let ends = part.text.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
            guard ends.count == 2, let top = Int(ends[0]), let bottom = Int(ends[1]), top < bottom else { return nil }
            note(isUp ? "Find the fraction of it and add it on" : "Find the fraction of it and take it off", whole.hold == .one ? "\(part.text) of \(whole.text) is \(whole.text) ÷ \(bottom) × \(top)." : "")
            return Amount(text: "\(whole.held) \(isUp ? "+" : "−") \(whole.held) ÷ \(bottom)" + (top > 1 ? " × \(top)" : ""), hold: .sum)
        }
        note(isUp ? "+" : "−", whole, part)
        return isUp ? Self.added([whole, part]) : Self.taken(part, from: whole)
    }

    private mutating func raised(_ base: Amount, _ power: Int) -> Amount {
        let name = Self.isPlain(base) ? base.text : "it"
        power == 2 ? note("Multiply \(name) by itself", "That's what squaring means.") : note("Multiply three copies of \(name) together", "Cubing is multiplying a number by itself, and by itself again.")
        return Amount(text: base.based + (power == 2 ? "²" : "³"), hold: .one)
    }

    private mutating func root(_ inside: Amount, _ index: Int) -> Amount? {
        // (The root of "49 + 9" could be of the 49 alone, unless what's under it all has a root that comes out.)
        if inside.isTyped, inside.hold == .sum {
            guard let value = Self.size(inside), value >= 0 else { return nil }
            let found = pow(value, 1 / Double(index))
            guard abs((found * 1000).rounded() / 1000 - found) < 1e-9 else { return nil }
        }
        let made = Self.isPlain(inside) ? inside.text : "it"
        note(index == 2 ? "Find the number that squares to make \(made)" : index == 3 ? "Find the number that cubes to make \(made)" : "Find the number whose power \(index) is \(made)",
             index == 2 ? "Multiplied by itself, it makes \(made)." : "\(index == 3 ? "Three" : "\(index)") of it multiplied together make \(made).")
        if index > 3 { return Amount(text: "(\(inside.text))^(1/\(index))", hold: .one) }
        let isPlain = inside.text.allSatisfy { $0.isNumber || $0 == "." }
        return Amount(text: (index == 2 ? "√" : "∛") + (isPlain ? inside.text : "(\(inside.text))"), hold: .one)
    }

    private mutating func difference(_ first: Amount, _ second: Amount) -> Amount? {
        // (Taken away rather than compared, so that 3 kg and 500 g are, and 3 kg and 2 cm aren't.)
        guard let gap = Self.size(Self.taken(second, from: first)) else { return nil }
        note(Self.isPlain(first) && Self.isPlain(second) ? "Take the smaller from the larger" : "Work out both, then take the smaller away", "The difference is how far apart they are.")
        return gap < 0 ? Self.taken(first, from: second) : Self.taken(second, from: first)
    }

    // MARK: Reading an amount

    /// Words with nothing in them, before an amount.
    private mutating func skipLittleWords() {
        while true {
            if take("the|a|an") || take("value|values", "of") || take("result|answer", "of") || take("answer", "to") || take("number", "that|which", "is") || take("number", "you", "get") { continue }
            if index + 1 < tokens.count, word == "number" || word == "numbers", case .maths = tokens[index + 1] { index += 1; continue }
            if index + 1 < tokens.count, ["exact", "positive"].contains(word ?? ""), tokens[index + 1] == .word("square") { index += 1; continue }
            return
        }
    }

    /// The answer so far, by any of its names.
    private mutating func reference() -> Amount? {
        let start = index
        // ("Add it to 80", but "the answer to 3 × 4" and "the number that is 5 more".)
        if take("your|my", "answer|result|number|value|total") || take("it|this|that|answer") {} else {
            guard take("this|that|the", "answer|result|number|value|total"), !["to", "of", "that", "which"].contains(word ?? "") else { index = start; return nil }
        }
        guard let answer else { index = start; return nil }
        usedAnswer = true
        isSaid = true
        return answer
    }

    /// One amount: a stretch of maths, or words that make one of others.
    private mutating func single() -> Amount? {
        if let answer = reference() { return answer }
        skipLittleWords()
        if index < tokens.count, case .maths(let sum) = tokens[index] {
            index += 1
            // The 4th root of 16.
            if let which = Int(sum), (2...12).contains(which), take("th|rd|nd", "root", "of") { return single().flatMap { root($0, which) }.map(opened) }
            guard let found = Self.typed(sum) else { return nil }
            if take("lots", "of") {
                guard let of = operand() else { return nil }
                note("Multiply \(Self.isPlain(of) ? of.text : "it") by \(found.text)", "“Lots of” means multiplied by.")
                return opened(Self.times([found, of]))
            }
            if take("of") {
                guard found.isPercentage || found.isFraction, let of = operand() else { return nil }
                return opened(share(found, of: of))
            }
            if found.isPercentage, take("off") { return operand().flatMap { changed($0, by: found, isUp: false) }.map(opened) }
            // "3 times the sum of…"
            if take("times", "the") { index -= 1; guard let of = operand() else { return nil }; note("Work out the rest first, then times it by \(found.text)"); return opened(Self.times([found, of])) }
            return found
        }
        if take("sum|total", "of") { return list(of: "sum") }
        if take("product", "of") { return list(of: "product") }
        if take("difference", "between|of|in") {
            guard let first = item(), take("and"), let second = single() else { return nil }
            return difference(first, second).map(opened)
        }
        if take("quotient", "of") || take("quotient", "when") {
            guard let top = item(), take("and") || take("is", "divided", "by"), let bottom = single() else { return nil }
            note("Divide the first by the second", "The quotient is what dividing gives.")
            return Self.over(top, bottom).map(opened)
        }
        if take("remainder", "when|if") || take("remainder", "left", "when|if") || take("remainder", "you", "get", "when|if") {
            let isDoing = take("you", "divide") || take("dividing")
            guard let top = single(), isDoing ? take("by") : take("is", "divided", "by"), let bottom = single(), let whole = Int(top.text.filter { !",  ".contains($0) }), let by = Int(bottom.text), by > 0, whole >= 0 else { return nil }
            note("Find how many \(by)s fit into \(whole)", "\(whole / by) of them make \(whole / by * by), and one more would be too many. The remainder is what's left over.")
            return opened(Amount(text: "\(whole) − \(by) × \(whole / by)", hold: .sum))
        }
        if take("square", "root", "of") || take("square", "root") { return single().flatMap { root($0, 2) }.map(opened) }
        if take("cube", "root", "of") || take("cube", "root") { return single().flatMap { root($0, 3) }.map(opened) }
        if take("fourth", "root", "of") { return single().flatMap { root($0, 4) }.map(opened) }
        if take("square", "of") || take("cube", "of") {
            let isSquare = tokens[index - 2] == .word("square")
            guard let base = single(), !base.isTyped || base.hold == .one else { return nil }
            return opened(raised(base, isSquare ? 2 : 3))
        }
        if take("half", "of") || take("half") { return operand().map { note("Divide \(Self.isPlain($0) ? $0.text : "it") by 2", "That's what half of something is."); return opened(Amount(text: "\($0.held) ÷ 2", hold: .product)) } }
        if take("double|twice") { return operand().map { note("Multiply \(Self.isPlain($0) ? $0.text : "it") by 2", "That's what doubling means."); return opened(Self.times([$0, Self.number(2)])) } }
        if take("treble|triple") { return operand().map { note("Multiply \(Self.isPlain($0) ? $0.text : "it") by 3", "That's what trebling means."); return opened(Self.times([$0, Self.number(3)])) } }
        if take("reciprocal", "of") {
            guard let of = single(), !of.isTyped || (of.hold == .one || of.isFraction) && !of.text.contains(".") else { return nil }
            note(of.isFraction && of.text.contains("/") ? "Turn \(of.text) upside down" : "Divide 1 by \(Self.isPlain(of) ? of.text : "it")", of.isFraction && of.text.contains("/") ? "The reciprocal is 1 divided by the number: the top and bottom of a fraction swap places." : "That's what the reciprocal of a number is.")
            return Self.over(Self.number(1), of).map(opened)
        }
        if let word, let plain = Self.gerunds[word] {
            tokens[index] = .word(plain)
            return command()
        }
        return nil
    }

    private static let gerunds = ["adding": "add", "subtracting": "subtract", "taking": "take", "multiplying": "multiply", "dividing": "divide", "squaring": "square", "cubing": "cube", "doubling": "double", "halving": "halve", "trebling": "treble", "tripling": "triple",
                                "increasing": "increase", "decreasing": "decrease", "reducing": "reduce"]

    private func opened(_ amount: Amount) -> Amount {
        var amount = amount
        amount.isOpen = true
        amount.isTyped = false
        return amount
    }

    /// What "half of", "20% of" and "twice" are of. (Of a typed sum with a + in it, there's no telling how much of it is meant.)
    private mutating func operand() -> Amount? {
        guard let found = single(), !found.isTyped || found.hold != .sum else { return nil }
        return found
    }

    private mutating func share(_ part: Amount, of whole: Amount) -> Amount {
        if part.isPercentage {
            let size = part.text.dropLast().trimmingCharacters(in: .whitespaces)
            note("Find 1%, then \(size)%", "Divide by 100 for 1%, then multiply by \(size).")
            return Amount(text: "\(whole.held) × \(size) ÷ 100", hold: .product)
        }
        let ends = part.text.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
        guard ends.count == 2 else { note("Multiply them", "“Of” means multiply."); return Self.times([part, whole]) }
        ends[0] == "1" ? note("Divide \(Self.isPlain(whole) ? whole.text : "it") by \(ends[1])", "1/\(ends[1]) of something is one of \(ends[1]) equal parts.")
            : note("Divide by \(ends[1]), then multiply by \(ends[0])", "The bottom of the fraction says how many equal parts to make, and the top says how many of them you want.")
        return Amount(text: "\(whole.held) ÷ \(ends[1])" + (ends[0] == "1" ? "" : " × \(ends[0])"), hold: .product)
    }

    /// One of several amounts in a row, with what's done to it by itself: "3 squared", "4 times 5".
    private mutating func item() -> Amount? {
        guard var found = single() else { return nil }
        if take("squared") { found = raised(found, 2) } else if take("cubed") { found = raised(found, 3) }
        else if !found.isOpen, take("times") || take("multiplied", "by") { guard let by = single() else { return nil }; found = Self.times([found, by]) }
        else if !found.isOpen, take("divided", "by") { guard let by = single(), let share = Self.over(found, by) else { return nil }; found = share }
        return found
    }

    /// "3, 4 and 5", "the squares of 3 and 7".
    private mutating func list(of kind: String) -> Amount? {
        _ = take("the")
        var each: ((inout SumAsks, Amount) -> Amount?)?
        if take("squares", "of") { each = { $0.raised($1, 2) } } else if take("cubes", "of") { each = { $0.raised($1, 3) } } else if take("square", "roots", "of") { each = { $0.root($1, 2) } } else if take("cube", "roots", "of") { each = { $0.root($1, 3) } }
        var parts: [Amount] = [], isPowered = false
        while true {
            let isLast = !parts.isEmpty && take("and")
            if !isLast, !parts.isEmpty { guard takeComma() else { return nil }; if take("and") { index -= 1; continue } }
            guard var found = isLast && !isPowered ? single() : item() else { return nil }
            if case .word(let before) = tokens[index - 1], ["squared", "cubed"].contains(before) { isPowered = true }
            if let each { guard !found.isOpen, !found.isTyped || found.hold == .one, let done = each(&self, found) else { return nil }; found = done }
            parts.append(found)
            if isLast { break }
        }
        kind == "sum" ? note(parts.allSatisfy(Self.isPlain) ? "Add them up" : "Work out each part, then add them", "The sum is what they add up to.") : note(parts.allSatisfy(Self.isPlain) ? "Multiply them" : "Work out each part, then multiply them", "The product is what they multiply to.")
        return opened(kind == "sum" ? Self.added(parts) : Self.times(parts))
    }

    /// An amount with whatever is said to be done to it: "15 more than the product of 6 and 7", "20 minus your answer", "5 subtracted from 3 × 4".
    private mutating func amount() -> Amount? {
        guard var left = single() else { return nil }
        while !isAtEnd {
            let start = index, hasComma = takeComma()
            _ = hasComma && take("and|then")
            // (With "is", or after a comma, it's all of what came before: "the sum of 3 and 4 is multiplied by 5".)
            let isClear = (take("is|are") || hasComma)
            func isWhole(_ amount: Amount, _ loosest: Hold) -> Bool { isClear || !amount.isOpen && !(amount.hold == .sum && loosest != .sum) }
            // (So with two of a kind: "the square of 12 minus the square of 5".)
            func isPaired(_ right: Amount) -> Bool { left.isOpen && right.isOpen }
            if take("plus") || take("add") {
                guard let right = single(), isWhole(left, .sum) || isPaired(right) else { return nil }
                note("+", left, right); left = Self.added([left, right])
            } else if take("minus") || take("take", "away") || take("subtract") {
                guard let right = single(), isWhole(left, .sum) || isPaired(right) else { return nil }
                note("−", left, right); left = Self.taken(right, from: left)
            } else if take("times") || take("multiplied", "by") {
                guard isWhole(left, .product), let right = single(), !right.isTyped || right.hold != .sum else { return nil }
                note("×", left, right); left = Self.times([left, right])
            } else if take("divided", "by") {
                guard isWhole(left, .product), let right = single(), !right.isTyped || right.hold != .sum, let share = Self.over(left, right) else { return nil }
                note("÷", left, right); left = share
            } else if take("squared") || take("cubed") {
                let power = tokens[index - 1] == .word("squared") ? 2 : 3
                guard isClear || left.hold == .one && !left.isOpen else { return nil }
                left = raised(left, power)
            } else if take("doubled") || take("halved") || take("trebled") || take("tripled") {
                guard isWhole(left, .product), case .word(let how) = tokens[index - 1] else { return nil }
                note(how == "halved" ? "÷" : "×", left, Self.number(how == "halved" || how == "doubled" ? 2 : 3))
                left = how == "halved" ? Amount(text: "\(left.held) ÷ 2", hold: .product) : Self.times([left, Self.number(how == "doubled" ? 2 : 3)])
            } else if take("to", "the", "power", "of") || take("to", "the", "power") || take("raised", "to", "the", "power", "of") || take("raised", "to", "the", "power") {
                guard isClear || left.hold == .one && !left.isOpen, let power = single(), power.isTyped, power.hold == .one else { return nil }
                (Int(power.text) ?? 0) > 1 ? note("Multiply \(power.text) copies of \(Self.isPlain(left) ? left.text : "it") together", "That's what the power says to do.") : note("Think what the power means", "A minus in a power turns the number upside down, and the bottom of a fraction in a power is a root.")
                left = Amount(text: "\(left.based)^(\(power.text))", hold: .one)
            } else if take("added", "to") {
                guard let right = amount() else { return nil }
                if left.isPercentage { guard let done = changed(right, by: left, isUp: true) else { return nil }; left = done } else { note("+", right, left); left = Self.added([right, left]) }
            } else if take("subtracted|taken|deducted", "from") || take("taken", "away", "from") {
                guard let right = amount() else { return nil }
                if left.isPercentage { guard let done = changed(right, by: left, isUp: false) else { return nil }; left = done }
                else { noteTaken(left, from: right); left = Self.taken(left, from: right) }
            } else if take("increased", "by") || take("decreased|reduced", "by") {
                let isUp = tokens[index - 2] == .word("increased")
                guard isWhole(left, .product), let part = single(), let done = changed(left, by: part, isUp: isUp) else { return nil }
                left = done
            } else if !left.isOpen, take("more|greater|bigger|larger|higher", "than") || take("less|fewer|smaller|lower", "than") {
                guard case .word(let how) = tokens[index - 2] else { return nil }
                let isMore = ["more", "greater", "bigger", "larger", "higher"].contains(how)
                // ("9 greater than 4" by itself only says which is larger.)
                guard start > 1 || ["more", "less"].contains(how), let right = amount() else { return nil }
                if left.isPercentage { guard let done = changed(right, by: left, isUp: isMore) else { return nil }; left = done; continue }
                guard !left.isFraction || left.text.contains(".") || right.hold == .one || right.isOpen else { return nil }
                note(Self.isPlain(right) ? "Start from \(right.text) and \(isMore ? "add" : "take away") \(left.text)" : "Work out \(right.text.count <= 14 ? right.text : "the other part"), then \(isMore ? "add" : "take away") \(left.text)",
                     isMore ? "“More than” means add it on." : "“Less than” means take it away.")
                left = isMore ? Self.added([right, left]) : Self.taken(left, from: right)
            } else {
                index = start
                break
            }
            left.isTyped = false
        }
        return left
    }

    // MARK: Reading an instruction

    private static let asking = [["work", "out"], ["write", "down"], ["what", "is"], ["what's"], ["what", "are"], ["how", "much", "is"], ["calculate"], ["find"], ["evaluate"], ["compute"], ["determine"], ["give"], ["state"], ["write"]]

    private mutating func takeAsking() -> Bool {
        let start = index
        var isTaken = false
        while let asked = Self.asking.first(where: { words in
            index + words.count <= tokens.count && zip(words, tokens[index...]).allSatisfy { .word($0) == $1 }
        }) { index += asked.count; isTaken = true; if ["is", "are", "what's"].contains(asked.last!) { break } }
        if !isTaken { index = start }
        return isTaken
    }

    /// A whole sentence: its instructions one after another, each going on from the answer to the one before.
    private mutating func sentence(after another: Bool) -> [Amount]? {
        usedAnswer = false
        var found: [Amount]?
        while !isAtEnd {
            var isJoined = found == nil
            while takeComma() || take("and|then|next|now|finally|hence|so|also|after|please") { isJoined = true }
            guard isJoined, !isAtEnd else { return nil }
            if let last = found {
                // "Find the value of 4² and 4³": two answers.
                if tokens[index - 1] == .word("and"), !isAtCommand {
                    guard last.count < 4, let more = amount() else { return nil }
                    found = last + [more]
                    isSaid = true
                    continue
                }
                guard last.count == 1 else { return nil }
                guard carry(last[0]) else { return nil }
                let before = usedAnswer, count = notes.count
                usedAnswer = false
                guard let next = instruction() else { return nil }
                // (One that doesn't go on from the last answer, "and hence find 6³", is wanted as well as it.)
                if usedAnswer { found = next } else { guard next.count == 1, !another, !before, steps.count <= 1 else { return nil }; steps = []; notes.removeLast(notes.count - count); found = last + next; isSaid = true }
                usedAnswer = usedAnswer || before
                continue
            }
            if another, let answer { guard carry(answer) else { return nil } }
            found = instruction()
            guard found != nil else { return nil }
        }
        if let found, found.count == 1 { answer = found[0] }
        return found
    }

    private var isAtCommand: Bool {
        guard let word else { return false }
        if ["work", "write", "what", "what's", "how", "calculate", "find", "evaluate", "compute", "determine", "give", "state", "use", "round", "take", "then", "square", "cube"].contains(word) { return tokens.count > index + 1 && tokens[index + 1] != .word("root") }
        return Self.commands.contains(word)
    }

    /// The answer to one step, worked out and written down before the next goes on from it.
    private mutating func carry(_ amount: Amount) -> Bool {
        guard let problem = Self.worked(amount.text), let solution = Engine.solve(problem, angles: .degrees), solution.answers.count == 1, solution.answers[0].parts.count == 1 else { return false }
        if amount.hold == .one, !amount.text.contains(where: { "√∛^²³".contains($0) }) { answer = amount; return true }
        // (Before a sum that has both, which is done first is what there is to know.)
        let isMixed = amount.text.contains(where: { "+−-–".contains($0) }) && amount.text.contains(where: { "×÷*/".contains($0) })
        let title = notes.first?.title ?? (amount.text.count <= 24 ? "Work out \(amount.text) first" : "Work out the first part"), why = notes.first?.why ?? (isMixed && !amount.text.contains("(") ? "Multiply and divide before you add or take away." : "The next part starts from what you get.")
        var line = MathLine(parts: solution.question.parts + solution.answers[0].parts)
        line.suffix = solution.answers[0].suffix
        steps.append(Step(title, why, [line]))
        notes = []
        // (Exactly as it is where it's written out in full, and as the sum it came from where it isn't.)
        let text = solution.answerText
        if solution.approximation == nil, solution.note == nil, text.count <= 11, let short = Self.typed(text), let a = Self.size(short), let b = Self.size(amount), abs(a - b) <= 1e-12 * max(1, abs(b)) { answer = short } else { answer = amount }
        answer?.isOpen = false
        answer?.isTyped = false
        return true
    }

    private mutating func instruction() -> [Amount]? {
        // "Use your calculator to…", "Use this to work out…", "Using your answer, …"
        if take("use|using") {
            while take("your|a|the|this|these|that|fact|facts|result|results|information|calculator|answer|calculation|above|it|to|help|you") { if case .word("answer") = tokens[index - 1], answer == nil { return nil } }
            _ = takeComma()
        }
        if let found = comparison() ?? missing() { return [found] }
        if Self.commands.contains(word ?? "") {
            // ("Take the square root of 25" takes nothing away, and "Take the sum of 14 and 9 away from 50" does.)
            let before = self
            if let done = command() { return [done] }
            guard before.word == "take" else { return nil }
            self = before
        }
        // "What do you get when you multiply 7 by 8?", "the answer when 5 is taken from 12"
        if take("what", "do", "you", "get", "when|if") || take("what", "is", "the", "answer|result", "when|if") || take("find|calculate", "the", "answer|result", "when|if") || take("work", "out", "the", "answer|result", "when|if") {
            isSaid = true
            if take("you") { return command().map { [$0] } }
            return amount().map { [$0] }
        }
        if take("what|which", "number", "is") { isSaid = true; return amount().map { [$0] } }
        let isAsked = takeAsking() || take("take")
        let isBare = !isAsked && isAtMaths
        guard let first = amount() else { return nil }
        // 12 is 30% of what number?
        if take("is") {
            guard index < tokens.count, case .maths(let part) = tokens[index], let share = Self.typed(part), share.isPercentage || share.isFraction else { return nil }
            index += 1
            guard take("of", "what|which", "number|amount|value|quantity") || take("of", "what"), let whole = whole(first, share) else { return nil }
            return [whole]
        }
        // (A sum with nothing said about it, "3 × 4 plus 5", asks for itself only if it's in words.)
        return isBare && first.isTyped ? nil : [first]
    }

    /// All of something, from a part of it.
    private mutating func whole(_ part: Amount, _ share: Amount) -> Amount? {
        if share.isPercentage {
            let size = share.text.dropLast().trimmingCharacters(in: .whitespaces)
            guard size != "0" else { return nil }
            note("Find 1%, then 100%", "\(size)% is \(part.text), so divide by \(size) and multiply by 100.")
            return Amount(text: "\(part.held) ÷ \(size) × 100", hold: .product)
        }
        let ends = share.text.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
        guard ends.count == 2, ends[0] != "0" else { return nil }
        note("Find one part, then all of them", "\(ends[0]) of the \(ends[1]) equal parts make \(part.text)" + (ends[0] == "1" ? "." : ", so divide by \(ends[0]) for one of them.") + " Multiply by \(ends[1]) for all of it.")
        return Amount(text: part.held + (ends[0] == "1" ? "" : " ÷ \(ends[0])") + " × \(ends[1])", hold: .product)
    }

    /// "How much more is A than B?", "By how much is A greater than B?"
    private mutating func comparison() -> Amount? {
        let start = index
        var bigger: Amount?, smaller: Amount?, isMore = true
        let more = "more|greater|bigger|larger|higher|heavier|longer", less = "less|fewer|smaller|lower"
        if take("how", "much|many") {
            guard take(more) || take(less), case .word(let how) = tokens[index - 1] else { index = start; return nil }
            isMore = more.split(separator: "|").contains(Substring(how))
            if take("is|are") { guard let a = single(), take("than"), let b = single() else { return nil }; (bigger, smaller) = (a, b) }
            else if take("than") { guard let b = single(), take("is|are"), let a = single() else { return nil }; (bigger, smaller) = (a, b) }
            else { index = start; return nil }
        } else if take("by", "how", "much", "is|are") {
            guard let a = single(), take(more) || take(less), case .word(let how) = tokens[index - 1], take("than"), let b = single() else { return nil }
            isMore = more.split(separator: "|").contains(Substring(how))
            (bigger, smaller) = (a, b)
        } else if take("by", "how", "much", "does") {
            guard let a = single(), take("exceed"), let b = single() else { return nil }
            (bigger, smaller) = (a, b)
        }
        guard var high = bigger, var low = smaller else { index = start; return nil }
        if !isMore { (high, low) = (low, high) }
        // (Asked how much more it is, where it's less, something was misread.)
        guard let gap = Self.size(Self.taken(low, from: high)), gap >= 0 else { return nil }
        note("Work out both, then take the smaller away", "The difference is how far apart they are.")
        return Self.taken(low, from: high)
    }

    /// "What must be added to 3.76 to make 10?", "What must 7 be multiplied by to give 56?", "How many times does 6 go into 84?"
    private mutating func missing() -> Amount? {
        let start = index
        if take("how", "many", "times", "does|will|do|can") {
            guard let part = single(), take("go|goes|fit|divide", "into"), let all = single() else { return nil }
            note("Divide to find how many fit", "How many times one number goes into another is a division.")
            return Self.over(all, part)
        }
        guard take("what|which", "number|amount|value") || take("what") || take("how", "much|many") || take("find|work", "what") else { return nil }
        var isModal = false
        while take("must|should|do|does|would|needs|need|has|have|can|could|to|be|you|i|we") { isModal = true }
        guard isModal else { index = start; return nil }
        func ends() -> [String] { ["make", "give", "get", "leave", "equal", "reach", "obtain", "produce"] }
        func target(_ reader: inout SumAsks) -> Amount? {
            guard reader.take("to|and"), let word = reader.word, ends().contains(word) else { return nil }
            reader.index += 1
            _ = reader.take("an|a", "answer|total|result", "of") || reader.take("exactly")
            return reader.single()
        }
        func isVerb(_ word: String) -> String? {
            for (stem, name) in [("add", "add"), ("subtract", "take"), ("take", "take"), ("deduct", "take"), ("multipl", "times"), ("divid", "over"), ("increas", "add"), ("decreas", "take"), ("reduc", "take"), ("lower", "take")] where word.hasPrefix(stem) { return name }
            return nil
        }
        var known: Amount?, isKnownFirst = false
        if word.flatMap(isVerb) == nil { guard let first = single() else { index = start; return nil }; known = first; isKnownFirst = true; _ = take("be") }
        guard let verb = word.flatMap(isVerb) else { index = start; return nil }
        index += 1
        _ = take("away")
        if isKnownFirst { guard take("by") else { return nil } }
        else if take(verb == "add" ? "to" : verb == "take" ? "from" : "by") { guard let found = single() else { return nil }; known = found }
        else { guard let found = single(), take("by") else { return nil }; known = found; isKnownFirst = true }
        guard let known, let wanted = target(&self) else { return nil }
        switch verb {
        case "add": note("Work back from the answer", "The opposite of adding is taking away."); return Self.taken(known, from: wanted)
        case "take": note("Work back from the answer", "What's taken away is how far apart the two are."); return Self.taken(wanted, from: known)
        case "times": note("Work back from the answer", "The opposite of multiplying is dividing."); return Self.over(wanted, known)
        default:
            // (56 divided by it is 7, or it divided by 7 is 56.)
            note("Work back from the answer", isKnownFirst ? "The number that's divided, over the answer, is what it was divided by." : "The opposite of dividing is multiplying.")
            return isKnownFirst ? Self.over(known, wanted) : Self.times([wanted, known])
        }
    }

    private static let commands: Set<String> = ["add", "subtract", "take", "deduct", "from", "multiply", "divide", "increase", "raise", "decrease", "reduce", "halve", "double", "treble", "triple", "square", "cube"]

    /// "Subtract 3 × 4 from 50", "Halve 3/5 of 70", "multiply by 6", "square your answer".
    private mutating func command() -> Amount? {
        guard let verb = word, Self.commands.contains(verb) else { return nil }
        index += 1
        /// What an instruction with nothing after it is done to: the answer so far.
        func soFar(_ reader: inout SumAsks) -> Amount? {
            guard let answer = reader.answer else { return nil }
            reader.usedAnswer = true
            reader.isSaid = true
            return answer
        }
        func isOver(_ reader: SumAsks) -> Bool { reader.isAtEnd || reader.tokens[reader.index] == .comma || ["and", "then"].contains(reader.word ?? "") }
        switch verb {
        case "from":
            guard let whole = single() else { return nil }
            _ = takeComma()
            guard take("subtract|deduct") || take("take", "away") || take("take"), let part = amount() else { return nil }
            if part.isPercentage { return changed(whole, by: part, isUp: false) }
            noteTaken(part, from: whole)
            return Self.taken(part, from: whole)
        case "add":
            _ = take("together") || take("up")
            guard let first = amount() else { return nil }
            var parts = [first]
            while index + 1 < tokens.count, tokens[index] == .comma || tokens[index] == .word("and"), index + 1 < tokens.count {
                let start = index
                _ = takeComma()
                _ = take("and")
                if isAtCommand || word == "then" { index = start; break }
                guard let more = amount() else { return nil }
                parts.append(more)
            }
            _ = take("together")
            if take("to|onto") || take("on", "to") {
                guard let whole = amount() else { return nil }
                if parts.count == 1, first.isPercentage { return changed(whole, by: first, isUp: true) }
                parts.count == 1 ? note("+", whole, first) : note("Add them all together")
                return Self.added([whole] + parts)
            }
            if parts.count > 1 { parts.count == 2 ? note("+", parts[0], parts[1]) : note("Add them all together"); return Self.added(parts) }
            guard let whole = soFar(&self) else { return nil }
            if first.isPercentage { return changed(whole, by: first, isUp: true) }
            note("+", whole, first)
            return Self.added([whole, first])
        case "subtract", "take", "deduct":
            if verb == "take" { _ = take("away") }
            guard let part = amount() else { return nil }
            _ = take("away")
            guard take("from") || part.isPercentage && take("off") else {
                guard isOver(self), let whole = soFar(&self) else { return nil }
                if part.isPercentage { return changed(whole, by: part, isUp: false) }
                note("−", whole, part)
                return Self.taken(part, from: whole)
            }
            guard let whole = amount() else { return nil }
            if part.isPercentage { return changed(whole, by: part, isUp: false) }
            noteTaken(part, from: whole)
            return Self.taken(part, from: whole)
        case "multiply", "divide":
            _ = take("together")
            var first: Amount?
            if !take("by") {
                first = amount()
                guard first != nil else { return nil }
                if verb == "multiply", take("and") { guard let other = amount() else { return nil }; _ = take("together"); note("×", first!, other); return Self.times([first!, other]) }
                if verb == "divide", take("into") {
                    guard let other = amount(), !["equal", "parts", "groups", "shares", "pieces"].contains(word ?? "") else { return nil }
                    note("See how many times \(Self.isPlain(first!) ? first!.text : "it") fits into \(Self.isPlain(other) ? other.text : "the other")", "So the number it goes into is the one to divide.")
                    return Self.over(other, first!)
                }
                guard take("by") else { return nil }
            } else { first = soFar(&self) }
            guard let first else { return nil }
            if take("itself") { note("Multiply \(Self.isPlain(first) ? first.text : "it") by itself", "That's squaring it."); return verb == "multiply" ? Self.times([first, first]) : nil }
            guard let second = amount() else { return nil }
            note(verb == "multiply" ? "×" : "÷", first, second)
            return verb == "multiply" ? Self.times([first, second]) : Self.over(first, second)
        case "increase", "raise", "decrease", "reduce":
            guard let whole = take("by") ? soFar(&self) : amount(), tokens[index - 1] == .word("by") || take("by"), let part = amount() else { return nil }
            return changed(whole, by: part, isUp: ["increase", "raise"].contains(verb))
        case "square", "cube":
            if take("root") { _ = take("of"); return (isOver(self) ? soFar(&self) : single()).flatMap { root($0, verb == "square" ? 2 : 3) } }
            guard let base = isOver(self) ? soFar(&self) : single() else { return nil }
            return raised(base, verb == "square" ? 2 : 3)
        default:
            guard let of = isOver(self) ? soFar(&self) : single() else { return nil }
            switch verb {
            case "halve": note("Divide \(Self.isPlain(of) ? of.text : "it") by 2", "That's what halving means."); return Amount(text: "\(of.held) ÷ 2", hold: .product)
            case "double": note("Multiply \(Self.isPlain(of) ? of.text : "it") by 2", "That's what doubling means."); return Self.times([of, Self.number(2)])
            default: note("Multiply \(Self.isPlain(of) ? of.text : "it") by 3", "That's what trebling means."); return Self.times([of, Self.number(3)])
            }
        }
    }

    // MARK: What a question tells

    /// "14 × 25 = 350", "Given that 14 × 25 = 350", "The answer to 14.3 × 5 is 71.5", "Tom's calculator display shows 23.4571". Whether that's the whole
    /// sentence; where an instruction comes after it, the reader is left at the instruction.
    private mutating func isFact() -> Bool {
        let start = index
        while take("given|use|using|if|that|the|fact|you|are|told|it|is|know|we|also") {}
        if index < tokens.count, case .maths(let left) = tokens[index], index + 2 < tokens.count, tokens[index + 1] == .equals, case .maths(let right) = tokens[index + 2],
           let a = Self.typed(left), let b = Self.typed(right), a.hold != .one || left.contains(where: { "√∛^²³".contains($0) }) {
            index += 3
            claims.append((a, b))
            if isAtEnd { return true }
            guard takeComma() || take("to") || take("and") else { index = start; claims.removeLast(); return false }
            return false
        }
        index = start
        // "Sam says that 3 + 4 × 5 = 35", "Sam works out 3 + 4 × 5." "He gets 35."
        if let first = tokens.firstIndex(where: { if case .maths = $0 { true } else { false } }), (1...6).contains(first), case .word(let verb) = tokens[first - 1], case .maths(let left) = tokens[first], let a = Self.typed(left) {
            if ["says", "writes", "wrote", "that", "working", "thinks", "said"].contains(verb), first + 3 == tokens.count, tokens[first + 1] == .equals, case .maths(let right) = tokens[first + 2], let b = Self.typed(right) {
                claims.append((a, b))
                return true
            }
            if first + 1 == tokens.count, first <= 5 {
                let words = tokens[..<first].map { if case .word(let word) = $0 { word } else { "" } }.joined(separator: " ")
                if tried == nil, a.hold != .one, Self.says(#"^[a-z]+ (?:is |was )?(?:works?|worked|working|trying to work|tries to work|asked to work|calculates|calculated|does|did)(?: out)?$"#, words) { tried = a; return true }
                if let left = tried, Self.says(#"^(?:[a-z]+ )?(?:gets|got|says|said|writes|wrote|finds)(?: an| the)?(?: answer)?(?: of| is)?$|^(?:his|her|their|the|[a-z]+'s) answer (?:is|was)$"#, words) { claims.append((left, a)); tried = nil; return true }
            }
        }
        if take("the", "answer|value|result", "to|of") || take("answer", "to"), index < tokens.count, case .maths(let left) = tokens[index] {
            index += 1
            if take("is"), index < tokens.count, case .maths(let right) = tokens[index], index + 1 == tokens.count, let a = Self.typed(left), let b = Self.typed(right) { claims.append((a, b)); return true }
        }
        index = start
        // (Whose calculator it is doesn't matter: "Tom's calculator display shows 23.4571".)
        if tokens.contains(.word("calculator")) || tokens.contains(.word("display")), tokens.count <= 12, case .maths(let shown)? = tokens.last, tokens.filter({ if case .maths = $0 { true } else { false } }).count == 1,
           tokens.contains(where: { [.word("shows"), .word("reads"), .word("says"), .word("displays"), .word("is")].contains($0) }), let amount = Self.typed(shown), amount.hold == .one, displayed == nil {
            displayed = amount
            return true
        }
        return false
    }

    // MARK: The answer

    private func finished(_ wanted: [Amount], of input: String) -> Problem? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var lead = steps
        if let note = notes.first {
            lead.append(notes.count == 1 ? Step(note.title, note.why) : Step("Take it one part at a time", notes.map(\.title).map { $0 + "." }.joined(separator: " ")))
        }
        if wanted.count == 1 {
            guard var problem = Self.worked(wanted[0].text), case .evaluate(let sum) = problem.kind, let value = sum.evaluate(), value.isFinite else { return nil }
            problem.text = text
            problem.lead = lead + problem.lead
            problem.isWholeQuestion = true
            return problem
        }
        // Several asked for at once: each with its value.
        var lines: [MathLine] = [], working: [Step] = []
        for amount in wanted {
            guard let problem = Self.worked(amount.text), let solution = Engine.solve(problem, angles: .degrees), solution.answers.count == 1, solution.answers[0].parts.count == 1, solution.answerText != solution.question.text else { return nil }
            var line = MathLine(parts: solution.question.parts + solution.answers[0].parts)
            line.suffix = solution.answers[0].suffix
            lines.append(line)
            working += solution.steps
        }
        var problem = Problem(kind: .worded(question: wanted.map(\.text).joined(separator: " and "), answers: lines), text: text, usesDecimals: false)
        problem.lead = lead + working
        problem.isTogether = true
        problem.isWholeQuestion = true
        return problem
    }
}
