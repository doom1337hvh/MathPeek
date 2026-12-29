import Foundation

/// Means with no list: a total from a mean, a number that's added or taken away, two groups put together, one group left over, the mark needed
/// to bring a mean up. Every one is the same idea, total = mean × how many, and the totals of the parts make the total of the whole.
enum MeanGroups {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bmean\b|\baverage\b"#, input), input.contains(where: \.isNumber),
              !Words.has(#"\btable\b|\bfrequency\b|\bspeed\b|\bmph\b|\bkm/h\b|\bmedian\b|\bprobability\b|\bgraph\b|\bchart\b|\bdeviations?\b|\bvariances?\b|\bweighted\b|\bgeometric\b|\bharmonic\b|\bsquares?\b|\bsample mean\b|\bdistribut|\bper cent\b|%|\bratio\b|\bfraction\b"#, input),
              let question = PlainQuestion.read(input) else { return nil }
        var reader = Reader(question)
        var found = reader.answer()
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    /// Some of the things there are: how many, and what they come to in all.
    private struct Group {
        var n: Int?
        var mean: Rational?
        var total: Rational?
        /// The numbers themselves, where they're said.
        var values: [Rational] = []
        /// What it's called: "boys", "numbers".
        var name: Set<String> = []
        var said = ""

        var known: Rational? {
            if let total { return total }
            if let mean, let n { return mean * Rational(n) }
            return nil
        }
    }

    private struct Reader {
        let form: AnswerForm, text: String
        var sentences: [String]
        var base = Group(), hasBase = false
        var added: Group?, removed: Group?, after: Group?
        var parts: [Group] = [], rest: Group?, whole: Group?
        /// How many there are of each kind, before anything's said of their mean.
        var counted: [(n: Int, name: String)] = []
        var unit: String?, money: String?
        var change: (words: String, by: Rational, isTimes: Bool)?

        private static let amount = #"([£$€]?-?\d+(?:\.\d+)?)(?: ?(cm|mm|km|kg|mg|ml|g|m|l|litres?|years?(?: old)?|points?|marks?|goals?|runs?|minutes?|mins?|seconds?|secs?|hours?|hrs?|days?|°C|p|pence|grams?|metres?|miles?|wickets?|letters?|people|pages|books|°)(?![\w/]))?"#
        private static let mean = #"(?:mean|average)"#
        private static let order = #"(?:\d+(?:st|nd|rd|th)|first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|eleventh|twelfth|thirteenth|sixteenth|twentieth|twenty-first)"#

        init(_ question: PlainQuestion) {
            form = question.form
            text = question.text
            sentences = DataLists.sentences(Self.lettered(Words.numbered(Words.grouped(question.text))))
            // "After the sixth game the mean was 3.5": after 6 games.
            for at in sentences.indices {
                if let m = Words.groups("^after (?:the|his|her|their) (\(Self.order)) ([a-z]+),? (?=.*\\b\(Self.mean)\\b)", in: sentences[at]), let n = Words.count(m[1]), !m[2].hasSuffix("s") { sentences[at] = "After \(n) \(m[2])s " + sentences[at].dropFirst(m[0].count) }
            }
        }

        /// "The mean of a, b and c is 8. The mean of a, b, c and d is 9. Find d": three numbers, then all four, and the fourth.
        private static func lettered(_ text: String) -> String {
            let lists = Words.every(#"\b(?:mean|average) of ((?:[a-z], )+[a-z],? and [a-z]|[a-z] and [a-z])\b"#, in: text, exact: true)
            guard lists.count == 2 else { return text }
            func letters(_ list: String) -> [String] { list.replacingOccurrences(of: "and", with: ",").split(whereSeparator: { " ,".contains($0) }).map(String.init) }
            let (few, all) = (letters(lists[0][1]), letters(lists[1][1]))
            guard Set(all).count == all.count, all.count == few.count + 1, Set(few).isSubset(of: all), let new = Set(all).subtracting(few).first, text.range(of: "\\b(?i:work out|find|calculate) (?:the value of )?\(new)\\.?$", options: .regularExpression) != nil else { return text }
            return "The mean of \(few.count) numbers" + text.replacingOccurrences(of: #"^.*?\b(?:mean|average) of (?:(?:[a-z], )+[a-z],? and [a-z]|[a-z] and [a-z])\b"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: "of " + lists[1][1], with: "of all \(all.count) numbers").replacingOccurrences(of: "\\b(?i:work out|find|calculate) (?:the value of )?\(new)\\.?$", with: "Work out the other number.", options: .regularExpression)
        }

        mutating func value(_ groups: [String], _ at: Int) -> Rational? {
            if groups[at].hasPrefix("£") || groups[at].hasPrefix("$") || groups[at].hasPrefix("€") { money = String(groups[at].prefix(1)) }
            let named = groups.count > at + 1 ? groups[at + 1].lowercased() : ""
            if ["cm", "mm", "km", "kg", "mg", "ml", "g", "m", "l"].contains(named) {
                guard unit == nil || unit == named else { return nil }
                unit = named
            }
            return Words.value(groups[at])
        }

        /// The sentence that asks, and whether everything told was understood.
        mutating func answer() -> Problem? {
            guard sentences.count >= 1, sentences.count <= 8 else { return nil }
            let asks = sentences.indices.filter { Words.has(DataLists.asking, sentences[$0]) }
            guard asks.count == 1, let askAt = asks.first, askAt == sentences.count - 1 else { return nil }
            var ask = sentences[askAt]
            for sentence in sentences[..<askAt] { guard tell(sentence) else { return nil } }
            // What's told in the sentence that asks: "If a sixth number is added, …", "… so that her mean mark is 65".
            if let split = Words.groups(#"^(.*?),? (?:so that|if|for|in order for) ((?:her|his|their|the|its) (?:new )?(?:overall )?(?:mean|average)\b.*)$"#, in: ask), Words.has(#"\b(?:is|to be|becomes|goes)\b"#, split[2]) {
                ask = split[1]
                guard tellAfter(split[2]) else { return nil }
            } else if let split = Words.groups("^(.*?),? (?:(?:in order )?to (?:raise|increase|bring|improve|get|have|make|reach|achieve|lower|reduce|keep) (?:up )?(?:(?:her|his|their|the|its|an?) )?(?:overall )?(?:\(Self.mean))(?: (?:score|mark|time|[a-z]+))?(?: up| down)? (?:to|of|at) \(Self.amount))$", in: ask) {
                ask = split[1]
                guard after == nil, let mean = value(split, 2) else { return nil }
                after = Group(mean: mean)
            }
            return asked(ask)
        }

        private mutating func tellAfter(_ words: String) -> Bool {
            guard after == nil, let m = Words.groups("^(?:her|his|their|the|its) (?:new )?(?:overall )?(?:\(Self.mean))( [^.]*?)? (?:is|to be|becomes|goes up to|goes down to|goes to) (?:now |then |exactly )?\(Self.amount)$", in: words), let mean = value(m, 2) else { return false }
            let digits = Words.every(#"\d+"#, in: m[1]).compactMap { Int($0[0]) }
            guard digits.count <= 1 else { return false }
            after = Group(n: digits.first, mean: mean)
            return true
        }

        // MARK: What's told

        private static let joining = #"(?:is|are|was|were)? ?(?:then |now |also )?(?:added(?: (?:to|in|into|on to)(?: the| this)? [a-z]+(?: of [a-z]+)?)?|included(?: in the [a-z]+)?|joins?(?: (?:them|in|(?:the|this|their) [a-z]+))?|joined(?: (?:them|in|(?:the|this|their) [a-z]+))?|gets? on|gets? in(?: the [a-z]+)?|gets? on(?: the [a-z]+)?|arrives?|comes? in|put in(?:to the [a-z]+)?|enters?(?: the [a-z]+)?)"#
        private static let leaving = #"(?:is|are|was|were)? ?(?:then |now )?(?:removed(?: from the [a-z]+(?: of [a-z]+)?)?|taken (?:out|away)(?: (?:of|from) the [a-z]+)?|taken from the [a-z]+|crossed out|deleted|leaves?(?: (?:them|(?:the|this|their) [a-z]+))?|gets? out(?: of the [a-z]+)?|gets? off(?: the [a-z]+)?|drops? out|left the [a-z]+|goes? home)"#
        private static let thing = #"(?:new |extra |more |other )?(?!of\b|is\b|are\b|was\b|were\b|and\b|the\b|mean\b|average\b|aged\b|who\b|whose\b|with\b)[a-z]+"#

        mutating func tell(_ sentence: String) -> Bool {
            var s = sentence.replacingOccurrences(of: #"^(?:then|and|also|when|next|later|if|after this|afterwards|suppose|he says that|now|altogether),? "#, with: "", options: [.regularExpression, .caseInsensitive])
            // "Tom's mean score …" is the mean score.
            s = s.replacingOccurrences(of: #"^[A-Z][a-z]+'s (?=(?:new |overall )?(?:mean|average)\b)"#, with: "The ", options: .regularExpression)
            // Two things told in one: ", and", ". When a sixth number is included the mean is 15".
            if let cut = Words.groups(#"^(.+?(?:added|included|removed|joins(?: the [a-z]+)?|leaves(?: the [a-z]+)?|out|away|off(?: the [a-z]+)?|on(?: the [a-z]+)?))(?:,? and|,)? ((?:the|their|its|her|his) (?:new |overall )?(?:mean|average)\b.*)$"#, in: s) {
                return tell(cut[1]) && tell(cut[2])
            }
            if let cut = Words.groups(#"^(.+\b(?:mean|average)\b[^,]*? (?:is|was|of) [£$€]?-?\d[\d.]*(?: ?[a-z]+)?),? (?:and|but|while) ((?:the|their|another|\d).*)$"#, in: s) {
                return tell(cut[1]) && tell(cut[2])
            }
            if let cut = Words.groups("^(.+\(Self.leaving)),? and (.+\(Self.joining))$", in: s) ?? Words.groups("^(.+\(Self.joining)),? and (.+\(Self.leaving))$", in: s) {
                return tell(cut[1]) && tell(cut[2])
            }
            // "The number 3 is replaced by 10": one goes and another comes.
            if let m = Words.groups("^(?:one of the [a-z]+,? |the (?:number|value|score) |a )?\\(?(\(Self.amount)),? (?:is|was) (?:then )?(?:replaced (?:by|with)|changed (?:to|into)) (?:the number |a |another )?(\(Self.amount))$", in: s) {
                guard hasBase, added == nil, removed == nil, let from = value(m, 2), let to = value(m, 5) else { return false }
                removed = Group(n: 1, values: [from], said: m[2]); added = Group(n: 1, values: [to], said: m[5])
                return true
            }
            // "A rower who weighs 73 kg is replaced by one who weighs 89 kg."
            let measured = "(?:who (?:weighs|is aged|is|scored|scores)|aged|weighing|of (?:mass|weight|height|age)|with (?:a|an) (?:mass|weight|height|age|score) of|whose (?:mass|weight|height|age) is)"
            if let m = Words.groups("^(?:one of the [a-z]+|an? [a-z]+(?: [a-z]+)?|the [a-z]+),? \(measured) \(Self.amount),? (?:is|was) (?:then )?replaced (?:by|with) (?:one|another|someone|another [a-z]+|an? (?:new )?[a-z]+),? \(measured) \(Self.amount)$", in: s) {
                guard hasBase, added == nil, removed == nil, let from = value(m, 1), let to = value(m, 3) else { return false }
                removed = Group(n: 1, values: [from], said: m[1]); added = Group(n: 1, values: [to], said: m[3])
                return true
            }
            // "She wants to raise her mean to 75 after the fifth test."
            if let m = Words.groups("^(?:[A-Z][a-z]+|he|she|they) (?:wants?|needs?|would like|hopes?|aims?) (?:to )?(?:raise|increase|bring|improve|get|have|make|reach|achieve|keep|her|his|their)(?: up)?(?: (?:her|his|their|the|an?))?(?: overall)? ?(?:\(Self.mean))(?: [a-z]+)?(?: up)? (?:to|of|at|to be) \(Self.amount)(?: (?:after|for|over) (?:the |her |his |all )?(\\d+|\(Self.order)) [a-z]+)?$", in: s) {
                guard hasBase, let n = base.n, after == nil, let mean = value(m, 1) else { return false }
                if !m[3].isEmpty { guard Words.count(m[3]) == n + 1 else { return false } }
                after = Group(n: n + 1, mean: mean); return true
            }
            // "In the next match he scored 10 goals."
            if let m = Words.groups("^(?:in|on) (?:the|his|her|their) (?:next|\(Self.order)) [a-z]+,? (?:[A-Z][a-z]+|he|she|they|the [a-z]+) (?:scored|scores|got|gets|had|made|took|ran|run) \(Self.amount)$", in: s) ?? Words.groups("^(?:[A-Z][a-z]+|he|she|they|the [a-z]+) (?:scored|scores|got|gets|had|made|took|ran) \(Self.amount) (?:in|on) (?:the|his|her|their) (?:next|\(Self.order)) [a-z]+$", in: s) {
                guard hasBase, added == nil, let one = value(m, 1) else { return false }
                if let place = Words.groups("\\b(\(Self.order))\\b", in: s).flatMap({ Words.count($0[1]) }) { guard place == (base.n ?? 0) + 1 else { return false } }
                added = Group(n: 1, values: [one], said: m[1]); return true
            }
            // "A cyclist rides a total of 252 km in 6 days."
            if let m = Words.groups("^(?:[A-Z][a-z]+|he|she|they|(?:a|the) [a-z]+(?: [a-z]+)?) [a-z]+ a total of \(Self.amount)(?: [a-z]+)? (?:in|over|for|on) (\\d+) ([a-z]+)$", in: s), !hasBase, base.n == nil {
                guard let total = value(m, 1), m[4].hasSuffix("s") else { return false }
                base = Group(n: Int(m[3]), total: total, name: Set(Words.stems(m[4])), said: "\(m[3]) \(m[4])"); hasBase = true
                return true
            }
            // Every number changed the same way.
            if let m = Words.groups(#"^(?:(?:the number )?(\d+(?:\.\d+)?) (?:marks? |points? |years? )?(?:is|are) (?:added to|taken (?:away )?from|subtracted from) (?:each|every|all)\b[a-z ]*|(?:each|every|all)(?: one)?(?: of)?(?: the| these)? [a-z]+(?: [a-z]+)? (?:is|are|has been) (?:then |now )?(increased by|decreased by|reduced by|multiplied by|divided by|doubled|trebled|tripled|halved)(?: (\d+(?:\.\d+)?))?(?: marks?| points?)?)$"#, in: s) {
                guard change == nil, hasBase else { return false }
                if !m[1].isEmpty { change = Words.has("added to", s) ? ("add \(m[1])", Words.value(m[1])!, false) : ("take away \(m[1])", Words.value(m[1])!.negated, false); return true }
                let by = Words.value(m[3])
                switch m[2].lowercased() {
                case "increased by": guard let by else { return false }; change = ("add \(m[3])", by, false)
                case "decreased by", "reduced by": guard let by else { return false }; change = ("take away \(m[3])", by.negated, false)
                case "multiplied by": guard let by else { return false }; change = ("multiply by \(m[3])", by, true)
                case "divided by": guard let by, let over = Rational(1) / by else { return false }; change = ("divide by \(m[3])", over, true)
                case "doubled": change = ("double", Rational(2), true)
                case "halved": change = ("halve", Rational.make(1, 2)!, true)
                default: change = ("multiply by 3", Rational(3), true)
                }
                return m[2].lowercased().hasSuffix("by") == (by != nil)
            }
            // "After 5 games the mean number of goals is 3. After 6 games the mean is 3.5."
            if let m = Words.groups("^after (?:the )?(?:first )?(\\d+) ([a-z]+),? (?:the|his|her|their) (?:\(Self.mean))(?: (?:number|mark|score|time)(?: of [a-z]+)?(?: [a-z]+)?)? (?:is|was) \(Self.amount)$", in: s), let k = Int(m[1]), let mean = value(m, 3) {
                if !hasBase, base.n == nil { base = Group(n: k, mean: mean, name: Set(Words.stems(m[2])), said: "\(k) \(m[2])"); hasBase = true; return true }
                guard hasBase, let n = base.n, base.mean != nil, k == n + 1, after == nil, added == nil else { return false }
                after = Group(n: k, mean: mean); return true
            }
            if let ok = event(s) { return ok }
            // "The mean of 6 numbers is 11", "The mean mark of the 10 boys is 56", "The mean is now 12".
            if let m = Words.groups("^(the|their|his|her|its|a|an) (new |overall |current )?(?:\(Self.mean))( [^,;]*?)?,? (?:is|was|are|=|goes up to|goes down to|rises to|falls to|increases to|decreases to|becomes|drops to|went up to) (now |then |also |still )?(?:exactly )?\(Self.amount)( now)?$", in: s) {
                guard let mean = value(m, 5) else { return false }
                return said(mean, about: m[3], who: m[1].lowercased(), isNow: !m[2].isEmpty && m[2].lowercased().hasPrefix("new") || !m[4].isEmpty && m[4].lowercased().hasPrefix("now") || !m[7].isEmpty || Words.has(#"\b(?:goes|rises|falls|increases|decreases|becomes|drops|went)\b"#, s))
            }
            // "20 people in group A have a mean age of 34", "A group of 8 people have a mean age of 30", "After 5 games a player has a mean score of 18".
            if let m = Words.groups("^(?:(?:after|in|over) (?:(?:her|his|their|the) )?(?:first )?(\\d+) ([a-z]+),? )?(.*?) (?:has|have|had|with|scores?|scored) (?:a|an) (?:\(Self.mean))(?: [a-z]+){0,2} of \(Self.amount)(?: (?:per|a) [a-z]+)?$", in: s) {
                guard let mean = value(m, 4) else { return false }
                let subject = m[3]
                if !m[1].isEmpty {
                    guard !hasBase, Words.every(#"\d"#, in: subject).isEmpty else { return false }
                    base = Group(n: Int(m[1]), mean: mean, name: Set(Words.stems(m[2])), said: "\(m[1]) \(m[2])"); hasBase = true
                    return true
                }
                return said(mean, about: " of " + subject, who: "the", isNow: false)
            }
            // "The sum of 8 numbers is 60", "8 numbers add up to 60", "The total mass of 12 apples is 1.38 kg".
            if let m = Words.groups("^the (?:sum|total)( [^,;]*?)? (?:is|was|=) \(Self.amount)$", in: s), !hasBase {
                let digits = Words.every(#"\d+"#, in: m[1]).compactMap { Int($0[0]) }
                guard digits.count == 1, let total = value(m, 2), !Words.has(DataLists.asking, m[1]) else { return false }
                base = Group(n: digits[0], total: total, name: Set(Words.stems(m[1])), said: "\(digits[0])"); hasBase = true
                return true
            }
            if let m = Words.groups("^(\\d+) ([a-z]+) (?:add up to|have a (?:sum|total) of|total) \(Self.amount)$", in: s), !hasBase {
                guard let total = value(m, 3) else { return false }
                base = Group(n: Int(m[1]), total: total, name: Set(Words.stems(m[2])), said: "\(m[1]) \(m[2])"); hasBase = true
                return true
            }
            // Some of them, said one by one: "Two of the sisters are aged 7 and 8", "Three of the numbers are 5, 8 and 12", "The goalkeeper weighs 90 kg".
            if let m = Words.groups("^(?:the )?(?:other )?(\\d+) (?:of (?:the|these|his|her|their) )?([a-z]+)(?: [a-z]+)? (?:are|were|scored|have [a-z]+|weigh|is|was)(?: aged)? (\(Self.list))$", in: s), hasBase, base.n != nil {
                let values = numbers(m[3])
                guard values.count == Int(m[1]), parts.isEmpty else { return false }
                parts.append(Group(n: values.count, values: values, name: [], said: m[3]))
                return true
            }
            if let m = Words.groups("^(one of the [a-z]+|the [a-z]+|[A-Z][a-z]+)(?: [a-z]+)? (?:is|was|weighs|weighed|scored|has|had)(?: aged| a (?:mass|weight|height|age|score|mark) of)? \(Self.amount)(?: tall| old)?$", in: s), hasBase, base.n != nil, parts.isEmpty, added == nil, removed == nil {
                guard let one = value(m, 2) else { return false }
                parts.append(Group(n: 1, values: [one], name: Set(Words.stems(m[1])).subtracting(["one"]), said: m[2]))
                return true
            }
            // How many there are: "Jo has taken 4 tests", "There are 10 boys and 15 girls in a class", "In a class of 30 students, 14 are boys".
            if let m = Words.groups(#"^(?:there (?:are|were) )?(?:a |an )?(?:in |on )?(?:a |the |one )?(?:class|group|team|school|club|office|company|squad|choir|set)?(?: ?(?:of|has|contains|with) )?(\d+) ([a-z]+)(?: in (?:a|the) [a-z]+)?,? (?:of (?:them|whom|the [a-z]+) )?(?:and )?(?:there are )?(\d+)(?: of (?:them|the [a-z]+))? (?:are )?([a-z]+)(?: (?:in|on) (?:a|the|one) [a-z]+(?: [a-z]+)?)?(?: and the (?:rest|others) are ([a-z]+))?$"#, in: s),
               let a = Int(m[1]), let b = Int(m[3]), counted.isEmpty {
                if Words.has(#"\d+ [a-z]+,? (?:of (?:them|whom|the [a-z]+) )?\d+(?: of (?:them|the [a-z]+))? are\b"#, s) {
                    guard b < a else { return false }
                    whole = Group(n: a, name: Set(Words.stems(m[2])), said: "\(a) \(m[2])")
                    counted = [(b, Words.stem(m[4])), (a - b, m[5].isEmpty ? "" : Words.stem(m[5]))]
                } else {
                    guard m[5].isEmpty else { return false }
                    counted = [(a, Words.stem(m[2])), (b, Words.stem(m[4]))]
                    whole = Group(n: a + b, said: "all \(a + b)")
                }
                return true
            }
            if let m = Words.groups(#"^(?:[A-Z][a-z]+|he|she|a [a-z]+|the [a-z]+|they)(?: [a-z]+)? (?:has|have|had)? ?(?:taken|played|done|sat|completed|takes|plays|scored in|run|had|took|sits|thrown|bowled|has|buys|bought|weighs|picks|collects|posts) (?:in )?(\d+) ([a-z]+)(?: so far)?$"#, in: s), !hasBase, base.n == nil {
                base.n = Int(m[1]); base.name = Set(Words.stems(m[2])); base.said = "\(m[1]) \(m[2])"
                return true
            }
            if let m = Words.groups(#"^(?:there (?:are|were) |in )?(?:a |the )?(?:(?:class|group|team|set|list|box|bag|crate|basket) (?:of|has|contains) )?(\d+) ([a-z]+)(?: (?:in|on|sit|sat|take|took|did|do|play|run|ran|enter|entered) (?:a|an|the|part in a) [a-z]+(?: [a-z]+)?)?$"#, in: s), !hasBase, base.n == nil, counted.isEmpty {
                base.n = Int(m[1]); base.name = Set(Words.stems(m[2])); base.said = "\(m[1]) \(m[2])"
                return true
            }
            // Something that only sets the scene: no number in it, and nothing that changes one.
            return !s.contains(where: \.isNumber) && !Words.has(#"\badd|\bincreas|\bdecreas|\bremov|\breplac|\bdoubl|\bhalv|\bhalf\b|\bmore\b|\bfewer\b|\bless\b|\bjoin|\bleav|\bleft\b|\bmean\b|\baverage\b|\btotal\b|\btwice\b|\btimes\b|\bsame\b|\bboth\b|\beach\b"#, s)
        }

        private static let list = #"[£$€]?-?\d+(?:\.\d+)?(?: ?[a-z]{1,2}\b)?(?:(?:, and |, | and )[£$€]?-?\d+(?:\.\d+)?(?: ?(?!an?\b|is\b|of\b)[a-z]{1,7}\b)?)*"#

        private mutating func numbers(_ words: String) -> [Rational] {
            if let sign = words.first(where: { "£$€".contains($0) }) { money = String(sign) }
            return Words.every(#"-?\d+(?:\.\d+)?"#, in: words).compactMap { Words.value($0[0]) }
        }

        /// Something joining or leaving: nil where the sentence isn't about that, false where it is but can't be read.
        private mutating func event(_ s: String) -> Bool? {
            var isJoining = true
            var m = Words.groups("^(.+?) \(Self.joining)$", in: s)
            if m == nil { m = Words.groups("^(.+?) \(Self.leaving)$", in: s); isJoining = false }
            // "She writes down one more number", "He takes another test"
            if m == nil, let more = Words.groups("^(?:[A-Z][a-z]+|he|she|they|the [a-z]+(?: [a-z]+)?) (?:then )?(?:writes down|takes?|took|sits?|sat|plays?|played|chooses|picks|scores in|scored in|does|did|runs?|ran|adds|gets|receives|buys|has) ((?:one more|another|an extra|a \(Self.order)) [a-z]+)$", in: s) { m = [s, more[1]]; isJoining = true }
            guard let who = m?[1] else { return nil }
            guard isJoining ? added == nil : removed == nil else { return false }
            var group: Group?
            if let g = Words.groups("^(?:the )?(?:numbers?|values?|scores?|marks?|ages?) (\(Self.list))$", in: who) ?? Words.groups("^(\(Self.list))$", in: who), !Words.has(#"^\d+ [a-z]{3,}$"#, who) {
                let values = numbers(g[1])
                group = Group(n: values.count, values: values, said: g[1])
            } else if let g = Words.groups("^(?:another )?(\\d+) (?:of the |more |other |extra |new |further )?[a-z]+,? (?:(?:with [a-z]+(?: of)?|aged|scoring|weighing|of [a-z]+) )?\\(?(\(Self.list))\\)?,?$", in: who), g[2].contains(where: { $0 == "," || $0 == " " }) {
                let values = numbers(g[2])
                guard values.count == Int(g[1]) else { return false }
                group = Group(n: values.count, values: values, said: g[2])
            } else if let g = Words.groups("^(?:the |another )?(\\d+) (?:of the |more |other |new )?([a-z]+) (?:of|with(?: a)?) (?:mean|average)(?: (?:weight|mass|height|age|mark|score|length|time))?(?: of)? \(Self.amount)$", in: who) {
                // "5 letters of mean weight 110 g"
                guard let mean = value(g, 3) else { return false }
                group = Group(n: Int(g[1]), mean: mean, name: Set(Words.stems(g[2])), said: g[1])
            } else if let g = Words.groups("^(?:another|a further|an extra|an additional) (\\d+) (?:more |new |other |of the )?([a-z]+)$", in: who) ?? Words.groups("^(?:the )?(\\d+) (?:more |new |extra |other |further |of the |additional )?(?!cm|kg|g|m\\b)([a-z]{3,})$", in: who) {
                group = Group(n: Int(g[1]), name: Set(Words.stems(g[2])), said: g[1])
            } else if let g = Words.groups("^(?:(?:another|one more|one|an? (?:extra|further|new|additional)|an?|the|1|one of the|an? \(Self.order)|the \(Self.order)|the next) (?:new |extra |more |other )?([a-z]+)(?: [a-z]+)?|[A-Z][a-z]+)(?:,? (?:(?:who is |who's |is )?aged|of (?:height|mass|weight|age|value)|with (?:a|an) (?:height|mass|weight|age|score|mark|value) of|whose (?:height|mass|weight|age|score|mark) is|weighing|who weighs|scoring|who scored|who is|of|,) \(Self.amount)(?: tall| old)?,?)?$", in: who) {
                group = Group(n: 1, name: Set(Words.stems(g[1])), said: "1")
                if !g[2].isEmpty { guard let one = value(g, 2) else { return false }; group!.values = [one]; group!.said = g[2] }
                // ("the mean is added")
                if ["mean", "average", "total", "sum"].contains(g[1].lowercased()) { return false }
            }
            guard let group, group.n ?? 0 >= 1 else { return false }
            if isJoining { added = group } else { removed = group }
            return true
        }

        /// A mean, and which of them it's the mean of.
        private mutating func said(_ mean: Rational, about: String, who: String, isNow: Bool) -> Bool {
            let digits = Words.every(#"(?<![\w.])\d+(?![\w.])"#, in: about).compactMap { Int($0[0]) }
            guard digits.count <= 1 else { return false }
            // (Conditions on which ones: "of the numbers greater than 5".)
            guard !Words.has(#"\bthan\b|\beven\b|\bodd\b|\bprime\b|\bnot\b|\bexcept|\bwithout\b|\bleast\b|\bmost\b|\beach\b|\bboth\b|\bsmallest\b|\blargest\b|\bhighest\b|\blowest\b|\btwice\b|\bspeed\b"#, about) else { return false }
            let n = digits.first
            let name = Set(Words.stems(about)).filter { Int($0) == nil }
            let phrase = about.trimmingCharacters(in: .whitespaces)
            func new(_ n: Int?) -> Group { Group(n: n, mean: mean, name: name, said: phrase) }
            let isRest = Words.has(#"\b(?:remaining|rest|others?|left|still)\b"#, about) && !Words.has(#"\d+ other\b|\bother \d+ (?:new|different)\b|\banother\b"#, about)
            if isNow {
                guard after == nil else { return false }
                after = new(n); return true
            }
            if isRest, hasBase || whole != nil {
                if removed != nil { guard after == nil else { return false }; after = new(n) } else { guard rest == nil else { return false }; rest = new(n) }
                return true
            }
            // "5 new students join the class. Their mean mark is 70."
            if who == "their", let joined = added, joined.values.isEmpty, joined.mean == nil, joined.n ?? 0 > 1, n == nil || n == joined.n {
                added!.mean = mean; return true
            }
            if added?.values.isEmpty == true || removed?.values.isEmpty == true || added != nil || removed != nil {
                // After something has joined or left, a mean of that many is the new one.
                guard hasBase, let before = base.n, after == nil else { return false }
                let count = before + (added?.n ?? 0) - (removed?.n ?? 0)
                if let n, n == count { after = new(n); return true }
                if n == nil, Words.has(#"\bnew\b|\bextra\b|\badded\b|\bjoin"#, about) {
                    guard let joined = added, joined.values.isEmpty, joined.mean == nil, joined.n ?? 0 > 1 else { return false }
                    added!.mean = mean; return true
                }
                // "When a sixth number is included the mean is 15."
                if n == nil, name.isSubset(of: base.name.union(["group", "class", "team", "list", "set", "all", "whol"])) { after = new(count); return true }
                if let joined = added, joined.values.isEmpty, joined.mean == nil, n == joined.n, Words.has(#"\bnew\b|\bextra\b|\bthese\b|\badded\b"#, about) { added!.mean = mean; return true }
                return false
            }
            // Two kinds that were counted: "The mean mark for the boys is 64".
            if !counted.isEmpty {
                if let at = counted.firstIndex(where: { !$0.name.isEmpty && name.contains($0.name) }) {
                    guard n == nil || n == counted[at].n, !parts.contains(where: { $0.name == [counted[at].name] }) else { return false }
                    parts.append(Group(n: counted[at].n, mean: mean, name: [counted[at].name], said: phrase)); return true
                }
                if let at = counted.firstIndex(where: { $0.name.isEmpty }), let word = other(than: counted.map(\.name), in: name) {
                    counted[at].name = word
                    guard n == nil || n == counted[at].n else { return false }
                    parts.append(Group(n: counted[at].n, mean: mean, name: [word], said: phrase)); return true
                }
                if let all = whole, all.mean == nil, n == nil || n == all.n, Words.has(#"\ball\b|\bwhole\b|\bclass\b|\bgroup\b|\bstudents\b|\bpeople\b|\bteam\b"#, about) { whole!.mean = mean; return true }
                return false
            }
            if !hasBase {
                guard let count = n ?? base.n, base.n == nil || n == nil || base.n == n else { return false }
                let named = base.name.union(name)
                base = Group(n: count, mean: mean, name: named, said: base.said.isEmpty ? phrase : base.said); hasBase = true
                return true
            }
            // "3 of the numbers": part of the ones there are.
            if Words.has(#"\d+ of (?:the|these|them|those)\b|\b(?:first|last|top|bottom) \d+\b"#, about), let n, let all = base.n, n < all {
                guard parts.isEmpty else { return false }
                whole = base; parts = [new(n)]; hasBase = true
                return true
            }
            if Words.has(#"\ball\b|\bwhole\b|\boverall\b|\baltogether\b"#, about) {
                guard whole == nil else { return false }
                whole = new(n); if parts.isEmpty { parts = [base] }
                return true
            }
            // Another group beside the first.
            guard let n else { return false }
            if let all = base.n, n < all, !name.isEmpty, whole == nil, parts.isEmpty, Words.has(#"\b(?:of|for) (?:the )?\d+\b"#, about), !Words.has(#"\banother\b|\bother\b"#, about), Words.has(#"\bthe \d+\b"#, about) {
                // "25 students … the 10 boys": the boys are some of the students, unless they've the same name.
                guard name.subtracting(base.name).count >= 1, !Words.has(#"\bboys\b|\bgirls\b|\bmen\b|\bwomen\b"#, base.said) else { return false }
                whole = base; parts = [new(n)]
                return true
            }
            if parts.isEmpty { parts = [base] }
            guard whole == nil || whole?.mean == nil else { return false }
            parts.append(new(n))
            return true
        }

        /// The one word of a phrase that could be the other kind's name.
        private func other(than known: [String], in name: Set<String>) -> String? {
            let people = Set(["girl", "boy", "man", "woman", "adult", "child", "teacher", "student", "male", "female", "dog", "cat"].map(Words.stem))
            let found = name.intersection(people).subtracting(known).subtracting(whole?.name ?? [])
            return found.count == 1 ? found.first : nil
        }

        // MARK: What's asked

        private func d(_ value: Rational) -> Expr { PlainAnswer.decimal(value) }

        /// A group's total, as a sum and a line of working.
        private func total(_ group: Group) -> (value: Rational, sum: Expr, line: MathLine?)? {
            if let total = group.total { return (total, d(total), nil) }
            if !group.values.isEmpty {
                var so = Rational(0)
                for value in group.values { guard let next = so + value else { return nil }; so = next }
                return (so, group.values.count == 1 ? d(so) : .add(group.values.map(d)), nil)
            }
            guard let mean = group.mean, let n = group.n, let all = mean * Rational(n) else { return nil }
            let sum = Expr.multiply([d(mean), .integer(n)])
            return (all, sum, MathLine(sum, d(all)))
        }

        private mutating func asked(_ given: String) -> Problem? {
            var ask = given.replacingOccurrences(of: #"^(?:then|and|now|so|hence),? "#, with: "", options: [.regularExpression, .caseInsensitive])
            // "Work out the mean mass of an apple in grams": the unit wanted.
            var scale = Rational(1), conversion = ""
            if let m = Words.groups(#",? in (grams|g|kilograms|kg|centimetres|cm|metres|m|millilitres|ml|litres|pence|pounds)$"#, in: ask) {
                let names = ["grams": "g", "kilograms": "kg", "centimetres": "cm", "metres": "m", "millilitres": "ml", "litres": "l"]
                let to = names[m[1].lowercased()] ?? m[1].lowercased()
                ask = String(ask.dropLast(m[0].count))
                if let from = unit, from != to {
                    let sizes: [String: (String, Rational)] = ["g": ("mass", Rational(1)), "kg": ("mass", Rational(1000)), "cm": ("length", Rational(1)), "m": ("length", Rational(100)), "ml": ("volume", Rational(1)), "l": ("volume", Rational(1000))]
                    guard let a = sizes[from], let b = sizes[to], a.0 == b.0, let times = a.1 / b.1 else { return nil }
                    scale = times; unit = to
                    conversion = times > Rational(1) ? "1 \(from) is \(PlainAnswer.written(times)) \(to), so multiply by \(PlainAnswer.written(times))." : (Rational(1) / times).map { "\(PlainAnswer.written($0)) \(from) is 1 \(to), so divide by \(PlainAnswer.written($0))." } ?? ""
                } else if unit == nil { return nil }
            }
            guard !Words.has(#"\bdifference\b|\bpercentage\b|\bthan\b|\bmany (?:numbers|students|people|boys|girls)\b|\blowest\b|\bhighest\b|\bsmallest\b|\blargest\b|\bbiggest\b|\bminimum\b|\bmaximum\b|\bpossible\b|\bboth\b|\beach\b"#, ask) else { return nil }
            let digits = Words.every(#"(?<![\w.])\d+(?![\w.])"#, in: ask).compactMap { Int($0[0]) }
            guard digits.count <= 1 || (digits.count == 2 && Words.has(#"\d+ [a-z]+ and (?:the )?(?:\d+ )?[a-z]+$"#, ask)) else { return nil }
            let wantsMean = Words.has("\\b(?:\(Self.mean))\\b", ask), wantsTotal = Words.has(#"\b(?:total|sum)\b|\bhow (?:many|much)\b.*\baltogether\b|\bhow (?:many|much)\b.*\bin all\b"#, ask)
            guard !(wantsMean && wantsTotal), Words.every("\\b(?:\(Self.mean))\\b", in: ask).count <= 1 else { return nil }

            func done(_ value: Rational, _ sum: Expr, _ steps: [Step]) -> Problem? {
                guard let shown = value * scale else { return nil }
                var last = steps
                if scale != Rational(1) {
                    if let end = last.indices.last, last[end].lines.isEmpty { last[end].lines = [MathLine(sum, d(value))] }
                    last.append(Step("Change the unit", conversion).hinted(nil, conversion))
                }
                return PlainAnswer.number(shown, sum: scale == Rational(1) ? sum : d(value) * d(scale), last, form: form, money: money, unit: unit, text: text)
            }
            let idea = "The mean times how many there are is their total."

            // Every number changed the same way: so is the mean.
            if let change {
                guard let mean = base.mean, added == nil, removed == nil, after == nil, parts.isEmpty, wantsMean, let new = change.isTimes ? mean * change.by : mean + change.by else { return nil }
                let sum: Expr = change.isTimes ? d(mean) * d(change.by) : d(mean) + d(change.by)
                return done(new, sum, [Step("Do the same to the mean", "If you \(change.words) for every number, the mean changes the same way.")])
            }

            // Something joins or leaves.
            if added != nil || removed != nil || after != nil {
                // "What mark must she get in her 5th test": the one that's needed joins.
                if added == nil, removed == nil, after != nil {
                    guard Words.has("\\b(?:next|last|final|\(Self.order))\\b", ask), let n = base.n, after?.n == nil || after?.n == n + 1 else { return nil }
                    if let m = Words.groups("\\b(\(Self.order)) ", in: ask), let place = Words.count(m[1]) { guard place == n + 1 else { return nil } }
                    added = Group(n: 1, said: "1")
                }
                guard parts.isEmpty, rest == nil, hasBase, let n = base.n, let before = total(base) else { return nil }
                let count = n + (added?.n ?? 0) - (removed?.n ?? 0)
                guard count >= 1, removed == nil || removed!.n! < n else { return nil }
                if let after { guard after.n == nil || after.n == count else { return nil } }
                let first = Step("Find the total to start with", idea, before.line.map { [$0] } ?? [])
                let into = added.flatMap(total), out = removed.flatMap(total)
                if let after, let mean = after.mean {
                    // What joined or left is wanted.
                    guard let new = mean * Rational(count) else { return nil }
                    let second = Step("Find the total afterwards", "There are \(count) then.", [MathLine(d(mean) * .integer(count), d(new))])
                    let group: Group, value: Rational, sum: Expr, isJoining: Bool
                    if let added, into == nil, removed == nil || out != nil {
                        guard let rest = new - before.value, let all = rest + (out?.value ?? Rational(0)) else { return nil }
                        group = added; value = all; isJoining = true
                        sum = out == nil ? d(new) - d(before.value) : .add([d(new), .multiply([.minusOne, d(before.value)]), d(out!.value)])
                    } else if let removed, out == nil, added == nil || into != nil {
                        guard let rest = before.value - new, let all = rest + (into?.value ?? Rational(0)) else { return nil }
                        group = removed; value = all; isJoining = false
                        sum = into == nil ? d(before.value) - d(new) : .add([d(before.value), .multiply([.minusOne, d(new)]), d(into!.value)])
                    } else { return nil }
                    let step = Step("Take one from the other", isJoining ? "The difference is what was added." : "The difference is what was taken away.")
                    let k = group.n!
                    if k == 1 {
                        guard !wantsMean, !wantsTotal, digits.isEmpty else { return nil }
                        guard Words.has("\\b(?:number|value|score|mark|points|age|old|weight|weigh|mass|height|tall|time|goals|runs|\(Self.order)|added|removed|this|need|must)\\b", ask) else { return nil }
                        return done(value, sum, [first, second, step])
                    }
                    guard digits.allSatisfy({ $0 == k }), Words.has(#"\b(?:new|added|extra|these|two|2|more|other|removed|numbers|students|people|\d+)\b"#, ask) else { return nil }
                    if wantsTotal { return done(value, sum, [first, second, step]) }
                    guard wantsMean, Words.has(#"\b(?:new|added|extra|these|removed|other)\b|\bthe \d+\b"#, ask), let mean = value / Rational(k) else { return nil }
                    return done(mean, PlainAnswer.over(d(value), .integer(k)), [first, second, Step("Take one from the other", isJoining ? "That's the total of the ones added." : "That's the total of the ones taken away.", [MathLine(sum, d(value))]), Step("Share it out", "There are \(k) of them.")])
                }
                // The new mean is wanted.
                guard wantsMean || wantsTotal, digits.allSatisfy({ $0 == count }), added == nil || into != nil, removed == nil || out != nil else { return nil }
                // (Not the mean of the ones that joined.)
                guard Words.has(#"\bnew\b|\bnow\b|\bremaining\b|\bleft\b|\bstill\b|\ball\b|\bwhole\b|\bother\b|\brest\b|\bclass\b|\bgroup\b|\bteam\b|\blist\b"#, ask) || digits == [count] || !Words.has(#"\bof\b|\bfor\b"#, ask) else { return nil }
                if Words.has(#"\bnew (?!mean|average|total|sum|overall|list|class|group|team|set)[a-z]+"#, ask) { return nil }
                var parts: [Expr] = [d(before.value)], value = before.value, steps = [first], words: [String] = []
                if let into, let added {
                    guard let next = value + into.value else { return nil }
                    value = next; parts.append(d(into.value)); words.append("add what joined")
                    if let line = into.line { steps.append(Step("Find the total of the ones that joined", "Their mean times how many joined.", [line])) } else if added.values.count > 1 { steps.append(Step("Add up the ones that joined", "That's how much the total goes up by.", [MathLine(into.sum, d(into.value))])) }
                }
                if let out, let removed {
                    guard let next = value - out.value else { return nil }
                    value = next; parts.append(.multiply([.minusOne, d(out.value)])); words.append("take away what left")
                    if removed.values.count > 1 { steps.append(Step("Add up the ones that left", "That's how much the total goes down by.", [MathLine(out.sum, d(out.value))])) }
                }
                steps.append(Step("Find the new total", words.joined(separator: " and ").capitalizedFirst + ".", [MathLine(.add(parts), d(value))]))
                if wantsTotal { return done(value, .add(parts), Array(steps.dropLast())) }
                guard let mean = value / Rational(count) else { return nil }
                return done(mean, PlainAnswer.over(d(value), .integer(count)), steps + [Step("Share it out", "There are \(count) now.")])
            }

            // One group: its total, or its mean from a total.
            if parts.isEmpty, rest == nil, whole == nil, hasBase, let n = base.n {
                guard digits.allSatisfy({ $0 == n }), !Words.has(#"\b(?:other|new|remaining|next|extra|first|last)\b"#, ask) else { return nil }
                if wantsTotal, let all = total(base), base.total == nil { return done(all.value, all.sum, [Step("Turn the mean round", idea)]) }
                if wantsMean, let all = base.total, let mean = all / Rational(n) { return done(mean, PlainAnswer.over(d(all), .integer(n)), [Step("Share it out", "The mean is the total divided by how many there are.")]) }
                return nil
            }

            // Parts of a whole.
            // "The mean mass of the 8 rowers and the cox": the one that's named goes with the group, it isn't one of them.
            if whole == nil, hasBase, parts.count == 1, !parts[0].values.isEmpty, let n = base.n, let k = parts[0].n,
               Words.has("\\band (?:the |his |her |their |both |these )?(?:\\d+ )?(?:\(parts[0].name.map { $0 + "[a-z]*" }.joined(separator: "|") + "|§"))", ask) || digits == [n + k] || Words.has(#"\bincluding\b"#, ask) { parts = [base] + parts }
            if whole == nil, parts.count >= 2 || rest != nil { whole = Group(said: "") }
            if whole == nil, hasBase, parts.count == 1 { whole = base }
            if whole?.mean == nil, hasBase, parts.count == 1, rest == nil, parts[0].values.count >= 1 { whole = base }
            guard var all = whole else { return nil }
            var pieces = parts + (rest.map { [$0] } ?? [])
            if hasBase, rest != nil, parts.isEmpty { all = base }
            guard !pieces.isEmpty, pieces.allSatisfy({ total($0) != nil || $0.n == nil }) else { return nil }
            let known = pieces.compactMap(\.n).reduce(0, +)
            if all.mean == nil {
                // The whole's mean is wanted.
                guard wantsMean || wantsTotal, pieces.count >= 2, pieces.allSatisfy({ total($0) != nil }), all.n == nil || all.n == known, digits.allSatisfy({ $0 == known }) || Set(digits).isSubset(of: Set(pieces.compactMap(\.n))) else { return nil }
                let labels = pieces.map { piece in piece.name.subtracting(pieces.filter { $0.said != piece.said }.reduce(Set<String>()) { $0.union($1.name) }) }
                let words = Set(Words.stems(ask)), meant = labels.filter { !$0.isDisjoint(with: words) }.count
                guard Words.has(#"\b(?:all|whole|overall|combined|altogether|together|total|class|group|both|everyone)\b"#, ask) || digits == [known] || meant == pieces.count, meant == 0 || meant == pieces.count || digits == [known], digits.isEmpty || digits == [known] || meant == pieces.count else { return nil }
                var sum = Rational(0), lines: [MathLine] = [], terms: [Expr] = []
                for piece in pieces { guard let one = total(piece), let next = sum + one.value else { return nil }; sum = next; terms.append(d(one.value)); if let line = one.line { lines.append(line) } }
                guard let mean = sum / Rational(known) else { return nil }
                let steps = [Step("Find each group's total", idea, lines), Step("Add the totals", "That's the total for all of them together.", [MathLine(.add(terms), d(sum))])]
                if wantsTotal { return done(sum, .add(terms), [steps[0]]) }
                return done(mean, PlainAnswer.over(d(sum), .integer(known)), steps + [Step("Share it out", "There are \(known) altogether.", [MathLine(.add(pieces.map { .integer($0.n!) }), .integer(known))])])
            }
            // One part of it is wanted.
            guard let n = all.n, known < n, let whole = total(all) else { return nil }
            let left = n - known
            let words = Set(Words.stems(ask))
            let names = pieces.reduce(Set<String>()) { $0.union($1.name) }.subtracting(all.name).subtracting(["number", "mark", "score", "age", "height", "weight", "mass", "time", "length"].map(Words.stem))
            guard names.isDisjoint(with: words), digits.allSatisfy({ $0 == left }) else { return nil }
            let kinds = counted.filter { word in !word.name.isEmpty && !pieces.contains { $0.name.contains(word.name) } }
            let isOther = Words.has("\\b(?:other|others|rest|remaining|missing|left|last|\(Self.order))\\b", ask)
            if !isOther {
                // "the girls", where the boys are the ones known: a kind that's been counted, or the one left when the other is boys, or men.
                let pairs = ["boy": "girl", "girl": "boy", "man": "woman", "woman": "man", "adult": "child", "child": "adult", "mal": "femal", "femal": "mal"]
                let opposite = pieces.flatMap { $0.name }.compactMap { pairs[$0] }
                guard words.contains(where: { word in kinds.contains { $0.name == word } || opposite.contains(word) }) else { return nil }
            }
            if let m = Words.groups("\\b(\(Self.order)) ", in: ask), let place = Words.count(m[1]) { guard left == 1, place == n else { return nil } }
            var taken = Rational(0), steps = [Step("Find the total of all \(n)", idea, whole.line.map { [$0] } ?? [])], terms: [Expr] = [d(whole.value)]
            for piece in pieces { guard let one = total(piece), let next = taken + one.value else { return nil }; taken = next; terms.append(.multiply([.minusOne, d(one.value)])); if let line = one.line { steps.append(Step("Find the total of the \(piece.n!)", "Their mean times how many of them there are.", [line])) } }
            guard let value = whole.value - taken else { return nil }
            pieces = []
            if left == 1 {
                guard !wantsMean, !wantsTotal else { return nil }
                return done(value, .add(terms), steps + [Step("Take away the ones that are known", "What's left is the other one.")])
            }
            if wantsTotal { return done(value, .add(terms), steps) }
            guard wantsMean, let mean = value / Rational(left) else { return nil }
            return done(mean, PlainAnswer.over(d(value), .integer(left)), steps + [Step("Take away the ones that are known", "What's left is the total for the others.", [MathLine(.add(terms), d(value))]), Step("Share it out", "That leaves \(left) of them.")])
        }
    }
}
