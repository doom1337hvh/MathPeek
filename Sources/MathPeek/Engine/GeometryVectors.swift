import Foundation

/// Column vectors, written across as (3, −4): added, taken away and multiplied by a number, their lengths, the
/// vector from one point to another, a point moved by one, and the letter that makes two of them parallel.
enum GeometryVectors {
    /// Two numbers in brackets, the top one first.
    private struct Pair { var x: GeometryExact, y: GeometryExact }

    private static let entry = #"-? ?\d+(?:\.\d+)?(?: ?/ ?\d+)?"#
    /// What parts a vector's two numbers, and the second of them. With only a space between, a minus is hard up against
    /// its number: "(6 - 2)" is 6 take away 2.
    private static let apart = #"(?: ?[,;] ?| (?!- ))"#
    private static let verb = GeometryWords.verb
    private static let fractions = ["½": "1/2", "⅓": "1/3", "¼": "1/4", "⅔": "2/3", "¾": "3/4"]

    static func problem(_ given: GeometryWords) -> Problem? {
        guard given.has(#"\( ?\#(entry)\#(apart)\#(entry) ?\)|\( ?(?:\#(entry)|[a-z]) ?[,;] ?(?:\#(entry)|[a-z]) ?\)"#) else { return nil }
        return translated(given) ?? parallel(given) ?? onward(given) ?? unknown(given) ?? named(given) ?? between(given) ?? combined(given)
    }

    // MARK: Reading

    private static func number(_ text: String) -> GeometryExact? {
        let text = text.replacingOccurrences(of: " ", with: "")
        let isMinus = text.hasPrefix("-"), parts = text.replacingOccurrences(of: "-", with: "").split(separator: "/").map(String.init)
        guard let top = parts.first.flatMap(GeometryExact.parse) else { return nil }
        var value = top
        if parts.count == 2 { guard let under = GeometryExact.parse(parts[1]), under.numerator != 0 else { return nil }; value = top / under }
        return isMinus ? GeometryExact(0) - value : value
    }

    /// A pair in brackets, in two groups. A comma between the two, or for vectors added and taken away only a space.
    private static let pair = #"\( ?(\#(entry)) ?[,;] ?(\#(entry)) ?\)"#
    private static let spaced = #"\( ?(\#(entry))\#(apart)(\#(entry)) ?\)"#

    private static func read(_ x: String, _ y: String) -> Pair? {
        guard let a = number(x), let b = number(y) else { return nil }
        return Pair(x: a, y: b)
    }

    private static func text(_ value: GeometryExact) -> String { Format.text(GeometryValue(value.expr)?.written ?? value.expr).replacingOccurrences(of: "/", with: "∕") }
    private static func text(_ pair: Pair) -> String { "(\(text(pair.x)), \(text(pair.y)))" }
    private static func bracketed(_ value: GeometryExact) -> String { value.double < 0 ? "(\(text(value)))" : text(value) }

    private static func answer(_ question: String, _ pair: Pair, name: String? = nil, isPoint: Bool = false, _ steps: [Step]) -> Problem? {
        guard pair.x.double.isFinite, pair.y.double.isFinite else { return nil }
        var problem = Geometry.told(question, [MathLine(parts: (name.map { [.symbol($0)] } ?? []) + [.symbol(text(pair))])], steps)
        if !isPoint { problem.note = "As a column: \(text(pair.x)) on top, \(text(pair.y)) underneath." }
        return problem
    }

    private static func length(_ question: String, _ vector: Pair, _ words: GeometryWords, before: [Step] = [], unit: GeometryUnit? = nil) -> Problem? {
        guard let size = GeometryValue(.power(Simplify.run(.power(vector.x.expr, .two) + .power(vector.y.expr, .two)), .half)), size.size > 0 else { return nil }
        let step = Step("Use Pythagoras' theorem", "How far across and how far up are the two short sides of a right-angled triangle, and the length is its longest side. Square both, add, then take the square root.",
                        [MathLine(.symbol("√(\(bracketed(vector.x))² + \(bracketed(vector.y))²)"), size.isNeat ? size.written : .symbol(GeometryValue.short(size.size)))])
        return words.problem(question, size, unit: unit, steps: before + [step])
    }

    /// "Vector AB = (3, −4). Find the magnitude of AB."
    private static func named(_ start: GeometryWords) -> Problem? {
        var words = start
        let ends = #"(?:→ ?)?((?-i:[A-Z]{2}))(?![A-Za-z])(?: ?→)?"#
        guard let found = words.take(#"\b(?:the )?(?:column )?(?:vector )?"# + ends + #"(?: is(?: the (?:column )?vector)?| =) ?"# + pair), let vector = read(found[2], found[3]),
              let ask = words.take(#"\b\#(verb) (?:the )?(?:exact )?(?:magnitude|modulus|length|size) of (?:the )?(?:vector )?"# + ends) ?? words.take(#"\b\#(verb) (?:the )?(?:exact )?(?:value of )?\| ?"# + ends + #" ?\|"#), ask[1] == found[1] || ask[1] == String(found[1].reversed()), words.isUsedUp("vector|column") else { return nil }
        return length("length of \(ask[1])", vector, words)
    }

    // MARK: A point moved

    /// "The point (3, −2) is translated by the vector (−5, 4). Write down the new coordinates of the point."
    private static func translated(_ start: GeometryWords) -> Problem? {
        var words = start
        let place = #"(?:the )?(?:point )?(?:(?-i:[A-Z]'?) ?)?(?:is |has coordinates |with coordinates |= ?|at )?(?:the point )?"#
        guard words.has(#"\b(?:translated|translation|moved|mapped|maps)\b"#) else { return nil }
        let by = #"(?:is |are |was |undergoes |after |under )?(?:a )?(?:translated|translation|moved)(?: of)?(?: by| using| with| through)?(?: the| a)?(?: column)?(?: translation)?(?: vector)? ?"#
        let finds = #"\b\#(verb) (?:the )?(?:new |final )?(?:coordinates|position|image)(?: of)?(?: the)?(?: new| image| translated)*(?: point| position| image)?(?: of)?(?: the)?(?: point)?(?: (?-i:[A-Z]'?))?(?: after the translation)?"#
        let vectorAsked = #"\b\#(verb) (?:the |a )?(?:column )?(?:vector|translation)(?: vector)?(?: (?:of|for|that describes|which describes|describing|that maps|that translates)(?: (?:the |this )?translation)?)?(?: (?-i:[A-Z]'?) (?:to|onto) (?-i:[A-Z]'?))?"#
        // "Shape A is translated by the vector (3, −2) to give shape B. Write down the vector that translates B to A."
        let shape = #"(?:the )?(?:shape |triangle |point |quadrilateral |rectangle |square )?((?-i:[A-Z]))(?![A-Za-z])"#
        if let back = words.groups(shape + " is translated by (?:the |a )?(?:column )?(?:vector )?" + pair + " (?:to (?:give|make|form|get)|onto|to) " + shape),
           let found = words.groups(#"\b\#(verb) (?:the )?(?:column )?vector (?:that |which |of the translation (?:that |which )?)(?:translates|maps|moves|takes|will translate|would translate) "# + shape + " (?:back )?(?:to|onto) " + shape), found[1] == back[4], found[2] == back[1], back[1] != back[4],
           words.rest.replacingOccurrences(of: back[0], with: "").replacingOccurrences(of: found[0], with: "").range(of: #"[A-Za-z0-9]"#, options: .regularExpression) == nil, let there = read(back[2], back[3]) {
            let zero = GeometryExact(0), home = Pair(x: zero - there.x, y: zero - there.y)
            return answer("vector from \(found[1]) to \(found[2])", home, [Step("Turn the vector round", "Going back is the same distance the other way, so change both signs.", [MathLine(.symbol(text(there)), .symbol(text(home)), relation: "→")])])
        }
        if words.take(vectorAsked) != nil {
            // From where it was to where it went.
            guard let found = words.take(place + pair + #" (?:is |was )?(?:translated|moved|mapped|maps) (?:on)?to "# + place + pair), let a = read(found[1], found[2]), let b = read(found[3], found[4]),
                  words.isUsedUp("by|translation|vector|as|column") else { return nil }
            let vector = Pair(x: b.x - a.x, y: b.y - a.y)
            return answer("translation vector", vector, [Step("Take where it started from where it ended", "How far across, then how far up.", [MathLine(.symbol("across: \(text(b.x)) − \(bracketed(a.x))"), vector.x.expr), MathLine(.symbol("up: \(text(b.y)) − \(bracketed(a.y))"), vector.y.expr)])])
        }
        guard words.take(finds) != nil, let found = words.take(place + pair + ",? " + by + pair), let point = read(found[1], found[2]), let move = read(found[3], found[4]),
              words.isUsedUp("point|after|image|translation|vector|onto|(?-i:[A-Z])|is") else { return nil }
        let end = Pair(x: point.x + move.x, y: point.y + move.y)
        return answer("new coordinates", end, isPoint: true, [Step("Add the vector to the point", "The top number moves it across, and the bottom one up.", [MathLine(.symbol("\(text(point.x)) + \(bracketed(move.x))"), end.x.expr), MathLine(.symbol("\(text(point.y)) + \(bracketed(move.y))"), end.y.expr)])])
    }

    // MARK: Parallel vectors

    /// "p = (1, 4), q = (k, 12). p is parallel to q. Work out the value of k."
    private static func parallel(_ start: GeometryWords) -> Problem? {
        var words = start
        guard words.has(#"\bparallel\b"#) else { return nil }
        let part = #"(\#(entry)|(?-i:[a-z]))"#
        let one = #"(?:the )?(?:vectors? )?(?:(?-i:[a-z]) ?= ?)?\( ?\#(part) ?[,;] ?\#(part) ?\)"#
        guard let first = words.take(one), let second = words.take(one) else { return nil }
        let parts = [first[1], first[2], second[1], second[2]], letters = parts.filter { $0.range(of: "^[a-z]$", options: .regularExpression) != nil }
        guard letters.count == 1, let letter = letters.first, let at = parts.firstIndex(of: letter),
              words.take(#"\b\#(verb) (?:the )?(?:value of )?(?-i:\#(letter))(?![A-Za-z])"#) != nil, words.take(#"\b(?:(?-i:[a-z]) (?:is )?parallel to (?-i:[a-z])|(?-i:[a-z]) and (?-i:[a-z]) are parallel|(?:the |these )?(?:two )?(?:vectors )?are parallel|parallel vectors?|is parallel to|parallel)"#) != nil,
              words.isUsedUp("vectors|vector|two|that") else { return nil }
        let numbers = parts.map { number($0) }
        // The letter's partner in its own vector, and the pair in the other one.
        guard let beside = numbers[at ^ 1], let across = numbers[(at + 2) % 4], let below = numbers[((at + 2) % 4) ^ 1], below.numerator != 0, across.numerator != 0, beside.numerator != 0 else { return nil }
        let factor = beside / below, value = across * factor
        guard let result = GeometryValue(value.expr) else { return nil }
        return words.problem(letter, result, unit: nil, name: letter, steps: [
            Step("Find how many times one is of the other", "Parallel vectors are multiples of each other. Compare the pair of numbers that are both known.", [MathLine(.symbol("\(text(beside)) ÷ \(bracketed(below))"), factor.expr)]).hinted("Find what multiplies one to give the other"),
            Step("Multiply the other number by it", "Both numbers in a vector are multiplied by the same amount.", [MathLine(.symbol(letter), .symbol("\(text(across)) × \(bracketed(factor))"), result.written)])])
    }

    // MARK: From one point to another

    /// "A is the point (2, 5) and B is the point (7, 1). Write AB as a column vector.", "A = (1, 2), B = (4, 6). Find AB"
    private static func between(_ start: GeometryWords) -> Problem? {
        var words = start
        let point = #"(?:(?:the )?(?:points? )?(?-i:([A-Z])) ?(?:is|=|has|at|with|lies at)? ?(?:the )?(?:point |coordinates )?(?:at )?)\#(pair)"#
        guard let a = words.take(point), let b = words.take(point), a[1] != b[1], let from = read(a[2], a[3]), let to = read(b[2], b[3]) else { return nil }
        let ends = #"(?:→ ?)?((?-i:\#(a[1])\#(b[1])|\#(b[1])\#(a[1])))(?![A-Za-z])(?: ?→)?"#
        let isLength = words.take(#"\b\#(verb) (?:the )?(?:exact )?(?:magnitude|length|size|modulus) of (?:the )?(?:vector )?"# + ends)
        guard let asked = isLength ?? words.take(#"\b(?:\#(verb)|write|express) (?:the )?(?:column )?(?:vector )?(?:for )?"# + ends + #"(?: as| in)?(?: the form of)?(?: an?)?(?: column)?(?: vector)?"#) ?? words.take(#"\b\|"# + ends + #"\|"#) else { return nil }
        // (Points and no word of vectors: a length is what's meant only where it says so.)
        guard words.isUsedUp("points|point|as|column|vector|vectors") else { return nil }
        let isForward = asked[1] == a[1] + b[1], (s, e) = isForward ? (from, to) : (to, from)
        let vector = Pair(x: e.x - s.x, y: e.y - s.y)
        let steps = [Step("Take the first point from the second", "From \(asked[1].prefix(1)) to \(asked[1].suffix(1)): how far across, then how far up.", [MathLine(.symbol("across: \(text(e.x)) − \(bracketed(s.x))"), vector.x.expr), MathLine(.symbol("up: \(text(e.y)) − \(bracketed(s.y))"), vector.y.expr)])]
        if isLength != nil { return length("length of \(asked[1])", vector, words, before: steps) }
        return answer("vector \(asked[1])", vector, name: asked[1], steps)
    }

    /// "A has coordinates (1, −2). The vector AB = (4, 5). Find the coordinates of B."
    private static func onward(_ start: GeometryWords) -> Problem? {
        var words = start
        guard let along = words.take(#"\b(?:the )?(?:column )?(?:vector )?(?:→ ?)?((?-i:[A-Z]))((?-i:[A-Z]))(?: ?→)?(?: is(?: the (?:column )?vector)?| =) ?"# + pair), let vector = read(along[3], along[4]), along[1] != along[2],
              let asked = words.take(#"\b\#(verb) (?:the )?coordinates of (?:the )?(?:point )?((?-i:[A-Z]))(?![A-Za-z])"#), [along[1], along[2]].contains(asked[1]) else { return nil }
        let isForward = asked[1] == along[2], known = isForward ? along[1] : along[2]
        guard let found = words.take(#"\b(?:the )?(?:point )?(?:coordinates of (?:the )?(?:point )?)?(?-i:\#(known))(?![A-Za-z]) ?(?:is|=|has|are|at)? ?(?:the )?(?:point |coordinates )?(?:at )?"# + pair), let point = read(found[1], found[2]), words.isUsedUp("point|coordinates|vector|if|when") else { return nil }
        let end = isForward ? Pair(x: point.x + vector.x, y: point.y + vector.y) : Pair(x: point.x - vector.x, y: point.y - vector.y), sign = isForward ? "+" : "−"
        return answer("coordinates of \(asked[1])", end, isPoint: true, [Step(isForward ? "Add the vector to \(known)" : "Take the vector from \(known)", "The vector goes from \(along[1]) to \(along[2]).", [MathLine(.symbol("\(text(point.x)) \(sign) \(bracketed(vector.x))"), end.x.expr), MathLine(.symbol("\(text(point.y)) \(sign) \(bracketed(vector.y))"), end.y.expr)])])
    }

    /// "a = (4, 1), b = (x, 5) and a + b = (7, 6). Find x.": the letter is found from its own row, and the other row has to agree.
    private static func unknown(_ start: GeometryWords) -> Problem? {
        var words = start
        guard let asked = words.take(#"\b\#(verb) (?:the )?(?:value of )?((?-i:[a-z]))(?![A-Za-z])\.?$"#) else { return nil }
        let part = #"(\#(entry)|(?-i:\#(asked[1])))"#, two = #"\( ?"# + part + " ?[,;] ?" + part + #" ?\)"#
        var known: [String: [Expr]] = [:]
        func value(_ text: String) -> Expr? { text == asked[1] ? .symbol(text) : number(text)?.expr }
        func take(_ found: [String], _ at: Int) -> [Expr]? { guard let x = value(found[at]), let y = value(found[at + 1]) else { return nil }; return [x, y] }
        guard let sum = words.take(#"(?<![A-Za-z])((?:\d* ?(?-i:[a-z]))(?: ?[-+] ?\d* ?(?-i:[a-z])){1,3}|\d+ ?(?-i:[a-z])) ?= ?"# + two), let expr = Parser.expression(sum[1]), let right = take(sum, 2) else { return nil }
        while known.count < 4, let found = words.take(#"(?<![A-Za-z\d])((?-i:[a-z])) ?(?:=|is) ?"# + two) {
            guard known[found[1]] == nil, found[1] != asked[1], let pair = take(found, 2) else { return nil }
            known[found[1]] = pair
        }
        guard !known.isEmpty, expr.symbols == Set(known.keys), words.isUsedUp("vectors|vector|that|where|if") else { return nil }
        // Each row as so many of the letter and so much more, equal to nothing.
        var answer: GeometryExact?, row = 0
        for index in 0..<2 {
            var side = expr
            for (letter, pair) in known { side = side.substituting(letter, with: pair[index]) }
            let whole = side - right[index]
            func at(_ x: Int) -> GeometryExact? { Simplify.run(whole.substituting(asked[1], with: .integer(x))).number?.rational.map { GeometryExact($0) } }
            guard let zero = at(0), let one = at(1), let two = at(2), two - one == one - zero else { return nil }
            if one == zero { guard zero.numerator == 0 else { return nil }; continue }
            let found = (GeometryExact(0) - zero) / (one - zero)
            guard answer == nil || answer == found else { return nil }
            answer = found
            row = index
        }
        guard let answer, let size = GeometryValue(answer.expr) else { return nil }
        var shown = expr
        for (letter, pair) in known { shown = shown.substituting(letter, with: .symbol(Format.text(pair[row]).hasPrefix("−") ? "(\(Format.text(pair[row])))" : Format.text(pair[row]))) }
        return words.problem(asked[1], size, unit: nil, name: asked[1], steps: [Step(row == 0 ? "Use the top numbers" : "Use the bottom numbers", "Each row of the vectors makes its own equation, and \(asked[1]) is in the \(row == 0 ? "top" : "bottom") one.", [MathLine(shown, right[row])]), Step("Solve it", "", [MathLine(.symbol(asked[1]), size.written)])])
    }

    // MARK: Sums of vectors

    /// "a = (4, −1) and b = (2, 3). Work out 2a − b.", "3(2, −1) + (4, 5)", "|(3, 4)|", "the magnitude of the vector (5, −12)"
    private static func combined(_ start: GeometryWords) -> Problem? {
        var words = start
        for (mark, plain) in fractions { words.change(mark, to: "(\(plain))") }
        words.change(#"\b(?:magnitude|modulus|length|size) of (?:the )?(?:column )?(?:vectors? )?"#, to: "MAGNITUDE ")
        // Each vector's letter and its numbers.
        var known: [String: Pair] = [:]
        let named = #"(?:\b(?:the )?vectors? )?(?<![A-Za-z\d|(])((?-i:[a-z]))(?: ?= ?| is (?:the (?:column )?vector )?)"# + pair
        while known.count < 4, let found = words.take(named) {
            guard known[found[1]] == nil, let vector = read(found[2], found[3]) else { return nil }
            known[found[1]] = vector
        }
        // What's left is one expression, after a verb or on its own.
        var sum: String
        _ = words.take(#"\b(?:and|where|when|if|given(?: that)?|the vectors?) (?=\|)"#)
        if !known.isEmpty {
            let term = #"(?:(?:\d+(?:\.\d+)?|\(?\d+ ?/ ?\d+\)?) ?\*? ?)?(?-i:[a-z])"#, bracket = #"(?:(?:\d+|\(?\d+ ?/ ?\d+\)?) ?\*? ?)?\( ?-? ?\#(term)(?: ?[-+] ?\#(term))+ ?\)"#
            let whole = #"(-? ?(?:\#(bracket)|\#(term))(?: ?[-+] ?(?:\#(bracket)|\#(term))){0,4})(?![A-Za-z\d(^²/=]| ?[=/^*])"#
            if let found = words.take(#"\b(?:\#(verb)|write|express) (?:the )?(?:exact )?(?:value of )?(?:the )?(?:vector )?(MAGNITUDE )?(\|)? ?"# + whole + #" ?(\|)?(?: as an? (?:single )?(?:column )?vector)?"#) {
                guard found[2].isEmpty == found[4].isEmpty, found[1].isEmpty || found[2].isEmpty else { return nil }
                sum = (found[1].isEmpty && found[2].isEmpty ? "" : "|") + found[3]
            } else { return nil }
            guard words.isUsedUp("vectors|vector|as|column|single") else { return nil }
        } else {
            _ = words.take(#"^ ?(?:\#(verb)|simplify|write) (?:the )?(?:value of )?"#)
            // ("3(6 − 2)": with no comma, and nothing said of vectors, it's a bracket with a sum in it.)
            guard !start.has(#"\( ?\#(entry) ?- ?\d[\d./ ]*\)"#) || start.has(#"\b(?:vectors?|columns?|magnitude)\b"#) else { return nil }
            let left = words.rest.replacingOccurrences(of: "^ ?\\|? ?", with: words.rest.trimmingCharacters(in: .whitespaces).hasPrefix("| ") ? "" : "$0", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .=?"))
            let piece = #"(?:(?:\d+(?:\.\d+)?|\(\d+/\d+\)) ?\*? ?)?\( ?\#(entry)\#(apart)\#(entry) ?\)"#
            guard left.range(of: #"^(?:MAGNITUDE |\| ?)?\#(piece)(?: ?[-+] ?\#(piece)){0,4} ?\|?(?: as an? (?:single )?(?:column )?vector)?$"#, options: .regularExpression) != nil else { return nil }
            // ("(6 -2)" is as likely 6 take away 2, set close up: a vector only where the question says so, or beside one that can't be a sum.)
            guard left.range(of: #"\d -\d"#, options: .regularExpression) == nil || words.text.range(of: #"\bvectors?\b|\bmagnitude\b"#, options: [.regularExpression, .caseInsensitive]) != nil
                || left.range(of: #"\( ?-?[\d./]+(?: ?[,;] ?-?| )[\d./]+ ?\)"#, options: .regularExpression) != nil else { return nil }
            let isLength = left.hasPrefix("MAGNITUDE") || (left.hasPrefix("|") && left.hasSuffix("|"))
            guard isLength || !left.contains("|") else { return nil }
            // (A lone pair of numbers is a point, not a question.)
            guard isLength || left.range(of: #"\) ?[-+]|\d ?\*? ?\("#, options: .regularExpression) != nil else { return nil }
            var body = left.replacingOccurrences(of: #"MAGNITUDE |\|| as an? .*$"#, with: "", options: .regularExpression)
            // Each pair is given a letter, so that both kinds are worked out the same way.
            for letter in ["a", "b", "c", "d", "f"] {
                guard let regex = Patterns.expression(pattern: spaced), let match = regex.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)), let range = Range(match.range, in: body),
                      let x = Range(match.range(at: 1), in: body), let y = Range(match.range(at: 2), in: body), let vector = read(String(body[x]), String(body[y])) else { break }
                known[letter] = vector
                body.replaceSubrange(range, with: letter)
            }
            sum = (isLength ? "|" : "") + body
        }
        let isLength = sum.hasPrefix("|")
        sum = sum.replacingOccurrences(of: "|", with: "").trimmingCharacters(in: .whitespaces)
        guard let expr = Parser.expression(sum), !expr.symbols.isEmpty, expr.symbols.isSubset(of: Set(known.keys)) else { return nil }
        // Every vector given has a part in it, and it's so many of each and nothing else.
        guard Set(known.keys) == expr.symbols || (expr.symbols.count == 1 && known.count == 1) else { return nil }
        var many: [(String, GeometryExact)] = [], total = Pair(x: GeometryExact(0), y: GeometryExact(0))
        let zeros = Dictionary(uniqueKeysWithValues: known.keys.map { ($0, 0.0) })
        guard let none = expr.evaluate(zeros), abs(none) < 1e-12 else { return nil }
        for letter in known.keys.sorted() {
            var only: Expr = expr
            for other in known.keys { only = only.substituting(other, with: other == letter ? .one : .zero) }
            guard let count = Simplify.run(only).number?.rational, let vector = known[letter] else { return nil }
            var twice = zeros
            twice[letter] = 2
            guard let double = expr.evaluate(twice), abs(double - 2 * count.double) < 1e-9 else { return nil }
            let times = GeometryExact(count)
            many.append((letter, times))
            total.x = total.x + times * vector.x
            total.y = total.y + times * vector.y
        }
        let used = many.filter { $0.1.numerator != 0 }
        func side(_ pick: (Pair) -> GeometryExact) -> String {
            used.enumerated().map { index, item in
                let value = known[item.0].map(pick) ?? GeometryExact(0), size = item.1.double < 0 ? GeometryExact(0) - item.1 : item.1
                let term = size.double == 1 ? bracketed(value) : "\(text(size)) × \(bracketed(value))"
                return (index == 0 ? (item.1.double < 0 ? "−" : "") : (item.1.double < 0 ? " − " : " + ")) + term
            }.joined()
        }
        // ("2a − b": the 2 before the taking away.)
        let hasNumber = used.contains { abs($0.1.double) != 1 }, how = !hasNumber ? "Put the top numbers together, then the bottom numbers, adding or taking away as it says."
            : (used.count == 1 ? "Multiply the top number and the bottom number by the number in front." : "Multiply each vector by the number in front of it first. Then put the top numbers together, and the bottom numbers together.")
        let work = Step("Work out the top and the bottom separately", how, [MathLine(.symbol("top: \(side(\.x))"), GeometryValue(total.x.expr)?.written ?? total.x.expr), MathLine(.symbol("bottom: \(side(\.y))"), GeometryValue(total.y.expr)?.written ?? total.y.expr)])
        let isPlain = used.count == 1 && used[0].1.double == 1
        if isLength { return length("magnitude of the vector", total, words, before: isPlain ? [] : [work]) }
        guard !isPlain else { return nil }
        return answer("the vector", total, [work])
    }
}
