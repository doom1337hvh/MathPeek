import Foundation

/// Two groups that overlap, told in words or as lists of members: "In a class of 30 students, 18 study French, 15 study Spanish and 7 study both", "ξ = {1, 2, …},
/// A = {2, 4, 6}". What's told goes in as sizes of the Venn diagram's parts, and what's asked is only given where they settle it.
enum VennSets {
    static func problem(_ input: String) -> Problem? {
        guard input.contains(where: \.isNumber), let question = PlainQuestion.read(input) else { return nil }
        var found: Problem?
        if question.text.contains("{") { found = lists(question) } else if Words.has(#"\bboth\b|\bneither\b|\beither\b|\bonly\b|\bVenn\b"#, question.text) { found = groups(question) }
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    // MARK: Lists of members

    /// The members a set is told by: "{1, 2, 3}", "{even numbers}", "{x: x is a multiple of 3}".
    private static func lists(_ question: PlainQuestion) -> Problem? {
        var text = question.text
        for (from, to) in [("⋂", "∩"), ("⋃", "∪"), ("ʹ", "'"), ("`", "'"), ("ε", "ξ"), ("Ɛ", "ξ"), ("ℰ", "ξ"), ("ℇ", "ξ"), ("Ω", "ξ")] { text = text.replacingOccurrences(of: from, with: to) }
        // (An E in front of a list that others take from is the universal set, as it's often copied.)
        var ledger = Ledger(text)
        var sets: [(name: String, members: [String])] = [], all: [String]?
        while let m = ledger.take(#"(?<![\w'])([A-Zξ]) ?= ?\{([^{}]*)\}"#, exact: true) {
            let inside = m[2].trimmingCharacters(in: .whitespaces)
            var members: [String]
            if let run = Words.groups(#"^(?:(?:whole numbers|integers|numbers) from (\d+) to (\d+)|(\d+), ?(\d+), ?(?:(\d+), ?)?(?:\.{3}|…), ?(\d+))(?: inclusive)?$"#, in: inside) {
                let a = Int(run[1].isEmpty ? run[3] : run[1]) ?? 0, b = Int(run[1].isEmpty ? run[6] : run[2]) ?? 0, step = run[4].isEmpty ? 1 : (Int(run[4]) ?? 0) - a
                guard step > 0, b > a, (b - a) / step <= 60, (b - a) % step == 0, run[5].isEmpty || Int(run[5]) == a + 2 * step else { return nil }
                members = stride(from: a, through: b, by: step).map(String.init)
            } else if let run = Self.bounded(inside, m[1] == "ξ" ? nil : all) { members = run
            } else if let all, Words.has(#"^(?:x ?: ?x is )?(?:an? )?[a-z][a-z ]*(?:\d+)?(?: [a-z ]*\d*)?$"#, inside), all.allSatisfy({ Int($0) != nil }) {
                // "{multiples of 3}" of those there are.
                let numbers = all.compactMap(Int.init)
                guard let event = NumberEvents.read(inside.replacingOccurrences(of: #"^x ?: ?x is "#, with: "", options: .regularExpression), among: numbers) else { return nil }
                members = numbers.filter(event.holds).map(String.init)
            } else {
                members = inside.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                guard members.allSatisfy({ $0.range(of: #"^(?:-?\d+(?:\.\d+)?|[A-Za-z]+)$"#, options: .regularExpression) != nil }) else { return nil }
            }
            guard Set(members).count == members.count else { return nil }
            if m[1] == "ξ" { guard all == nil else { return nil }; all = members } else { guard !sets.contains(where: { $0.name == m[1] }) else { return nil }; sets.append((m[1], members)) }
        }
        guard !ledger.rest.contains("{"), (1...3).contains(sets.count) else { return nil }
        if let all { guard sets.allSatisfy({ Set($0.members).isSubset(of: all) }) else { return nil } }
        let letters = sets.map(\.name).sorted(), byName = Dictionary(uniqueKeysWithValues: sets.map { ($0.name, Set($0.members)) })
        let expr = #"((?:\(|[A-Zξ])(?:[A-Z∩∪'()ξ ]|\band\b|\bor\b)*?)"#
        enum Want { case members, count, chance }
        var want = Want.members, asked = "", given: String?
        let command = #"(?:list|write down|write|find|work out|what are|give|state|calculate|what is)"#
        if let m = ledger.take("\\b\(Self.capital(command)) (?:the )?probability that (?:the |this |his |her )?(?:number|letter|member|element|it)(?: chosen)? is (?:a member of|an element of|in|in the set) (?:the set )?\(expr)(?=[.?]|$| given)", exact: true) { want = .chance; asked = m[1] }
        else if let m = ledger.take("\\b\(Self.capital(command)) (?:the )?(?:value of )?n ?\\(\(expr)\\)(?=[.?]|$)", exact: true) { want = .count; asked = m[1] }
        else if let m = ledger.take("\\b(?:How many|how many) (?:members|elements|numbers) (?:are there )?(?:are )?(?:in|does) (?:the set )?\(expr)(?: have)?(?=[.?]|$)", exact: true) { want = .count; asked = m[1] }
        else if let m = ledger.take("\\b\(Self.capital(command)) P ?\\(\(expr)\\)(?=[.?]|$)", exact: true) { want = .chance; asked = m[1] }
        else if let m = ledger.take("\\b\(Self.capital(command)) (?:down )?(?:all )?(?:the )?(?:numbers|members|elements|members or elements|letters|items|set) ?(?:that are |which are )?(?:in|of|that are in)? ?(?:the )?(?:set )?\(expr)(?=[.?]|$)", exact: true) { asked = m[1] }
        else if let m = ledger.take("\\b\(Self.capital(command)) (?:the set )?\(expr)(?=[.?]|$)", exact: true) { asked = m[1] } else { return nil }
        if want == .chance {
            // Picked from everything there is, or from one of the sets.
            if let m = ledger.take("\\b(?:A|a|One|one) (?:number|letter|member|element) is (?:chosen|picked|selected|taken) (?:at random )?from (?:the )?(?:set |universal set,? ?)?([A-Zξ])(?: at random)?(?=[.,?]|$)", exact: true) { given = m[1] }
            else if ledger.take(#"\b(?:A|a|One|one) (?:number|letter|member|element) (?:from the universal set )?is (?:chosen|picked|selected|taken) at random(?: from the universal set,?(?: ξ)?)?(?=[.,?]|$)"#, exact: true) == nil, !asked.isEmpty, !text.contains("P(") { return nil }
        }
        guard ledger.isSpent(["set", "sets", "universal", "numbers", "whole", "two"]) else { return nil }
        // The members of what's asked, in the order they come.
        let base = all ?? Array(NSOrderedSet(array: sets.flatMap(\.members)).array as? [String] ?? [])
        guard let parts = SetWords.read(asked, letters: letters) else { return nil }
        func part(_ member: String) -> Int { letters.indices.reduce(0) { byName[letters[$1]]!.contains(member) ? $0 | (1 << $1) : $0 } }
        // (What's outside the sets isn't known without the universal set.)
        guard all != nil || !parts.contains(0) else { return nil }
        let order = base.allSatisfy { Double($0) != nil } ? base.sorted { Double($0)! < Double($1)! } : base.sorted()
        let members = order.filter { parts.contains(part($0)) }
        let name = asked.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"\band\b"#, with: "∩", options: .regularExpression).replacingOccurrences(of: #"\bor\b"#, with: "∪", options: .regularExpression)
        let why = asked.contains("∩") && !asked.contains("∪") && !asked.contains("'") ? "∩ means in both sets." : asked.contains("∪") && !asked.contains("∩") && !asked.contains("'") ? "∪ means in either set or both. Each member is only listed once." : asked.contains("'") ? "The dash means everything that isn't in the set." : "Take the members that fit."
        let list = Step("Find the members of \(name)", why, [MathLine(.symbol(name), .symbol(members.isEmpty ? "{ }" : "{\(members.joined(separator: ", "))}"))])
        switch want {
        case .members: return PlainAnswer.words(question.text, members.isEmpty ? "No members (the empty set)" : members.joined(separator: ", "), [Step(list.title, list.explanation)])
        case .count: return PlainAnswer.number(Rational(members.count), sum: .integer(members.count), [list, Step("Count them", "Count each member of the set once.")], form: question.form, text: question.text)
        case .chance:
            var among = order
            if let given, given != "ξ" { guard let one = byName[given] else { return nil }; among = order.filter(one.contains) } else { guard all != nil else { return nil } }
            let fits = among.filter { parts.contains(part($0)) }
            guard !among.isEmpty, let chance = Rational.make(fits.count, among.count) else { return nil }
            return PlainAnswer.chance(chance, sum: PlainAnswer.fraction(fits.count, among.count), [list, Step("Put them over how many there are", "\(fits.count) of the \(among.count) fit.").hinted(nil, "Count the ones that fit, then count everything it could be.")], form: question.form, text: question.text)
        }
    }

    /// The whole numbers a set-builder's conditions leave: "x: x is an integer, 1 ≤ x ≤ 12", or some of those there are, "x: 3 < x < 8".
    private static func bounded(_ inside: String, _ all: [String]?) -> [String]? {
        guard let m = Words.groups(#"^(?:(integers|whole numbers) )?([a-z]) ?(?::|\|) ?(.+)$"#, in: inside, exact: true) else { return nil }
        let x = m[2]
        var isWhole = !m[1].isEmpty || all != nil, numbers = all?.compactMap { Int($0) }, isBound = false
        guard numbers?.count == all?.count else { return nil }
        for condition in m[3].replacingOccurrences(of: " and ", with: ", ").split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if Words.has("^\(x) is an? (?:positive )?(?:integer|whole number)$", condition) { isWhole = true; continue }
            if let b = Words.groups("^(-?\\d+) ?([<≤]) ?\(x) ?([<≤]) ?(-?\\d+)$", in: condition), !isBound, let low = Int(b[1]), let high = Int(b[4]) {
                let from = b[2] == "<" ? low + 1 : low, to = b[3] == "<" ? high - 1 : high
                guard from <= to, to - from <= 60 else { return nil }
                numbers = numbers.map { $0.filter { $0 >= from && $0 <= to } } ?? Array(from...to); isBound = true; continue
            }
            if let b = Words.groups("^\(x) ?([<≤>≥]) ?(-?\\d+)$", in: condition), !isBound, let end = Int(b[2]), let there = numbers {
                numbers = there.filter { b[1] == "<" ? $0 < end : b[1] == "≤" ? $0 <= end : b[1] == ">" ? $0 > end : $0 >= end }; isBound = true; continue
            }
            return nil
        }
        guard isWhole, isBound, let numbers else { return nil }
        return numbers.map(String.init)
    }

    /// A command at a sentence's start or inside it.
    private static func capital(_ command: String) -> String { "(?i:\(command))" }

    // MARK: Two groups in words

    /// Verbs that put someone in a group.
    private static let verbs = #"(?:study|studies|studied|like|likes|liked|play|plays|played|own|owns|owned|have|has|had|speak|speaks|take|takes|took|do|does|did|watch|watches|watched|read|reads|bought|buy|buys|chose|visited|visit|went to|go to|ate|eat|drink|drank|can|passed|passes|use|used|wear|wears|are in|are|is in|is|were|want|wanted|ordered|order|learn|learns|enjoy|enjoys|choose)"#

    private static func groups(_ question: PlainQuestion) -> Problem? {
        let text = Words.numbered(Words.grouped(question.text)).replacingOccurrences(of: #" in Year \d+\b"#, with: "", options: .regularExpression)
        guard !Words.has(#"\btable\b|\bratio\b|%|\btwice\b|\btimes\b|\bcounters?\b|\bballs?\b|\bdice\b|\bspinner\b|\bper cent\b|\baverage\b|\bmean\b|\bthree\b.*\ball\b|\ball 3\b|£|\bno longer\b"#, text) else { return nil }
        let sentences = DataLists.sentences(text)
        guard var ask = sentences.last, sentences.count <= 7, sentences.dropLast().allSatisfy({ !Words.has(DataLists.asking, $0) }) else { return nil }
        // The clauses that carry a number each.
        var regions = VennRegions(sets: 2), names: [Set<String>] = [], shown: [String] = [], whole: Int?, letter: String?, told: [Set<Int>: Rational] = [:], neutral = Set<String>()
        let a = VennRegions.inside(0, of: 2), b = VennRegions.inside(1, of: 2), all = Set(0..<4), both = a.intersection(b), none = all.subtracting(a.union(b))
        func set(_ words: Set<String>, _ phrase: String) -> Int? {
            if let at = names.firstIndex(where: { !$0.isDisjoint(with: words) }) { return names.indices.filter { !names[$0].isDisjoint(with: words) }.count == 1 ? at : nil }
            guard names.count < 2, !words.isEmpty else { return nil }
            names.append(words); shown.append(phrase); return names.count - 1
        }
        /// A size, as a number or as so many x.
        func size(_ word: String) -> (Rational, Rational)? {
            if let n = Words.value(word) { return (n, Rational(0)) }
            guard let m = Words.groups(#"^(\d*)([a-z])$"#, in: word, exact: true), letter == nil || letter == m[2] else { return nil }
            letter = m[2]; return (Rational(0), m[1].isEmpty ? Rational(1) : Words.value(m[1])!)
        }
        var letters: [(Set<Int>, Rational)] = [], ready: [(Set<Int>, Rational, String)] = []
        func tell(_ part: Set<Int>, _ word: String) -> Bool {
            guard let (n, x) = size(word) else { return false }
            if x.isZero { guard told[part] == nil || told[part] == n else { return false }; told[part] = n; ready.append((part, n, word)); regions.tell(part, is: n) } else { letters.append((part, x)) }
            return true
        }
        let n = #"(\d+|\d*x|\d*n)"#
        for sentence in sentences.dropLast() {
            var s = sentence.replacingOccurrences(of: #"^(?:the|a|this) Venn diagram (?:shows|gives) [^\d]*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            if s.isEmpty || Words.has(#"^(?:one|a|an) [^\d]* (?:is|are) (?:chosen|picked|selected) at random$"#, s) { continue }
            // "In a class of 30 students", "There are 80 people at a club", "50 people were asked if they like tea or coffee", "There are 30 people in total"
            for pattern in [#"^(?:in|of|from|at) (?:a|the|an) (?:class|group|year|school|survey|club|team|sample|party|office) of (\d+) (?:[a-z]+ )?([a-z]+)\b,?"#, #"^(?:there are|there were) (\d+) (?:[a-z]+ (?!in\b|at\b|on\b))?([a-z]+)\b(?: (?:in|at|on) (?:a|the) [a-z]+(?: [a-z]+)?)?(?: (?:altogether|in total))?(?:,| and)?"#,
                            #"^(\d+) ([a-z]+) (?:were|are) (?:asked|surveyed|questioned|on|in|at)\b[^\d]*$"#, #"^(?:[A-Z][a-z]+|a [a-z]+|he|she) (?:asked|asks|surveyed|surveys) (\d+) ([a-z]+)\b[^\d]*$"#, #"^(?:a|the) (?:class|group|club|school) (?:has|contains) (\d+) ([a-z]+)\b,?"#,
                            #"^(?:of|out of) (?:the |these )?(\d+) ([a-z]+)\b,?"#, #"^(?:in|of|from|at) (?:a|the|an) (?:class|group|year|survey|club|team|sample) of (\d+)()(?=,)"#] {
                guard let m = Words.groups(pattern, in: s), let total = Int(m[1]) else { continue }
                guard whole == nil || whole == total else { return nil }
                whole = total; if !m[2].isEmpty { neutral.insert(Words.stem(m[2])) }
                s = s.replacingOccurrences(of: m[0], with: "").trimmingCharacters(in: CharacterSet(charactersIn: " ,")); break
            }
            if s.isEmpty || (!s.contains(where: \.isNumber) && letter == nil && !Words.has(#"\b[xn]\b"#, s) && !Words.has(#"\b(?:every|each|all|no|none|nobody|not|must|at least|exactly|only|both)\b"#, s)) { continue }
            // "In a Venn diagram, the number of people in A only is x, in both is 6, in B only is 2x and in neither is 3."
            if Words.has(#"\bnumber of [a-z]+ (?:in|who)\b"#, s) {
                s = s.replacingOccurrences(of: #"^(?:in (?:a|the) Venn diagram,? )?the number of [a-z]+ "#, with: "", options: [.regularExpression, .caseInsensitive])
                for clause in s.replacingOccurrences(of: #",? and (?=in\b|who\b)"#, with: ", ", options: .regularExpression).components(separatedBy: ", ") {
                    guard let m = Words.groups("^(?:in|who) (?:set )?(.+?) (?:is|=) \(n)$", in: clause) else { return nil }
                    let phrase = m[1].lowercased()
                    if phrase.hasPrefix("both") { guard tell(both, m[2]) else { return nil } } else if phrase.hasPrefix("neither") { guard tell(none, m[2]) else { return nil } }
                    else {
                        let isOnly = Words.has(#"\bonly\b"#, phrase), word = phrase.replacingOccurrences(of: #"\b(?:only|set)\b"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                        guard word.split(separator: " ").count == 1, let at = set([word], word.uppercased()) else { return nil }
                        let own = at == 0 ? a : b, other = at == 0 ? b : a
                        guard tell(isOnly ? own.subtracting(other) : own, m[2]) else { return nil }
                    }
                }
                continue
            }
            // "18 study French, 15 study Spanish and 7 study both"
            let clauses = s.replacingOccurrences(of: "(?:, and | and |, but | but |, |; | while )(?=\(n) (?!and\\b|or\\b))", with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}")
            for clause in clauses {
                guard let m = Words.groups("^(?:the other |the |only )?\(n) (?:of (?:them|these|the [a-z]+) |[a-z]+ (?=\(verbs)\\b)|(?:people|students|children|pupils|members|adults|customers) )?(?:who )?(?:said (?:that )?they )?(do not \(verbs)|don't \(verbs)|\(verbs))\\b ?(.*)$", in: clause) else { return nil }
                let isNot = Words.has(#"^(?:do not|don't)\b"#, m[2]), verb = Words.stem(m[2].split(separator: " ").last.map(String.init) ?? "")
                neutral.insert(verb)
                let object = m[3].trimmingCharacters(in: .whitespaces), lower = object.lowercased()
                if clause.lowercased().hasPrefix("only ") { return nil }
                if Words.has(#"^(?:both\b|both of)"#, lower) { guard !isNot, only(lower, dropping: "both", names, &neutral), tell(both, m[1]) else { return nil }; continue }
                if Words.has(#"^(?:neither\b|either\b|none\b)"#, lower) {
                    guard Words.has(#"^either\b"#, lower) == isNot, only(lower, dropping: "neither|either|none", names, &neutral), tell(none, m[1]) else { return nil }; continue
                }
                guard !isNot, !Words.has(#"\bor\b|\bboth\b|\bneither\b|\bat least\b|\bexactly\b"#, lower) else { return nil }
                // "study French but not Spanish", "study French only", "only study French"
                if let but = Words.groups(#"^(.+?) but (?:not|do not [a-z]+|don't [a-z]+) (.+)$"#, in: lower) {
                    guard let x = set(Set(Words.stems(but[1])), but[1]), let y = set(Set(Words.stems(but[2])), but[2]), x != y, tell(x == 0 ? a.subtracting(b) : b.subtracting(a), m[1]) else { return nil }; continue
                }
                if let and = Words.groups(#"^(.+?) and (.+)$"#, in: lower) {
                    guard names.count == 2, let x = set(Set(Words.stems(and[1])), ""), let y = set(Set(Words.stems(and[2])), ""), x != y, tell(both, m[1]) else { return nil }; continue
                }
                let isOnly = Words.has(#"\bonly\b"#, lower), what = Set(Words.stems(lower, dropping: ["only", "just", "a"]))
                guard !what.isEmpty, what.count <= 3, !what.contains(where: { $0.first!.isNumber }), let at = set(what, object.replacingOccurrences(of: #"\b(?:only|just) ?|^(?:a|an|the) "#, with: "", options: .regularExpression)) else { return nil }
                guard tell(isOnly ? (at == 0 ? a.subtracting(b) : b.subtracting(a)) : (at == 0 ? a : b), m[1]) else { return nil }
            }
        }
        // "There are 30 people in total" may come with what's asked.
        guard names.count == 2, names[0].isDisjoint(with: names[1]) else { return nil }
        if let whole { regions.tell(all, is: Rational(whole)); told[all] = Rational(whole) }
        let limit = whole.map { Rational($0) } ?? Rational(1_000_000)
        if let letter {
            return unknown(letter, letters, told, whole, ask, regions, question)
        }
        guard regions.isPossible(whole: limit), told.count >= 2 else { return nil }
        for part in 0..<4 { if let size = regions.size([part]), !size.isInteger { return nil } }

        // What's asked for.
        var phrase = ask, given: Set<Int>?, isChance = false, isShare = false
        func who(_ words: String) -> Set<Int>? { read(words, names, neutral, a: a, b: b) }
        let person = #"(?:student|person|child|pupil|member|adult|customer|one)"#
        if let g = Words.groups(#"^given that (.+?), (.+)$"#, in: ask) { guard let some = who(g[1]) else { return nil }; given = some; ask = g[2]; phrase = ask }
        if let m = Words.groups("^(?:(?:if |when )?(?:one|an?) (?:of the )?(?:\(person)|students|people|children|pupils|members|adults|customers)(?: (?:who|that) (.+?))? is (?:chosen|picked|selected) at random,? (?:and )?)?(?:work out|find|calculate|what is|write down) the probability that (.+)$", in: ask) {
            isChance = true; phrase = m[2]
            if !m[1].isEmpty { guard given == nil, let some = who(m[1]) else { return nil }; given = some }
            else if let said = sentences.dropLast().last, let g = Words.groups("^(?:one|an?) (?:of the )?(?:[a-z]+)(?: (?:who|that) (.+?))? is (?:chosen|picked|selected) at random$", in: said) { if !g[1].isEmpty { guard given == nil, let some = who(g[1]) else { return nil }; given = some } }
            else if given == nil, !Words.has(#"\bat random\b"#, phrase) { return nil }
            if let g = Words.groups(#"^(.+?),? given that (.+)$"#, in: phrase) { guard given == nil, let some = who(g[2]) else { return nil }; given = some; phrase = g[1] }
            phrase = phrase.replacingOccurrences(of: #"\b(?:chosen|picked|selected) at random\b"#, with: "", options: .regularExpression)
        } else if let m = Words.groups(#"^(?:given that (.+?), )?(?:what|work out the|find the|calculate the) (?:percentage|fraction|proportion) of (?:the |these )?([a-z]+) (.+)$"#, in: ask) {
            guard m[1].isEmpty else { return nil }
            isShare = true; phrase = m[3]
        } else if let m = Words.groups(#"^(?:(?:work out|find|calculate) )?how many (?:of (?:the|these|them) )?(?:[a-z]+ )?(.+)$"#, in: ask) ?? Words.groups(#"^(?:work out|find|calculate) the (?:total )?number of ([a-z]+ (?:who|that) .+|[a-z]+ .+)$"#, in: ask) { phrase = m[1] } else { return nil }
        guard let wanted = who(phrase) else { return nil }
        func name(_ part: Set<Int>) -> String {
            let (x, y) = (shown[0], shown[1])
            switch part {
            case a: return x
            case b: return y
            case both: return "both"
            case none: return "neither"
            case a.union(b): return "\(x) or \(y) or both"
            case a.subtracting(b): return "\(x) only"
            case b.subtracting(a): return "\(y) only"
            case all: return "everyone"
            default: return "those that fit"
            }
        }
        /// How a part's size comes from what's told, as it's filled in on the diagram.
        func how(_ part: Set<Int>) -> (Rational, Expr, [Step])? {
            guard let value = regions.size(part), value.numerator >= 0 else { return nil }
            if let n = told[part] { return (n, PlainAnswer.decimal(n), []) }
            let show = PlainAnswer.decimal
            if part == both, let x = told[a], let y = told[b], let either = regions.size(a.union(b)) {
                var steps: [Step] = []
                if told[a.union(b)] == nil, let some = told[none], let whole { steps.append(Step("Find how many are in at least one", "Take away the ones in neither.", [MathLine(.integer(whole) - show(some), show(either))])) }
                return (value, .add([show(x), show(y), .multiply([.minusOne, show(either)])]), steps + [Step(steps.isEmpty ? "Add them, then take away the ones in either" : "Add the two groups and take that away", "Adding \(shown[0]) and \(shown[1]) counts the ones in both twice, so the extra is how many are in both.")])
            }
            for (one, other) in [(a, b), (b, a)] where part == one.subtracting(other) {
                if let x = told[one], let middle = how(both) { return (value, show(x) - show(middle.0), middle.2.isEmpty ? [Step("Take away the ones in both", "The rest of \(name(one)) isn't in \(name(other)).")] : middle.2.dropLast() + [Step(middle.2.last!.title, middle.2.last!.explanation, [MathLine(middle.1, show(middle.0))]), Step("Take away the ones in both", "The rest of \(name(one)) isn't in \(name(other)).")]) }
            }
            if part == a.union(b), let x = told[a], let y = told[b], let middle = told[both] { return (value, .add([show(x), show(y), .multiply([.minusOne, show(middle)])]), [Step("Add the two groups and take away the ones in both", "They were counted twice.")]) }
            if part == none, let whole, let either = how(a.union(b)) { return (value, .integer(whole) - show(either.0), either.2.map { Step($0.title, $0.explanation, $0.lines.isEmpty ? [MathLine(either.1, show(either.0))] : $0.lines) } + [Step("Take it from everyone", "The rest are in neither.")]) }
            // Otherwise the diagram's parts, one by one.
            let lines = [1, 3, 2, 0].compactMap { one in regions.size([one]).map { MathLine(.symbol(name([one])), show($0)) } }
            guard lines.count >= part.count else { return nil }
            let pieces = part.sorted().compactMap { regions.size([$0]) }
            return (value, pieces.count > 1 && pieces.count == part.count ? .add(pieces.map(show)) : show(value), [Step("Fill in the Venn diagram", "Start with the ones in both, then take them away from each group.", lines)])
        }
        if isChance || isShare {
            let base = given ?? all, top = wanted.intersection(base)
            guard let below = how(base), below.0.numerator > 0, let above = how(top), let chance = above.0 / below.0 else { return nil }
            var steps: [Step] = []
            for (part, one) in [(top, above), (base, below)] where !one.2.isEmpty { steps += one.2.dropLast(); let last = one.2.last!; steps.append(Step(last.title, last.explanation, last.lines.isEmpty ? [MathLine(one.1, PlainAnswer.decimal(one.0))] : last.lines)); _ = part }
            var form = question.form
            if isShare, Words.has(#"\bpercentage\b"#, ask) { form.asPercentage = true }
            return PlainAnswer.chance(chance, sum: PlainAnswer.fraction(above.0.numerator, below.0.numerator), steps + [Step("Put them over how many it's chosen from", given == nil ? "It could be any of the \(below.0.numerator)." : "It's one of the \(below.0.numerator) in \(name(base)).")], form: form, text: question.text)
        }
        guard let (value, sum, steps) = how(wanted), !steps.isEmpty || told[wanted] != nil else { return nil }
        return PlainAnswer.number(value, sum: sum, steps, form: question.form, text: question.text)
    }

    /// Whether "both languages" or "neither sport" names nothing new.
    private static func only(_ phrase: String, dropping: String, _ names: [Set<String>], _ neutral: inout Set<String>) -> Bool {
        let rest = phrase.replacingOccurrences(of: "\\b(?:\(dropping)|of these|of them|of the)\\b", with: " ", options: .regularExpression)
        let words = Set(Words.stems(rest)).subtracting(["or", "nor"])
        let named = names.filter { !$0.isDisjoint(with: words) }.count, left = names.reduce(words) { $0.subtracting($1) }
        // "Both", "both tea and coffee", "neither sport"
        guard named == 0 || named == 2, left.count <= 1 else { return false }
        neutral.formUnion(left); return true
    }

    /// Who a phrase means, as parts of the diagram: "studies French but not Spanish", "study neither", "only tea".
    private static func read(_ given: String, _ names: [Set<String>], _ neutral: Set<String>, a: Set<Int>, b: Set<Int>) -> Set<Int>? {
        let all = Set(0..<4), phrase = given.lowercased().replacingOccurrences(of: #"\b(?:doesn't|don't|didn't|isn't|aren't)\b"#, with: "do not", options: .regularExpression)
        let words = Set(Words.stems(phrase)), generic = neutral.union(["student", "person", "child", "pupil", "member", "adult", "custom", "customer", "who", "also", "sport", "language", "subject", "drink", "pet", "one", "altogether", "group", "them", "say", "said", "ask"].map(Words.stem)).union(Words.stems("study likes plays owns has speaks takes does watches reads buys chooses visits uses in"))
        let logic: Set<String> = Set(["not", "both", "neither", "either", "only", "but", "or", "nor", "exactly", "just", "at", "least", "none"].map(Words.stem))
        let x = !names[0].isDisjoint(with: words), y = !names[1].isDisjoint(with: words)
        guard names.reduce(words, { $0.subtracting($1) }).subtracting(generic).subtracting(logic).isEmpty else { return nil }
        func has(_ pattern: String) -> Bool { Words.has(pattern, phrase) }
        let two = x == y
        if has(#"\bneither\b|\bnone\b|\bnot \w+ either\b|\bnot either\b"#) { return two && !has(#"\bonly\b|\bbut\b|\bboth\b"#) ? all.subtracting(a.union(b)) : nil }
        if has(#"\b(?:exactly|only|just) (?:one|1)\b"#) { return two ? a.symmetricDifference(b) : nil }
        if has(#"\bat least (?:one|1)\b|\beither\b"#) { return two && !has(#"\bnot\b|\bbut\b"#) ? a.union(b) : nil }
        // "Do not have a dog or a cat"
        if x, y, has(#"^(?:do )?not .+ or .+$"#), !has(#"\bbut\b|\band\b|\bonly\b"#) { return all.subtracting(a.union(b)) }
        if has(#"\bboth\b"#) { return two && !has(#"\bnot\b|\bbut\b|\bonly\b"#) ? a.intersection(b) : nil }
        if x, y {
            if let m = Words.groups(#"^(.+?),? (?:but|and) (?:do |does |did )?(not\b)(.+)$"#, in: phrase) {
                let first = Set(Words.stems(m[1])), isNot = Words.has(#"\bnot\b"#, m[1])
                guard names.filter({ !$0.isDisjoint(with: first) }).count == 1, names.filter({ !$0.isDisjoint(with: Set(Words.stems(m[3]))) }).count == 1, !isNot, !Words.has(#"\bor\b|\bonly\b"#, phrase) else { return nil }
                return !names[0].isDisjoint(with: first) ? a.subtracting(b) : b.subtracting(a)
            }
            guard !has(#"\bnot\b|\bonly\b|\bbut\b"#) else { return nil }
            if has(#"\bor\b"#) { return has(#"\band\b"#) ? nil : a.union(b) }
            return has(#"\band\b"#) ? a.intersection(b) : nil
        }
        guard x || y, !has(#"\bor\b|\bbut\b|\bnor\b"#) else { return nil }
        let own = x ? a : b, other = x ? b : a
        if has(#"\bonly\b|\bjust\b"#) { return has(#"\bnot\b"#) ? nil : own.subtracting(other) }
        return has(#"\bnot\b"#) ? all.subtracting(own) : own
    }

    /// "… in A only is x, in both is 6, in B only is 2x and in neither is 3. There are 30 people in total. Find x."
    private static func unknown(_ letter: String, _ letters: [(Set<Int>, Rational)], _ told: [Set<Int>: Rational], _ whole: Int?, _ ask: String, _ regions: VennRegions, _ question: PlainQuestion) -> Problem? {
        guard let whole, Words.has("^(?:work out|find|calculate|what is) (?:the )?(?:value of )?\(letter)$", ask) else { return nil }
        // Every part told once, so they add up to everyone.
        let parts = letters.map(\.0) + told.keys.filter { $0.count < 4 }
        guard parts.reduce(0, { $0 + $1.count }) == 4, parts.reduce(Set<Int>(), { $0.union($1) }).count == 4 else { return nil }
        var known = Rational(0), times = Rational(0)
        let sizes = told.filter { $0.key.count < 4 }.sorted { $0.key.sorted().lexicographicallyPrecedes($1.key.sorted()) }.map(\.value)
        for n in sizes { guard let next = known + n else { return nil }; known = next }
        for (_, k) in letters { guard let next = times + k else { return nil }; times = next }
        guard let left = Rational(whole) - known, let x = left / times, x.numerator >= 0 else { return nil }
        let show = PlainAnswer.decimal, total = show(times) * .symbol(letter)
        return PlainAnswer.number(x, sum: PlainAnswer.over(show(left), show(times)), [Step("Add up every part", "They make everyone.", [MathLine(sizes.isEmpty ? total : total + show(known), .integer(whole))]), Step("Solve it", "Take \(PlainAnswer.written(known)) from both sides, then divide by \(PlainAnswer.written(times)).", [MathLine(total, show(left))])], form: question.form, text: question.text)
    }
}
