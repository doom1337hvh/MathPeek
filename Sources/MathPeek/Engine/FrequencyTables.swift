import Foundation

/// Questions about a frequency table: the mean, median, mode and range, how many there are altogether, how many of a kind, the chance of one of them, a frequency
/// that's missing. Classes ("0 < t ≤ 10") give an estimate of the mean from their middles, the modal class and the class with the median.
enum FrequencyTables {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bfrequenc|\bprobability\b|\bnumber of\b|\bf ?[:=]"#, input), input.contains(where: \.isNumber), let question = PlainQuestion.read(input), let table = TableRows.read(question.lines),
              let rest = PlainQuestion.read(table.rest.joined(separator: "\n")) else { return nil }
        var found: Problem?
        if table.heading == .probability || table.heading == .relative { found = ToldTables.answer(table, rest) } else { found = Reading(table, rest)?.answer() }
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    /// Words a question about a table can have beside the table's own.
    private static let plain: Set<String> = Set(["number", "value", "data", "set", "score", "mark", "result", "get", "got", "take", "took", "taken", "live", "own", "score", "read", "record", "play", "ask", "student", "people", "person", "there", "with",
                                                 "class", "interval", "group", "table", "per", "roll", "spin", "throw", "day", "game", "match", "size", "chosen", "choose", "picked", "pick", "selected", "select", "random", "information", "distribution",
                                                 "than", "were", "who", "which", "whose", "went", "go", "visit", "make", "made", "long", "old", "spent", "spend", "use", "sent", "send", "answer"].map(Words.stem))

    private struct Reading {
        var table: TableRows
        let form: AnswerForm, text: String
        var ask: String
        /// How many there are altogether, as the question says it.
        var stated: Rational?
        /// The mean, told so that a frequency can be found.
        var mean: Rational?
        /// "In the next match 6 goals are scored."
        var extra: Rational?
        var vocabulary: Set<String>
        var lead: [Step] = []

        /// What the values count: "goal" of "Number of goals scored".
        var head: String {
            let words = Words.stems(table.label.replacingOccurrences(of: #"\([^()]*\)|,.*$"#, with: "", options: .regularExpression)).filter { $0 != "number" }
            return words.first ?? ""
        }

        /// The unit in the values' heading: "Time, t (minutes)", "Length (x cm)".
        var unit: String? {
            Words.groups(#"\((?:in )?(?:[a-zA-Z] )?(mm|cm|m|km|g|kg|ml|litres|minutes|seconds|hours|years|mph|km/h|°C)\)"#, in: table.label)?[1]
        }

        init?(_ given: TableRows, _ question: PlainQuestion) {
            table = given; form = question.form; text = question.text
            let sentences = DataLists.sentences(Words.numbered(Words.grouped(question.text)))
            guard let last = sentences.last, sentences.count <= 7 else { return nil }
            ask = last
            vocabulary = FrequencyTables.plain.union(Words.stems(table.label)).union(Words.stems(table.counted))
            for sentence in sentences.dropLast() { guard told(sentence) else { return nil } }
            guard settle() else { return nil }
        }

        private mutating func state(_ n: Rational) -> Bool { guard stated == nil || stated == n else { return false }; stated = n; return true }

        private mutating func told(_ sentence: String) -> Bool {
            guard !Words.has(DataLists.asking, sentence) else { return false }
            if let m = Words.groups(#"^the mean (?:number |score |mark )?(?:of )?(.*?) ?(?:is|was) (\d+(?:\.\d+)?)$"#, in: sentence), let value = Words.value(m[2]) { guard mean == nil else { return false }; mean = value; return true }
            if let m = Words.groups(#"^(?:in|on) the next ([a-z]+),? (?:the team scores |he scores |she scores )?(\d+)(?: ([a-z]+)(?: (?:are|were|is|was) [a-z]+)?)?$"#, in: sentence), let value = Words.value(m[2]) {
                guard extra == nil, m[3].isEmpty || Words.stem(m[3]) == head else { return false }
                extra = value; vocabulary.formUnion([Words.stem(m[1]), "all"]); return true
            }
            let numbers = Words.every(#"(?<![\w.])\d+(?:\.\d+)?(?![\w.])"#, in: sentence).compactMap { Words.value($0[0]) }
            vocabulary.formUnion(Words.stems(sentence))
            // "One of the students is chosen at random."
            if Words.has(#"\bat random\b"#, sentence) { return numbers.isEmpty && Words.has(#"^(?:one|an?) (?!.*\b(?:and|then|who|with|from)\b)"#, sentence) && !Words.has(#"\breplac|\banother\b"#, sentence) }
            guard !Words.has(#"\b(?:more|less|fewer|another|extra|wrong|mistake|instead|changed?|twice|double|half|removed|left|(?<!\d )(?<!of )(?<!the )leaves|joins?|new|missing|not|if|except|costs?|different)\b|£"#, sentence), numbers.count <= 1, numbers.first?.isInteger ?? true else { return false }
            if let n = numbers.first { return state(n) }
            return true
        }

        /// The table made whole: its totals agree, and a frequency that's missing found where the question tells enough.
        private mutating func settle() -> Bool {
            if let total = table.total { guard state(total) else { return false } }
            if table.heading == .cumulative {
                // Each class's own frequency is what it adds.
                var before = Rational(0), edge: Rational?, taken: [MathLine] = []
                for at in table.rows.indices {
                    guard let n = table.rows[at].number, before <= n, let own = n - before, table.rows[at].high != nil else { return false }
                    if table.rows[at].low == nil { table.rows[at].low = edge; table.rows[at].hasLow = !table.rows[at].hasHigh } else if table.rows[at].low != table.rows[0].low { return false }
                    if at > 0 { taken.append(MathLine(PlainAnswer.decimal(n) - PlainAnswer.decimal(before), PlainAnswer.decimal(own))) }
                    table.rows[at].cell = .number(own); before = n; edge = table.rows[at].high
                }
                lead = [Step("Find how many are in each class", "Each running total counts everyone so far, so take away the one before it.", taken)]
                return state(before) && mean == nil
            }
            var known = Rational(0), times = Rational(0), letters = Set<String>(), blanks = 0
            for row in table.rows {
                switch row.cell {
                case .number(let n): guard let next = known + n else { return false }; known = next
                case .letter(let k, let name): guard let next = times + k else { return false }; times = next; letters.insert(name)
                case .blank: blanks += 1; times = Rational(1)
                }
            }
            if letters.isEmpty, blanks == 0 { return (stated == nil || stated == known) && mean == nil }
            guard letters.count + blanks == 1, blanks == 0 || letters.isEmpty else { return false }
            let name = letters.first ?? "?", x: Rational
            let frequencies = table.rows.compactMap(\.number)
            if let stated, mean == nil {
                guard let left = stated - known, let one = left / times else { return false }
                x = one
                let sum = PlainAnswer.decimal(stated) - (frequencies.count == 1 ? PlainAnswer.decimal(known) : .add(frequencies.map(PlainAnswer.decimal)))
                lead = [Step("Use the total", "The frequencies add up to \(PlainAnswer.written(stated)).", [MathLine(times == Rational(1) ? .symbol(letters.first ?? "missing") : PlainAnswer.decimal(times) * .symbol(name), sum)])]
                missing = (x, times == Rational(1) ? sum : PlainAnswer.over(PlainAnswer.decimal(left), PlainAnswer.decimal(times)))
            } else if let mean, stated == nil, table.isNumeric {
                // Σfx = mean × Σf, with x in both.
                var top = Rational(0), topTimes = Rational(0)
                for row in table.rows {
                    switch row.cell {
                    case .number(let n): guard let part = row.value! * n, let next = top + part else { return false }; top = next
                    case .letter(let k, _): guard let part = row.value! * k, let next = topTimes + part else { return false }; topTimes = next
                    case .blank: topTimes = row.value!
                    }
                }
                guard let flat = mean * known, let slope = mean * times, let right = flat - top, let left = topTimes - slope, !left.isZero, let one = right / left else { return false }
                x = one
                let letter = Expr.symbol(letters.first ?? "x"), show = PlainAnswer.decimal
                lead = [Step("Write the mean with \(letters.first ?? "x") in it", "The mean is the total of value × frequency, divided by the total frequency.", [MathLine(PlainAnswer.over(show(top) + show(topTimes) * letter, show(known) + show(times) * letter), show(mean))]),
                        Step("Multiply both sides by the bottom", "That gets rid of the fraction.", [MathLine(show(top) + show(topTimes) * letter, show(flat) + show(slope) * letter)]),
                        Step("Get \(letters.first ?? "x") on its own", "Take the \(letters.first ?? "x") terms to one side and the numbers to the other.", [MathLine(show(left) * letter, show(right))])]
                missing = (x, PlainAnswer.over(show(right), show(left)))
            } else { return false }
            guard x.isInteger, x.numerator >= 0 else { return false }
            letter = letters.first
            for at in table.rows.indices {
                switch table.rows[at].cell {
                case .letter(let k, _): guard let n = k * x else { return false }; table.rows[at].cell = .number(n)
                case .blank: table.rows[at].cell = .number(x)
                case .number: break
                }
            }
            return true
        }

        private var missing: (Rational, Expr)?, letter: String?

        // MARK: The answers

        private static let command = #"(?:hence,? |so )?(?:work out|find|calculate|what (?:is|was|are)|write down|estimate|determine|state|give|write)"#

        func answer() -> Problem? {
            let counts = table.rows.compactMap(\.number)
            guard counts.count == table.rows.count else { return nil }
            var total = Rational(0)
            for n in counts { guard let next = total + n else { return nil }; total = next }
            guard total.numerator > 0 else { return nil }
            if let missing, Words.has("^\(Self.command) (?:the )?(?:value of )?(?:\(letter ?? "missing frequency")|(?:the )?missing (?:frequency|number|value))$", ask) {
                var steps = lead
                if mean == nil, letter == nil { steps = [Step("Use the total", "The frequencies add up to \(PlainAnswer.written(total)).")] }
                return PlainAnswer.number(missing.0, sum: missing.1, steps, form: form, text: text)
            }
            guard mean == nil else { return nil }
            // The averages.
            if let m = Words.groups("^(?:which (?:is|was) )?(?:\(Self.command) )?(?:an? )?(?:estimate (?:for |of )?)?(?:the )?(?:estimated )?(modal class(?: interval)?|modal group|modal interval|median class(?: interval)?|median|mean|average|mode|modal|range)\\b(.*)$", in: ask), Words.has("^(?:which|\(Self.command))", ask), isKnown(m[2], total) {
                let what = m[1].lowercased()
                if what.hasPrefix("modal ") || (what == "modal" && table.isGrouped) { return modalClass(counts) }
                if what.hasPrefix("median ") { return medianClass(counts, total) }
                switch what {
                case "mean", "average": return meanAnswer(counts, total)
                case "median": return table.isNumeric && extra == nil ? median(counts, total) : nil
                case "mode", "modal": return table.isGrouped || extra != nil ? nil : mode(counts)
                case "range":
                    let there = zip(table.rows, counts).filter { $0.1.numerator > 0 }.compactMap { $0.0.value }
                    guard table.isNumeric, extra == nil, let a = there.first, let b = there.last, let gap = b - a else { return nil }
                    return PlainAnswer.number(gap, sum: PlainAnswer.decimal(b) - PlainAnswer.decimal(a), lead + [Step("Take the smallest from the largest", "Use the values themselves, not the frequencies.")], form: form, unit: unit, text: text)
                default: return nil
                }
            }
            guard extra == nil else { return nil }
            // "Work out the frequency density for the class 20 < t ≤ 40": the height of its bar in a histogram.
            if table.isGrouped, let m = Words.groups("^\(Self.command) the (?:frequency density|height of the bar)(?: (?:for|of))? the (?:(first|second|third|last) )?(?:class|class interval|interval|group|bar)(?: for)? ?(.*)$", in: ask) {
                func plain(_ text: String) -> String { text.filter { !$0.isWhitespace }.replacingOccurrences(of: "⩽", with: "≤").replacingOccurrences(of: "–", with: "-") }
                let at = m[1].isEmpty ? table.rows.indices.filter { plain(table.rows[$0].name) == plain(m[2]) }.only : (m[2].isEmpty ? (m[1].lowercased() == "last" ? table.rows.count - 1 : Words.count(m[1]).map { $0 - 1 }) : nil)
                guard let at, table.rows.indices.contains(at), !table.rows[at].isWhole, let low = table.rows[at].low, let high = table.rows[at].high, let width = high - low, width.numerator > 0, let value = counts[at] / width else { return nil }
                return PlainAnswer.number(value, sum: PlainAnswer.over(show(counts[at]), show(width)), lead + [Step("Find the class width", "Take the bottom end of the class from the top end.", [MathLine(show(high) - show(low), show(width))]), Step("Divide the frequency by the class width", "The frequency of this class is \(PlainAnswer.written(counts[at])).")], form: form, text: text)
            }
            if table.isGrouped, let m = Words.groups(#"^(?:in )?(?:which|what|\#(Self.command) the) (?:class|class interval|interval|group) (?:(?:that |which )?contains the median|(?:does|is) the median(?: lie)?(?: in)?|(?:in which|where) the median lies|has the (?:highest|greatest) frequency)$"#, in: ask) {
                return m[0].lowercased().contains("median") ? medianClass(counts, total) : modalClass(counts)
            }
            return counted(counts, total)
        }

        /// Whether the words after "the mean" only say what it's the mean of.
        private func isKnown(_ tail: String, _ total: Rational) -> Bool {
            var ledger = Ledger(tail)
            let whole = extra == nil ? total : total + Rational(1) ?? total
            while let m = ledger.take(#"(?<![\w.])\d+(?:\.\d+)?(?![\w.])"#) { guard Words.value(m[0]) == whole else { return false } }
            if extra != nil { guard Words.has(#"\ball\b|\bnew\b|\bnow\b"#, tail) else { return false } }
            return Words.stems(ledger.rest).allSatisfy { vocabulary.contains($0) || (extra != nil && ["new", "now", "all"].contains($0)) }
        }

        private func show(_ n: Rational) -> Expr { PlainAnswer.decimal(n) }

        private func meanAnswer(_ counts: [Rational], _ total: Rational) -> Problem? {
            var steps = lead, values: [Rational] = []
            if table.isGrouped {
                // (Somebody "10-19" is under 20, so for ages the middle is taken as 14.5 by some and 15 by others.)
                guard !(table.rows[0].isWhole && Words.has(#"\bages?\b"#, table.label)) else { return nil }
                for row in table.rows { guard let low = row.low, let high = row.high, let sum = low + high, let middle = sum / Rational(2) else { return nil }; values.append(middle) }
                guard extra == nil else { return nil }
                steps.append(Step("Find the middle of each class", "The exact values aren't known, so the middle stands for all of them.", zip(table.rows, values).map { MathLine(PlainAnswer.over(show($0.0.low!) + show($0.0.high!), .integer(2)), show($0.1)) }))
            } else {
                guard table.isNumeric else { return nil }
                values = table.rows.compactMap(\.value)
            }
            var sum = Rational(0), parts: [Expr] = []
            for (value, n) in zip(values, counts) { guard let part = value * n, let next = sum + part else { return nil }; sum = next; parts.append(show(value) * show(n)) }
            steps.append(Step("Multiply each \(table.isGrouped ? "middle" : "value") by its frequency and add", "This gives the total of all the values.", [MathLine(.add(parts), show(sum))]))
            steps.append(Step("Add up the frequencies", "This is how many there are.", [MathLine(.add(counts.map(show)), show(total))]))
            var top = sum, bottom = total
            if let extra {
                guard let more = sum + extra, let one = total + Rational(1) else { return nil }
                steps.append(Step("Take in the new one", "Add it to the total, and count one more.", [MathLine(show(sum) + show(extra), show(more)), MathLine(show(total) + .integer(1), show(one))]))
                (top, bottom) = (more, one)
            }
            guard let mean = top / bottom else { return nil }
            steps.append(Step("Divide the total by how many there are", "The mean is what each would have if it were all shared equally."))
            return PlainAnswer.number(mean, sum: PlainAnswer.over(show(top), show(bottom)), steps, form: form, unit: unit, text: text)
        }

        private func median(_ counts: [Rational], _ total: Rational) -> Problem? {
            let n = total.numerator, values = table.rows.compactMap(\.value)
            func value(at place: Int) -> Rational? {
                var seen = 0
                for (value, count) in zip(values, counts) { seen += count.numerator; if place <= seen { return value } }
                return nil
            }
            var running: [String] = [], seen = 0
            for count in counts { seen += count.numerator; running.append("\(seen)") }
            guard n >= 2, let a = value(at: (n + 1) / 2), let b = value(at: n / 2 + 1), let sum = a + b, let middle = sum / Rational(2) else { return nil }
            let place = n % 2 == 1 ? "There are \(n) values, so the middle one is number \((n + 1) / 2)." : "There are \(n) values, so the middle two are numbers \(n / 2) and \(n / 2 + 1)."
            let steps = lead + [Step("Find the middle place", place).hinted(nil, "Add up the frequencies to see how many values there are. The median is halfway along them."),
                                Step("Count along the frequencies", "Adding them as you go gives \(running.joined(separator: ", ")).").hinted(nil, "Add them up as you go, and stop at the row that takes you to the middle place.")]
            return PlainAnswer.number(middle, sum: a == b ? show(a) : PlainAnswer.over(show(a) + show(b), .integer(2)), steps, form: form, unit: unit, text: text)
        }

        private func mode(_ counts: [Rational]) -> Problem? {
            guard let most = counts.max(by: { $0 < $1 }), counts.filter({ $0 == most }).count == 1, let at = counts.firstIndex(of: most) else { return nil }
            let row = table.rows[at], step = Step("Look for the highest frequency", "\(row.name) comes up \(PlainAnswer.written(most)) times, more than any other.").hinted(nil, "The mode is the value that comes up most, not how many times it comes up.")
            guard let value = row.value else { return PlainAnswer.words(text, row.name, lead + [step]) }
            return PlainAnswer.number(value, sum: show(value), lead + [step], form: form, unit: unit, text: text)
        }

        private func modalClass(_ counts: [Rational]) -> Problem? {
            // (With classes of different widths it's the tallest bar that counts, not the highest frequency.)
            let widths = Set(table.rows.compactMap { row in row.low.flatMap { low in row.high.flatMap { $0 - low } } }.map { "\($0.numerator)/\($0.denominator)" })
            guard table.isGrouped, extra == nil, widths.count == 1, let most = counts.max(by: { $0 < $1 }), counts.filter({ $0 == most }).count == 1, let at = counts.firstIndex(of: most) else { return nil }
            return PlainAnswer.words(text, table.rows[at].name, lead + [Step("Look for the highest frequency", "It's \(PlainAnswer.written(most)), so that class is the modal class.").hinted(nil, "The modal class is the class with the most in it.")])
        }

        private func medianClass(_ counts: [Rational], _ total: Rational) -> Problem? {
            guard table.isGrouped, extra == nil else { return nil }
            let n = total.numerator, places = Set([(n + 1) / 2, n / 2 + 1])
            var seen = 0, found: [Int] = [], running: [String] = []
            for (at, count) in counts.enumerated() { let before = seen; seen += count.numerator; running.append("\(seen)"); if places.contains(where: { $0 > before && $0 <= seen }) { found.append(at) } }
            // (The two middle values in two classes would leave it open.)
            guard n >= 2, found.count == 1 else { return nil }
            let place = n % 2 == 1 ? "There are \(n) values, so the middle one is number \((n + 1) / 2)." : "There are \(n) values, so the middle two are numbers \(n / 2) and \(n / 2 + 1)."
            return PlainAnswer.words(text, table.rows[found[0]].name, lead + [Step("Find the middle place", place).hinted(nil, "Add up the frequencies to see how many values there are. The median is halfway along them."),
                                Step("Count along the frequencies", "Adding them as you go gives \(running.joined(separator: ", ")).").hinted(nil, "Add them up as you go, and stop at the row that takes you to the middle place.")])
        }

        // MARK: How many of a kind

        private func counted(_ counts: [Rational], _ total: Rational) -> Problem? {
            var phrase = ask
            enum Want { case count, chance, percentage, fraction }
            var want = Want.count, noun = ""
            if let m = Words.groups("^(?:(?:if |when )?(?:one|an?) [^,]*? is (?:chosen|picked|selected) at random,? )?\(Self.command) (?:an estimate (?:for|of) )?(?:the )?(?:probability|relative frequency|chance) (?:of|that|with which|for) (.+)$", in: ask) {
                want = .chance; phrase = m[1]
                if Words.has(#"\b(?:both|2|3|two|three|and)\b.*\b(?:both|all)\b|\bboth\b"#, phrase) { return nil }
            } else if let m = Words.groups(#"^(?:what|\#(Self.command) the) (percentage|proportion|fraction) of (?:the |these |all )?(.+)$"#, in: ask) { want = m[1].lowercased() == "percentage" ? .percentage : .fraction; phrase = m[2] }
            else if let m = Words.groups("^\(Self.command) the total (?:number of )?([a-z]+)\\b(.*)$", in: ask) { return altogether(Words.stem(m[1]), m[2], counts, total) }
            else if let m = Words.groups(#"^(?:(?:work out|find|calculate) )?(?:in |on |for )?how many (?:of (?:the|these) )?(?:(\d+) )?([a-z]+)\b(.*)$"#, in: ask) ?? Words.groups(#"^\#(Self.command) (?:the )?number of ()([a-z]+)\b(.*)$"#, in: ask) {
                if !m[1].isEmpty { guard Words.value(m[1]) == total else { return nil } }
                noun = Words.stem(m[2]); phrase = m[3]
                if !Words.has(#"\d|\bno\b|\bnone\b|\bodd\b|\beven\b"#, phrase), table.isNumeric || table.isGrouped { return altogether(noun, phrase, counts, total) }
                guard noun != head || !table.isNumeric else { return nil }
            } else { return nil }
            guard let (fits, isAll) = chosen(&phrase, total) else { return nil }
            _ = isAll
            guard Words.stems(phrase).allSatisfy({ vocabulary.contains($0) }), want != .count || vocabulary.contains(noun) else { return nil }
            let picked = zip(fits, counts).filter(\.0).map(\.1)
            var sum = Rational(0)
            for n in picked { guard let next = sum + n else { return nil }; sum = next }
            guard !picked.isEmpty, picked.count < counts.count || want == .count else { return nil }
            let names = zip(fits, table.rows).filter(\.0).map(\.1.name)
            let add = Step(picked.count == 1 ? "Read the frequency" : "Add the frequencies that fit", names.count > 1 ? "They're the ones for \(names.dropLast().joined(separator: ", ")) and \(names.last!)." : "It's the one for \(names[0]).", [picked.count == 1 ? MathLine(.symbol("frequency"), show(sum)) : MathLine(.add(picked.map(show)), show(sum))])
                .hinted(nil, picked.count == 1 ? nil : "Go down the table and pick out every row that fits what's asked.")
            if want == .count { return PlainAnswer.number(sum, sum: picked.count == 1 ? show(sum) : .add(picked.map(show)), lead + [Step(add.title, add.explanation).hinted(nil, add.hint?.how)], form: form, text: text) }
            let all = Step("Put it over the total", "There are \(PlainAnswer.written(total)) altogether.", want == .percentage ? [MathLine(parts: [PlainAnswer.fraction(sum.numerator, total.numerator)])] : [])
            guard let share = sum / total else { return nil }
            var form = form
            if want == .percentage { form.asPercentage = true }
            if want == .fraction { form.asFraction = true }
            return PlainAnswer.chance(share, sum: PlainAnswer.fraction(sum.numerator, total.numerator), lead + [add, all], form: form, text: text)
        }

        /// How many there are of what the values count (every value times its frequency), or of what the frequencies count.
        private func altogether(_ noun: String, _ tail: String, _ counts: [Rational], _ total: Rational) -> Problem? {
            var ledger = Ledger(tail)
            while let m = ledger.take(#"(?<![\w.])\d+(?![\w.])"#) { guard Words.value(m[0]) == total else { return nil } }
            guard Words.stems(ledger.rest, dropping: ["altogether", "total", "all"]).allSatisfy(vocabulary.contains) else { return nil }
            if noun == head || (noun == "score" && table.label.lowercased() == "score") {
                guard table.isNumeric, !Words.has(#"\btake part\b|\bask"#, tail) else { return nil }
                var sum = Rational(0), parts: [Expr] = []
                for (row, n) in zip(table.rows, counts) { guard let part = row.value! * n, let next = sum + part else { return nil }; sum = next; parts.append(show(row.value!) * show(n)) }
                return PlainAnswer.number(sum, sum: .add(parts), lead + [Step("Multiply each value by its frequency and add", "\(PlainAnswer.written(counts[min(1, counts.count - 1)])) lots of \(table.rows[min(1, counts.count - 1)].name), and so on.")], form: form, text: text)
            }
            guard vocabulary.contains(noun), !["number", "value", "data", "score", "mark", "result"].contains(noun) else { return nil }
            return PlainAnswer.number(total, sum: .add(counts.map(show)), lead + [Step("Add up the frequencies", "This is how many there are altogether.")], form: form, text: text)
        }

        /// Which rows a condition picks, with its words taken out: "more than 2", "3 or fewer", "more than 20 but not more than 40", "red or blue".
        private func chosen(_ phrase: inout String, _ total: Rational) -> (fits: [Bool], isAll: Bool)? {
            var ledger = Ledger(phrase)
            _ = ledger.take(#"\b(?:who |that |which )?(?:is|was|are)? ?(?:chosen|picked|selected|taken) at random\b"#)
            let v = #"(\d+(?:\.\d+)?)(?![\d.])"#
            guard !ledger.has(#"\bnot\b(?! (?:more|less|fewer) than)|\bneither\b|\bnor\b"#) else { return nil }
            if !table.isNumeric, !table.isGrouped {
                // Names: "chose red", "red or blue".
                var fits = Array(repeating: false, count: table.rows.count)
                for (at, row) in table.rows.enumerated().sorted(by: { $0.element.name.count > $1.element.name.count }) {
                    if ledger.take("\\b\(NSRegularExpression.escapedPattern(for: row.name))s?\\b") != nil { fits[at] = true }
                }
                if fits.filter({ $0 }).count > 1 { guard ledger.take(#"\bor\b"#) != nil, !ledger.has(#"\band\b"#) else { return nil } }
                phrase = ledger.rest
                return fits.contains(true) && !ledger.has(#"\d"#) ? (fits, false) : nil
            }
            var tests: [(sign: String, value: Rational)] = [], isEither = false
            func add(_ sign: String, _ word: String) -> Bool { guard let value = Words.value(word) else { return false }; tests.append((sign, value)); return true }
            if table.isGrouped, let m = ledger.take("\\bbetween \(v)(?: [a-z]+)? and \(v)") { guard add(">≥", m[1]), add("<≤", m[2]) else { return nil } }
            while let m = ledger.take("\\b(?:not more than|no more than|at most|up to|a maximum of) \(v)") { guard add("≤", m[1]) else { return nil } }
            while let m = ledger.take("\\b(?:at least|no fewer than|not less than|no less than|not fewer than|a minimum of) \(v)") { guard add("≥", m[1]) else { return nil } }
            while let m = ledger.take("\\b(?:more than|greater than|over|above|longer than|older than|taller than|heavier than|higher than|further than|bigger than) \(v)") { guard add(">", m[1]) else { return nil } }
            while let m = ledger.take("\\b(?:less than|fewer than|under|below|shorter than|younger than|lighter than|lower than|smaller than) \(v)") { guard add("<", m[1]) else { return nil } }
            while let m = ledger.take("\(v)(?: [a-z]+)? or (?:more|over|above|longer|greater|older|heavier|taller)\\b") { guard add("≥", m[1]) else { return nil } }
            while let m = ledger.take("\(v)(?: [a-z]+)? or (?:less|fewer|under|below|younger|shorter|lighter)\\b") { guard add("≤", m[1]) else { return nil } }
            if tests.isEmpty, table.isNumeric {
                if ledger.take(#"\ban even (?:number|score)\b"#) != nil { return parity(ledger, &phrase) { $0.numerator % 2 == 0 } }
                if ledger.take(#"\ban odd (?:number|score)\b"#) != nil { return parity(ledger, &phrase) { $0.numerator % 2 != 0 } }
                while let m = ledger.take("(?:\\b(?:exactly|only|just) )?(?<![\\w.])\(v)") { guard add("=", m[1]) else { return nil } }
                if tests.isEmpty, ledger.take("\\b(?:no|not any|zero)\\b(?= [a-z])") != nil { tests.append(("=", Rational(0))) }
                if tests.count > 1 { guard ledger.take(#"\bor\b"#) != nil else { return nil }; isEither = true }
            }
            _ = ledger.take(#"\bbut\b"#)
            guard !tests.isEmpty, tests.count <= 2 || isEither, !ledger.has(#"\d|\bor\b"#) else { return nil }
            if !isEither, tests.count == 2 { guard tests[0].sign != tests[1].sign, tests.contains(where: { $0.sign.contains(">") || $0.sign.contains("≥") }), tests.contains(where: { $0.sign.contains("<") || $0.sign.contains("≤") }) else { return nil } }
            var fits: [Bool] = []
            for row in table.rows {
                var results: [Bool] = []
                for test in tests { guard let one = holds(row, test.sign, test.value) else { return nil }; results.append(one) }
                fits.append(isEither ? results.contains(true) : results.allSatisfy { $0 })
            }
            // (A value that isn't in the table at all isn't being asked for.)
            if table.isNumeric, tests.contains(where: { test in test.sign == "=" && !table.rows.contains { $0.value == test.value } }) { return nil }
            phrase = ledger.rest
            return fits.contains(true) ? (fits, false) : nil
        }

        private func parity(_ ledger: Ledger, _ phrase: inout String, _ test: (Rational) -> Bool) -> (fits: [Bool], isAll: Bool)? {
            guard !ledger.has(#"\d"#), table.rows.allSatisfy({ $0.value?.isInteger == true }) else { return nil }
            phrase = ledger.rest
            return (table.rows.map { test($0.value!) }, false)
        }

        /// Whether everything in a row passes; nil where only some of a class would.
        private func holds(_ row: TableRows.Row, _ sign: String, _ value: Rational) -> Bool? {
            if let own = row.value {
                switch sign {
                case ">": return value < own
                case "≥": return value <= own
                case "<": return own < value
                case "≤": return own <= value
                case "=": return own == value
                default: return nil
                }
            }
            guard let high = row.high else { return nil }
            let low = row.low
            switch sign {
            case ">": if let low, value < low || (low == value && !row.hasLow) { return true }; return high <= value ? false : nil
            case "≥": if let low, value <= low { return true }; return high < value || (high == value && !row.hasHigh) ? false : nil
            case "<": if high < value || (high == value && !row.hasHigh) { return true }; return low.map { value <= $0 } == true ? false : nil
            case "≤": if high <= value { return true }; return low.map { value < $0 || (value == $0 && !row.hasLow) } == true ? false : nil
            // (Between two of the classes' own ends it makes no difference which side the ends go.)
            case ">≥": if let low, value <= low { return true }; return high <= value ? false : nil
            case "<≤": if high <= value { return true }; return low.map { value <= $0 } == true ? false : nil
            default: return nil
            }
        }
    }
}

/// A table of probabilities, told as the sentences that say the same, for ChanceRules to answer.
enum ToldTables {
    static func answer(_ table: TableRows, _ rest: PlainQuestion) -> Problem? {
        var table = table
        guard table.isNumeric || !table.isGrouped, table.total == nil || table.total == Rational(1) else { return nil }
        let names = table.rows.map { $0.value == nil ? $0.name.lowercased() : $0.name }
        var sentences = DataLists.sentences(rest.text)
        // What the table is of says nothing more.
        sentences.removeAll { Words.has(#"\btables?\b.*\b(?:shows?|gives?|contains?)\b|\bshown? in the table\b"#, $0) && !$0.contains(where: \.isNumber) && !Words.has(DataLists.asking, $0) }
        // "There are only red, blue and green counters in a bag."
        sentences.removeAll { sentence in !sentence.contains(where: \.isNumber) && !Words.has(DataLists.asking, sentence) && names.allSatisfy { Words.has("\\b\(NSRegularExpression.escapedPattern(for: $0))\\b", sentence) } }
        guard let ask = sentences.last, !sentences.dropLast().contains(where: { Words.has(#"\btable\b"#, $0) }) else { return nil }
        // An empty cell that lost its place is the one that's asked for, or it isn't known which it is.
        let link = "\\bthe probability of ([a-z0-9]+) is (?:the same as|equal to|twice|double|half|\\d+(?:/\\d+)? times) the probability of ([a-z0-9]+)\\b"
        for at in sentences.indices { sentences[at] = ChanceRules.compared(sentences[at]) }
        if table.isLoose, table.rows.filter({ $0.cell == .blank }).count == 2 {
            // The two that are compared with each other are the two that aren't given.
            guard let m = sentences.compactMap({ Words.groups(link, in: $0) }).only, let a = names.firstIndex(of: m[1].lowercased()), let b = names.firstIndex(of: m[2].lowercased()), a != b else { return nil }
            var cells = table.rows.dropLast(2).map(\.cell)
            for at in [a, b].sorted() { cells.insert(.blank, at: min(at, cells.count)) }
            for at in cells.indices { table.rows[at].cell = cells[at] }
            guard table.rows[a].cell == .blank, table.rows[b].cell == .blank else { return nil }
        } else if table.isLoose {
            let named = names.indices.filter { Words.has("\\b\(NSRegularExpression.escapedPattern(for: names[$0]))\\b", ask) }
            guard named.count == 1, sentences.count == 1 || sentences.dropLast().allSatisfy({ !$0.contains(where: \.isNumber) }), Words.has(#"^(?:work out|find|calculate) the probability (?:of|that)\b"#, ask), !Words.has(#"\bnot\b|\bor\b|\btwice\b|\bboth\b"#, ask) else { return nil }
            var cells = table.rows.dropLast().map(\.cell)
            cells.insert(.blank, at: named[0])
            for at in cells.indices { table.rows[at].cell = cells[at] }
        }
        var known = Rational(0), told: [String] = []
        for row in table.rows { if let n = row.number { guard n.numerator >= 0, n <= Rational(1), let next = known + n else { return nil }; known = next } }
        let open = table.rows.indices.filter { table.rows[$0].number == nil }
        guard open.isEmpty ? known == Rational(1) : known < Rational(1) else { return nil }
        // (Written as a fraction where it is one, so it stays one.)
        func say(_ value: Rational) -> String { value.isInteger ? "\(value.numerator)" : (rest.text.contains("/") || PlainAnswer.written(value).count > 7 ? "\(value.numerator)/\(value.denominator)" : PlainAnswer.written(value).replacingOccurrences(of: "\u{202F}", with: "")) }
        if Words.has(#"^(?:work out|find|calculate|what is|determine) (?:the )?(?:value of )?[a-z]$"#, ask) {
            let values = table.rows.map { row -> String in
                switch row.cell {
                case .number(let n): return say(n)
                case .letter(let k, let name): return (k == Rational(1) ? "" : say(k)) + name
                case .blank: return "?"
                }
            }
            guard !values.contains("?") else { return nil }
            told = ["The probabilities of landing on \(names.dropLast().joined(separator: ", ")) and \(names.last!) are \(values.dropLast().joined(separator: ", ")) and \(values.last!)"]
            sentences = [ask]
        } else {
            told = ["It can only be \(names.dropLast().joined(separator: ", ")) or \(names.last!)"]
            for (row, name) in zip(table.rows, names) { if let n = row.number { told.append("The probability of \(name) is \(say(n))") } }
            if open.count == 2, open.allSatisfy({ table.rows[$0].cell == .blank }) {
                guard let m = sentences.compactMap({ Words.groups(link, in: $0) }).only, Set([m[1].lowercased(), m[2].lowercased()]) == Set(open.map { names[$0] }) else { return nil }
            } else if open.count == 2 {
                guard case .letter(let a, let x) = table.rows[open[0]].cell, case .letter(let b, let y) = table.rows[open[1]].cell, x == y, let times = a / b else { return nil }
                if times == Rational(1) { told.append("The probability of \(names[open[0]]) is the same as the probability of \(names[open[1]])") }
                else if times.isInteger { told.append("The probability of \(names[open[0]]) is \(times.numerator) times the probability of \(names[open[1]])") }
                else if times.numerator == 1 { told.append("The probability of \(names[open[1]]) is \(times.denominator) times the probability of \(names[open[0]])") } else { return nil }
            } else if open.count > 2 { return nil }
        }
        var question = rest
        question.text = (told + sentences).joined(separator: ". ")
        return ChanceRules.told(question)
    }
}
