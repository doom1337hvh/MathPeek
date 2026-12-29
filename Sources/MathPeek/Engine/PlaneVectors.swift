import Foundation

/// Vectors written in i and j: their sizes, directions and sums, position vectors, forces and velocities as vectors, and vectors that are functions of t.
/// Each vector said is taken out with its name; the question has to be about those, and nothing else may be left over.
enum PlaneVectors {
    static func problem(_ input: String) -> Problem? {
        if let found = inBrackets(input) ?? fromSize(input) { return found }
        guard input.count <= 600, input.range(of: #"(?<![A-Za-z])[ij](?![A-Za-z])|(?<=[a-z\d)])[ij](?![A-Za-z])"#, options: .regularExpression) != nil else { return nil }
        let question = PaperText(input)
        guard question.has(#"(?<![A-Za-z]{2})j\b"#), !question.has(PaperText.argued) else { return nil }
        return Reader(question, input).flatMap { $0.answer() }
    }

    /// "Find the magnitude of (−9, 40)": a vector given by its two amounts.
    private static func inBrackets(_ input: String) -> Problem? {
        guard input.count <= 160, input.contains(",") else { return nil }
        var text = PaperText(input)
        let N = #"(-?\d+(?:\.\d+)?)"#
        guard text.take(#"^ ?(?:find|work out|calculate|what is|determine) (?:the )?(?:exact )?(?:magnitude|modulus|length) of (?:the )?(?:vector )?(?:[a-z] ?= ?)?(?=\()"#) != nil, let m = text.take(#"\( ?\#(N) ?, ?\#(N) ?\)"#), !text.isLeft(#"[A-Za-z0-9]"#), let i = PaperText.value(m[1]), let j = PaperText.value(m[2]) else { return nil }
        let v = Vector(i: i, j: j), found = Paper.answer(v.size, decimals: false)
        return Paper.told("magnitude", [MathLine(found.value)], approximation: found.approximation, [Step("Use Pythagoras", "The two amounts are at right angles, so the size is √(x² + y²).", [MathLine(.power(.add([.power(Paper.shown(i), .two), .power(Paper.shown(j), .two)]), .half), found.value)])], text: input)
    }

    /// "A vector has magnitude 10 and makes 30° with the x-axis. Write it as ai + bj."
    private static func fromSize(_ input: String) -> Problem? {
        guard input.count <= 260, input.contains("°") || input.lowercased().contains("degree") else { return nil }
        var text = PaperText(input)
        // (Below the axis, or from j, it's another angle: only the plain one's read.)
        guard text.take(#"\b(?:in the form|in terms of|as) (?-i:(?:a|x|p)?i ?(?:\+|and) ?(?:b|y|q)?j)\b|\bin component form\b|\bin (?-i:i,? ?j) (?:form|notation)\b"#) != nil, !text.has(#"\b(?:below|clockwise|negative|bearing|vertical|obtuse|reflex|y-axis|direction of (?-i:j)|resultant|two|each)\b|\bwith (?-i:j)\b"#),
              let size = text.take(#"\b(?:magnitude|size|modulus)(?: (?:of|is))?(?: =)? ?\#(PaperText.number) ?(mps|N|m|mpss)?\b"#) ?? text.take(#"\b(?:force|velocity|speed|displacement|vector) of(?: magnitude)? \#(PaperText.number) ?(mps|N|m|mpss)\b"#), let length = PaperText.value(size[1]), Paper.size(length) > 0,
              let turn = text.take(#"(?:\b(?:at|acts|acting|makes|making|with|inclined|and|has|directed) )*\b(?:an )?(?:angle )?(?:of )?\#(PaperText.number)°(?: angle)? (?:to|with|above|anticlockwise from|from) (?:the )?(?:(?:positive )?(?:direction of )?(?:the )?(?:(?:positive )?x-axis|horizontal)|(?:vector |direction of |unit vector )*(?-i:i)\b)"#), let angle = PaperText.value(turn[1]), (0..<180).contains(Paper.size(angle)), !text.hasNumbersLeft, !text.isLeft("[=<>]") else { return nil }
        text.drop(#"\b(?:the|a|an|vector|force|velocity|has|have|is|it|its|write|express|find|give|acts?|this|that|makes|and|with|anticlockwise|above|measured|exact|your|answer|particle|on|p|f|v|moves|in|of)\b"#)
        guard !text.isLeft("[A-Za-z0-9]") else { return nil }
        let a = Paper.size(angle), i = MathSettings.$angles.withValue(.degrees) { TrigValues.tidy(Paper.worked(length * .function(.cos, angle))) }, j = MathSettings.$angles.withValue(.degrees) { TrigValues.tidy(Paper.worked(length * .function(.sin, angle))) }
        let real = (Paper.size(length) * cos(a * .pi / 180), Paper.size(length) * sin(a * .pi / 180))
        // Exact where it's exact; otherwise to four places.
        let isExact = !i.containsTrig && !j.containsTrig && !input.contains("."), v = isExact ? Vector(i: i, j: j) : Vector(i: Chances.rough(real.0), j: Chances.rough(real.1))
        let unit = ["N": "N", "mps": "m/s", "mpss": "m/s²", "m": "m"][size[2]]
        let answer = unit == nil ? MathLine(v.expr) : MathLine(.symbol("(" + Format.text(v.expr) + ")"), suffix: unit)
        return Paper.told("vector", [answer], approximation: isExact && (i.number == nil || j.number == nil) ? "≈ \(Format.text(Vector(i: Chances.rough(real.0), j: Chances.rough(real.1)).expr))" : nil, [
            Step("The amount along i", "Next to the angle, so it uses cos.", [MathLine(parts: [.multiply([Paper.shown(length), .symbol("cos \(Paper.text(angle))°")]), isExact ? i : Chances.rough(real.0)], relation: isExact ? "=" : "≈")]),
            Step("The amount along j", "Opposite the angle, so it uses sin.", [MathLine(parts: [.multiply([Paper.shown(length), .symbol("sin \(Paper.text(angle))°")]), isExact ? j : Chances.rough(real.1)], relation: isExact ? "=" : "≈")])], text: input)
    }

    /// Something in i and j that wants working out, whoever answers it: i isn't √−1 here, nor a letter to solve for.
    static func isItsKind(_ input: String) -> Bool {
        input.range(of: #"\d ?i\s*[-−+]\s*\d* ?j(?![A-Za-z])"#, options: .regularExpression) != nil && input.range(of: PaperText.asking + #"|\|"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Its amounts along i, j and k.
    struct Vector: Equatable {
        var i: Expr, j: Expr, k: Expr = .zero

        var all: [Expr] { k == .zero ? [i, j] : [i, j, k] }
        var letters: Set<String> { i.symbols.union(j.symbols).union(k.symbols) }

        /// Whatever's written in i, j and k, multiplied out: 3(2i − 4j) + i.
        init?(_ written: String) {
            // (pi + 5j: p times i, not π.)
            let text = written.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"(?<![A-Za-z])pi(?![A-Za-z])"#, with: "p*i", options: .regularExpression)
            guard !text.isEmpty, text.range(of: #"[=<>|,]|[A-Za-z]{4}"#, options: .regularExpression) == nil, let expr = Parser.expression(text) else { return nil }
            self.init(expr)
        }

        init?(_ expr: Expr) {
            // (t = 0 is a time, not the zero vector.)
            guard !expr.symbols.isDisjoint(with: ["i", "j", "k"]) else { return nil }
            func value(_ i: Expr, _ j: Expr, _ k: Expr) -> Expr { Paper.worked(expr.substituting("i", with: i).substituting("j", with: j).substituting("k", with: k)) }
            // (Nothing may be left when i, j and k are gone, and each has to come in once: 3i + 4 isn't a vector.)
            let isLinear = value(.zero, .zero, .zero) == .zero && expr.symbols.contains("k") == false
            if isLinear {
                i = value(.one, .zero, .zero); j = value(.zero, .one, .zero)
                guard Simplify.run(Simplify.expand(.add([expr, .multiply([.minusOne, i, .symbol("i")]), .multiply([.minusOne, j, .symbol("j")])]))) == .zero else { return nil }
                return
            }
            guard value(.zero, .zero, .zero) == .zero else { return nil }
            i = value(.one, .zero, .zero); j = value(.zero, .one, .zero); k = value(.zero, .zero, .one)
            // (6i + kj: that k is a number to find.)
            guard k != .zero, Simplify.run(Simplify.expand(.add([expr, .multiply([.minusOne, i, .symbol("i")]), .multiply([.minusOne, j, .symbol("j")]), .multiply([.minusOne, k, .symbol("k")])]))) == .zero else {
                k = .zero
                i = Paper.worked(expr.substituting("i", with: .one).substituting("j", with: .zero)); j = Paper.worked(expr.substituting("i", with: .zero).substituting("j", with: .one))
                guard Simplify.run(Simplify.expand(.add([expr, .multiply([.minusOne, i, .symbol("i")]), .multiply([.minusOne, j, .symbol("j")])]))) == .zero else { return nil }
                return
            }
        }

        init(i: Expr, j: Expr, k: Expr = .zero) { self.i = i; self.j = j; self.k = k }

        func times(_ s: Expr) -> Vector { Vector(i: Paper.worked(i * s), j: Paper.worked(j * s), k: Paper.worked(k * s)) }
        static func + (a: Vector, b: Vector) -> Vector { Vector(i: Paper.worked(a.i + b.i), j: Paper.worked(a.j + b.j), k: Paper.worked(a.k + b.k)) }
        static func - (a: Vector, b: Vector) -> Vector { a + b.times(.minusOne) }
        func map(_ change: (Expr) -> Expr) -> Vector { Vector(i: change(i), j: change(j), k: change(k)) }

        /// As it's written: 4i − 3j.
        var expr: Expr {
            func term(_ size: Expr, _ letter: String) -> Expr? {
                if size == .zero { return nil }
                if size == .one { return .symbol(letter) }
                if size == .minusOne { return .multiply([.minusOne, .symbol(letter)]) }
                return .multiply([Paper.shown(size), .symbol(letter)])
            }
            let terms = [term(i, "i"), term(j, "j"), term(k, "k")].compactMap { $0 }
            return terms.isEmpty ? .zero : (terms.count == 1 ? terms[0] : .add(terms))
        }

        var square: Expr { Paper.worked(i * i + j * j + k * k) }
        var size: Expr { Paper.worked(square.squareRoot()) }
    }

    private struct Reader {
        var question: PaperText, input: String
        /// Named vectors, in the order they come, and those with no name.
        var named: [(name: String, vector: Vector, text: String)] = [], loose: [(text: String, vector: Vector)] = []
        var story: PaperText, ask: PaperText
        var decimals: Bool

        /// One term of a sum in i and j, with no space in it: 3i, 4tj, t^2, 3(2i. A letter of a word isn't one.
        private static let term = #"(?:\d+(?:\.\d+)?|√|\^|\(|(?:sin|cos) ?|(?<![A-Za-z])[a-zλμ]?[ijk](?![A-Za-z])|(?<![A-Za-z])[a-zλμ](?![A-Za-z]))+"#
        /// Terms joined by + and −, with their brackets.
        private static let sum = #"(?:[-(] ?)*\#(term)(?:(?: ?\))+(?:\^\d)?(?:\#(term))?| ?[-+/] ?(?:[-(] ?)*\#(term)| [ijk](?![A-Za-z]))*"#

        init?(_ question: PaperText, _ input: String) {
            self.question = question
            self.input = input
            decimals = question.has(#"\d\.\d"#)
            var text = question
            text.rest = text.rest.replacingOccurrences(of: PaperText.forms, with: " ", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"(?<=[A-Za-z])_?([1-9])(?= ?=)"#, with: "₍$1", options: .regularExpression)
            for (low, digit) in zip("₁₂₃₄", "1234") { text.rest = text.rest.replacingOccurrences(of: String(low), with: "₍\(digit)") }
            // "(3i + 4j) N": the unit goes with the vector and says nothing more.
            text.rest = text.rest.replacingOccurrences(of: #"(?<=[ij)]) ?(?:mpss|mps|kmph|km|N|metres|newtons|m)(?![A-Za-z\w^/])"#, with: "", options: .regularExpression)
            // Which part is the question.
            if let start = text.rest.range(of: #"(?:^|(?<=[.?!,;:] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) {
                ask = PaperText.piece(String(text.rest[start.upperBound...])); story = PaperText.piece(String(text.rest[..<start.lowerBound]))
                guard ask.rest.range(of: #"[.?;] (?:and |hence )?"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
            } else { ask = PaperText.piece(text.rest); story = PaperText.piece("") }
            // Vectors with a name first.
            for part in 0..<2 {
                var one = part == 0 ? story : ask
                guard let regex = Patterns.expression(pattern: #"(?<![A-Za-z|])(?:vector )?([A-Za-z]{1,2}(?:₍\d)?) ?= ?(\#(Self.sum))(?= ?(?:[,.;?]|$|\b(?:and|when|where|find|with|has|have|makes|acts|act|moves|are|is|given|for|at|in|on|N\b|if|to)\b))"#) else { return nil }
                var found: [(String, Vector, String)] = []
                for match in regex.matches(in: one.rest, range: NSRange(one.rest.startIndex..., in: one.rest)).reversed() {
                    // ("t = 3" and "m = 2" are numbers, left for whoever wants them.)
                    guard let all = Range(match.range, in: one.rest), let name = Range(match.range(at: 1), in: one.rest), let sum = Range(match.range(at: 2), in: one.rest), let vector = Vector(String(one.rest[sum])) else { continue }
                    found.insert((String(one.rest[name]).replacingOccurrences(of: "₍", with: ""), vector, String(one.rest[sum]).trimmingCharacters(in: .whitespaces)), at: 0)
                    one.rest.replaceSubrange(all, with: " ¦ ")
                }
                named += found
                if part == 0 { story = one } else { ask = one }
            }
            // Then the rest of them.
            for part in 0..<2 {
                var one = part == 0 ? story : ask
                guard let regex = Patterns.expression(pattern: Self.sum) else { return nil }
                var found: [(String, Vector)] = []
                for match in regex.matches(in: one.rest, range: NSRange(one.rest.startIndex..., in: one.rest)).reversed() {
                    guard let range = Range(match.range, in: one.rest) else { continue }
                    var written = String(one.rest[range]).trimmingCharacters(in: .whitespaces)
                    // (A bracket left open at either end belongs to the words.)
                    while written.filter({ $0 == "(" }).count < written.filter({ $0 == ")" }).count, written.hasSuffix(")") { written.removeLast() }
                    guard written.range(of: #"(?<![A-Za-z]{2})[ij](?![A-Za-z])"#, options: .regularExpression) != nil, written.contains(where: { $0 == "+" || $0 == "-" }) || written.contains(where: \.isNumber), let vector = Vector(written) else { continue }
                    guard let place = one.rest.range(of: written, range: range) else { continue }
                    one.rest.replaceSubrange(place, with: " ¦ ")
                    found.insert((written, vector), at: 0)
                }
                loose += found
                if part == 0 { story = one } else { ask = one }
            }
            guard !(named.isEmpty && loose.isEmpty) else { return nil }
        }

        // MARK: Steps

        private func n(_ value: Expr) -> Expr { Paper.shown(value) }
        private func shown(_ value: Expr) -> Expr { Paper.answer(value, decimals: decimals).value }

        private func sizeStep(_ name: String, _ v: Vector) -> Step {
            Step("Use Pythagoras for the size", "Square the amounts in front of i and j, add, and take the square root.", [MathLine(.symbol("|\(name)|"), Expr.add(v.all.map { .power(n($0), .two) }).squareRoot(), shown(v.size), relation: "=")])
        }
        private func told(_ question: String, _ v: Vector, _ steps: [Step], unit: String? = nil) -> Problem? {
            guard v.letters.subtracting(["t"]).isEmpty else { return nil }
            // (3i + 4j) N: the unit belongs to all of it.
            return Paper.told(question, [MathLine(unit == nil ? v.expr : .symbol("(" + Format.text(v.expr) + ")"), suffix: unit)], steps, text: input)
        }
        private func told(_ question: String, _ value: Expr, _ unit: String?, _ steps: [Step]) -> Problem? {
            Paper.told(question, value, unit: unit, decimals: decimals, steps, text: input)
        }
        private func isDone(_ parts: PaperText...) -> Bool {
            // (A unit vector asked for isn't the vector itself. The story's "unit vectors i and j" are nothing.)
            if parts.first?.isLeft(#"\bunit vector\b"#) == true { return false }
            for part in parts {
                var left = part
                // The names of the ones that have been read: "the resultant of F1 and F2".
                for one in named where one.name.count == 2 && one.name.last?.isNumber == true { left.drop(#"(?<![A-Za-z])(?-i:\#(one.name.prefix(1)))[₍_]?\#(one.name.suffix(1))\b"#) }
                left.drop(#"\b(?:the|an?|is|are|it|its|that|given|where|let|of|for|and|with|has|have|be|by|in|to|on|at|from|so|if|then|vectors?|points?|particles?|object|body|ball|ship|boat|forces?|act|acts|acted|acting|moves?|moving|constant|velocity|position|origin|relative|unit|units|plane|horizontal|fixed|perpendicular|directions?|due|east|north|respectively|which|this|when|single|only|two|three|both|under|action|starts?|starting|time|initially|initial|as|does|makes?|being|N|O|i|j|k|P|Q|A|B|C|R|F|S|kg|m|s|metres|seconds|newtons|expressed|written|will|hence|also|respect|a)\b"#)
                left.drop(#"[A-Z]\b|[()]"#)
                if left.isLeft(#"[a-z0-9=<>%°|]"#) { return false }
            }
            return true
        }

        /// The angle from i, anticlockwise.
        private func angle(_ v: Vector) -> Double { atan2(Paper.size(v.j), Paper.size(v.i)) * 180 / .pi }

        // MARK: What's asked

        func answer() -> Problem? {
            var ask = ask, story = story
            /// "a" or "2a − b" as a sum of the named ones.
            func combined(_ written: String) -> (Vector, String)? {
                let text = written.trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { return nil }
                if let one = named.first(where: { $0.name == text }) { return (one.vector, text) }
                guard named.allSatisfy({ $0.name.count == 1 }) || named.allSatisfy({ $0.name.count == 2 }), text.range(of: #"^[-+()\dA-Za-z ./]+$"#, options: .regularExpression) != nil else { return nil }
                var spaced = text, letters: [(String, Vector)] = []
                for (index, one) in named.enumerated() where spaced.contains(one.name) {
                    // (A letter of its own for each, so that F1 isn't F × 1.)
                    let letter = one.name.count == 1 ? one.name : String("PQRSTU"[String.Index(utf16Offset: index, in: "PQRSTU")])
                    spaced = spaced.replacingOccurrences(of: one.name, with: letter)
                    letters.append((letter, one.vector))
                }
                guard !letters.isEmpty, let expr = Parser.expression(spaced), expr.symbols == Set(letters.map(\.0)) else { return nil }
                var total = expr
                for (letter, vector) in letters { total = total.substituting(letter, with: vector.expr) }
                return Vector(Simplify.run(Simplify.expand(total))).map { ($0, text) }
            }
            func value(_ letter: String) -> Expr? {
                if let m = story.take(#"(?<![A-Za-z])(?-i:\#(letter)) ?= ?\#(PaperText.number)"#) ?? ask.take(#"(?<![A-Za-z])(?-i:\#(letter)) ?= ?\#(PaperText.number)"#) { return PaperText.value(m[1]) }
                return nil
            }
            func seconds() -> Expr? {
                if let t = value("t") { return t }
                if let m = ask.take(#"\b(?:after|at|in) \#(PaperText.number) s\b(?: later)?"#) ?? ask.take(#"\b\#(PaperText.number) s later\b"#) ?? story.take(#"\bafter \#(PaperText.number) s\b"#) { return PaperText.value(m[1]) }
                return nil
            }
            if self.ask.has(#"\bvector (?:of|with) magnitude \d"#), named.count + loose.count == 1, let v = named.first?.vector ?? loose.first?.vector, v.letters.isEmpty, let size = self.ask.text.matches(#"(?<=magnitude )\d+(?:\.\d+)?"#).first.flatMap({ PaperText.value($0) }) {
                // "The vector of magnitude 20 in the direction of 3i + 4j".
                return scaled(v, named.first?.name ?? Format.text(v.expr), to: size)
            }
            let isBearing = ask.take(#"\b(?:the )?bearing\b"#) != nil
            let isSize = ask.take(#"\b(?:the )?(?:exact )?(?:magnitude|size|modulus|length)(?: of)?\b"#) != nil
            // (3i + 2j) + t(…) where a function of t.
            let all = named.map(\.vector) + loose.map(\.vector)
            if all.contains(where: { $0.letters.contains("t") }) { return moving(ask, story, isSize: isSize) }

            // Letters to find: parallel, equilibrium.
            if all.contains(where: { !$0.letters.isEmpty }) { return unknowns(all, ask, story) }

            // |a|, |2a − b|, |6i − 8j|
            if let m = ask.take(#"\| ?([^|]+?) ?\|"#) {
                guard isDone(ask, story) else { return nil }
                let inner = m[1].contains("¦") ? loose.first.map { ($0.vector, Format.text($0.vector.expr)) } : combined(m[1])
                guard let (v, name) = inner, loose.count <= (m[1].contains("¦") ? 1 : 0) else { return nil }
                let lead = named.contains { $0.name == name } || m[1].contains("¦") ? [] : [sumStep(name, v)]
                return told("|\(name)|", v.size, nil, lead + [sizeStep(name, v)])
            }

            // (When it's moving parallel to i, before the plainer questions about v = u + at.)
            if question.has(#"\bparallel to (?:the vector )?(?-i:[ij])\b"#), question.has(#"\b(?:time|value of t|when)\b"#) { return turned(all, ask, story) }
            // Mass, force and acceleration.
            if question.has(#"\bforces?\b|\bF ?="#), question.has(#"\bkg\b|\bm ?= ?\d"#), question.has(#"\baccelerat|\bF ?= ?ma\b"#) {
                story.drop(#"\b(?-i:F) ?= ?(?-i:ma)\b"#); ask.drop(#"\b(?:using )?(?-i:F) ?= ?(?-i:ma)\b"#)
                guard let mass = value("m") ?? story.take(#"\b(?:of )?(?:mass )?(?:of )?\#(PaperText.number) kg\b"#).flatMap({ PaperText.value($0[1]) }), Paper.size(mass) > 0 else { return nil }
                story.drop(#"\bmass\b"#); ask.drop(#"\bresultant\b"#)
                let vectors = named.map(\.vector) + loose.map(\.vector)
                let isAsked = ask.take(#"\b(?:the )?(acceleration|a)\b(?: of the \w+)?"#) != nil || (self.story.rest.isEmpty && !isSize)
                if isAsked {
                    guard isDone(ask, story), !question.has(#"\baccelerat\w* (?:of|is) \("#) else { return nil }
                    let force = vectors.dropFirst().reduce(vectors[0], +), a = force.times(Paper.worked(.one / mass))
                    var steps = vectors.count > 1 ? [Step("Add the forces", "Add the i parts and the j parts.", [MathLine(.symbol("F"), force.expr)])] : []
                    steps.append(Step("Use F = ma", "Divide the force by the mass, part by part.", [MathLine(.symbol("a"), .multiply([.power(n(mass), .minusOne), .add([force.expr])]), a.expr)]))
                    return isSize ? told("magnitude of the acceleration", a.size, "m/s²", steps + [sizeStep("a", a)]) : told("acceleration", a, steps, unit: "m/s²")
                }
                guard ask.take(#"\b(?:the )?(?:force|F)\b(?: acting(?: on \w+(?: \w+)?)?)?"#) != nil, vectors.count == 1, question.has(#"\baccelerat"#), isDone(ask, story) else { return nil }
                let force = vectors[0].times(mass)
                let steps = [Step("Use F = ma", "Multiply the acceleration by the mass, part by part.", [MathLine(.symbol("F"), .multiply([n(mass), .add([vectors[0].expr])]), force.expr)])]
                return isSize ? told("magnitude of the force", force.size, "N", steps + [sizeStep("F", force)]) : told("force", force, steps, unit: "N")
            }

            // v = u + at, and where it is after a time.
            if named.contains(where: { $0.name == "u" }), named.contains(where: { $0.name == "a" }), named.count == 2, loose.isEmpty, let u = named.first(where: { $0.name == "u" })?.vector, let a = named.first(where: { $0.name == "a" })?.vector, let t = value("t") {
                story.drop(#"(?-i:\bv ?= ?u ?\+ ?at\b)"#); ask.drop(#"(?:using |use )?(?-i:\bv ?= ?u ?\+ ?at\b)"#)
                if ask.take(#"(?-i:\bv\b)"#) != nil, isDone(ask, story) {
                    let v = u + a.times(t)
                    let steps = [Step("Use v = u + at", "Multiply each part of a by t, then add the i parts and the j parts.", [MathLine(.symbol("v"), .add([u.expr, .multiply([n(t), .add([a.expr])])]), v.expr)])]
                    return isSize ? told("|v|", v.size, "m/s", steps + [sizeStep("v", v)]) : told("v", v, steps)
                }
                return nil
            }
            if question.has(#"\bvelocit"#), question.has(#"\bacceler"#), all.count == 2, named.isEmpty, !question.has(#"\bforce|\bposition\b|\bkg\b"#) {
                let isAcceleration = ask.take(#"\b(?:the |its )?acceleration\b(?: (?:vector )?of (?:the \w+|P))?"#) != nil
                if isAcceleration {
                    // From one velocity to the other in a time.
                    guard question.text.range(of: #"\bacceler\w*[^.]*[ij]\)"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
                    var time: Expr?
                    if story.take(#"\b(?:at |when )?(?:time )?t ?= ?0(?: s)?\b(?!\.)"#) != nil, let m = story.take(#"\b(?:at |when )?(?:time )?t ?= ?\#(PaperText.number)(?: s)?\b"#) { time = PaperText.value(m[1]) }
                    else if let m = story.take(#"\b(?:after|in|over|for) (?:a (?:time|period) of )?\#(PaperText.number) s\b(?: later)?|\b\#(PaperText.number) s later\b"#) { time = PaperText.value(m[1].isEmpty ? m[2] : m[1]) }
                    story.drop(#"\bchanges?\b|\bbecomes?\b|\bincreases?\b|\buniform(?:ly)?\b|\baccelerates\b"#)
                    guard let time, Paper.size(time) > 0, isDone(ask, story) else { return nil }
                    let change = all[1] - all[0], a = change.times(Paper.worked(.one / time))
                    let steps = [Step("Change in velocity ÷ time", "The new velocity less the old one, part by part.", [MathLine(.symbol("a"), .multiply([.power(n(time), .minusOne), .add([change.expr])]), a.expr)])]
                    return isSize ? told("magnitude of the acceleration", a.size, "m/s²", steps + [sizeStep("a", a)]) : told("acceleration", a, steps, unit: "m/s²")
                }
                // Which is which goes by the word nearest before it.
                let words = question.text.matches(#"\b(?:acceleration|accelerates|velocity)\b(?=[^.]{0,30}?\(?-?\d*[ij]\b)|\b(?:acceleration|velocity)\b(?=[^.]{0,14}\()"#).map { $0.lowercased().hasPrefix("acc") }
                guard words.count == 2, words[0] != words[1] else { return nil }
                let a = words[0] ? all[0] : all[1], u = words[0] ? all[1] : all[0]
                _ = story.take(#"\b(?:at |when )?(?:time )?t ?= ?0(?: s)?\b(?!\.)"#)
                guard let t = seconds() else { return nil }
                let isSpeed = ask.take(#"\b(?:the |its )?speed\b(?: of (?:the \w+|P))?"#) != nil
                guard isSpeed || ask.take(#"\b(?:the |its )?velocity\b(?: (?:vector )?of (?:the \w+|P))?"#) != nil else { return nil }
                story.drop(#"\bacceleration\b|\baccelerates\b|\buniform\b"#)
                guard isDone(ask, story) else { return nil }
                let v = u + a.times(t), steps = [Step("Use v = u + at", "Multiply each part of a by t, then add the i parts and the j parts.", [MathLine(.symbol("v"), .add([u.expr, .multiply([n(t), .add([a.expr])])]), v.expr)])]
                return isSpeed || isSize ? told("speed", v.size, "m/s", steps + [sizeStep("v", v)]) : told("velocity", v, steps, unit: "m/s")
            }
            if let found = atSteadyVelocity(all, ask, story, isSize: isSize) { return found }
            // Two of these are asked in the same words as others, and mustn't be taken for those.
            if question.has(#"\bmid-?point\b"#) { return midpoint(all, ask, story) }
            if question.has(#"\bequilibrium\b"#), !question.has(#"\bresultant\b"#) { return balancing(all, ask, story, isSize: isSize) }

            // A to B from their position vectors.
            if question.has(#"\bposition vectors?\b"#), all.count == 2, named.isEmpty || named.allSatisfy({ $0.name.hasPrefix("O") || $0.name.count == 1 }) {
                let order = question.text.matches(#"(?<![A-Za-z])[A-Z](?= (?:has|have|and|is|with)\b| ?=)"#)
                let names = question.text.matches(#"(?<=points? )[A-Z](?= )|(?<![A-Za-z])[A-Z](?= has position)|(?<=and )[A-Z](?= ha)"#)
                let first = names.first ?? order.first ?? "A"
                guard let m = ask.take(#"\b(?:the )?(?:vector )?(?-i:([A-Z])([A-Z]))\b|\b(?:the )?distance (?:between|from) (?-i:([A-Z])) (?:and|to) (?-i:([A-Z]))"#) else { return nil }
                let P = m[1].isEmpty ? m[3] : m[1], Q = m[2].isEmpty ? m[4] : m[2]
                let isDistance = ask.take(#"\b(?:the )?(?:exact )?distance\b"#) != nil || !m[3].isEmpty || isSize
                let isUnit = ask.take(#"\b(?:a |the )?unit vector\b(?: in the (?:same )?direction of| parallel to)?"#) != nil
                guard !(isUnit && isDistance) else { return nil }
                guard P != Q, P == first || Q == first, isDone(ask, story) else { return nil }
                let v = P == first ? all[1] - all[0] : all[0] - all[1]
                let from = P == first ? all[0] : all[1], to = P == first ? all[1] : all[0]
                let steps = [Step("Take where it starts from where it ends", "\(P)\(Q) is the position of \(Q) less the position of \(P).", [MathLine(.symbol("\(P)\(Q)"), .add([.add([to.expr]), .multiply([.minusOne, .add([from.expr])])]), v.expr)])]
                if isUnit {
                    guard Paper.size(v.square) > 0 else { return nil }
                    let unit = v.times(Paper.worked(.one / v.size))
                    return told("unit vector", unit, steps + [sizeStep("\(P)\(Q)", v), Step("Divide by the size", "A unit vector has a size of 1.", [MathLine(.multiply([.power(v.size, .minusOne), .add([v.expr])]), unit.expr)])])
                }
                return isDistance ? told("distance \(P)\(Q)", v.size, nil, steps + [sizeStep("\(P)\(Q)", v)]) : told("\(P)\(Q)", v, steps)
            }

            // Forces added up.
            if ask.take(#"\b(?:the )?(?:single )?resultant(?: force| of (?:the|these) (?:\w+ )?forces?| of these)?\b|\b(?:the )?(?:sum|total) (?:of )?(?:the |these )?(?:forces?|vectors?)\b"#) != nil {
                guard all.count >= 2, isDone(ask, story), !question.has(#"\bresultant (?:force )?(?:is|of) \("#) else { return nil }
                let total = all.dropFirst().reduce(all[0], +)
                let steps = [Step("Add the forces", "Add the i parts, then the j parts.", [MathLine(.symbol("R"), .add(all.map(\.expr)), total.expr)])]
                if isSize { return told("magnitude of the resultant", total.size, question.has(#"\bforces?\b"#) ? "N" : nil, steps + [sizeStep("R", total)]) }
                return told("resultant", total, steps, unit: question.has(#"\bforces?\b"#) ? "N" : nil)
            }

            // One vector, named or not, or a sum of the named ones.
            var target: (Vector, String)?, lead: [Step] = []
            if all.count == 1 {
                target = named.first.map { ($0.vector, $0.name) } ?? (all[0], Format.text(all[0].expr))
                if let name = named.first?.name { ask.drop(#"(?<![A-Za-z])(?-i:\#(name))(?![A-Za-z])"#) }
            } else if loose.isEmpty, let m = ask.take(#"(?<![A-Za-z])(?-i:-? ?\(?\d*(?:\.\d+|/\d+)? ?\(?(?:[a-z]|[A-Z]{2})(?: ?[-+] ?\d*(?:\.\d+|/\d+)? ?\(?(?:[a-z]|[A-Z]{2})\)?)*\)?)(?![A-Za-z])"#), let found = combined(m[0]) {
                target = found
                if !named.contains(where: { $0.name == found.1 }) { lead = [sumStep(found.1, found.0)] }
            }
            guard let (v, name) = target else { return nil }
            if isSize { guard isDone(ask, story) else { return nil }; return told("|\(name)|", v.size, nil, lead + [sizeStep(name, v)]) }
            if ask.take(#"\b(?:the )?speed\b(?: of (?:the \w+|P|Q))?|\bhow fast\b"#) != nil {
                // (Its direction too is a second question.)
                guard isDone(ask, story), question.has(#"\bvelocity\b"#), !question.has(#"\bdirection\b"#) else { return nil }
                return told("speed", v.size, "m/s", lead + [Step("Find the size of the velocity", "That's the speed. " + sizeStep("v", v).explanation, sizeStep("v", v).lines)])
            }
            if ask.take(#"\b(?:a |the )?unit vector\b(?: in the (?:same )?direction of| parallel to)?"#) != nil {
                guard isDone(ask, story), Paper.size(v.square) > 0 else { return nil }
                let unit = v.map { Paper.worked($0 / v.size) }
                return told("unit vector", unit, lead + [sizeStep(name, v), Step("Divide by the size", "A unit vector has a size of 1.", [MathLine(.multiply([.power(v.size, .minusOne), .add([v.expr])]), unit.expr)])])
            }
            guard v.k == .zero else { return nil }
            let i = Paper.size(v.i), j = Paper.size(v.j)
            if isBearing {
                // Clockwise from north, with i east and j north.
                guard question.has(#"\beast\b.{0,30}\bnorth\b"#), isDone(ask, story) else { return nil }
                var bearing = atan2(i, j) * 180 / .pi
                if bearing < 0 { bearing += 360 }
                return Paper.told("bearing", .number(.real(bearing)), unit: "°", decimals: true, lead + [angleStep(v), Step("Turn it into a bearing", "Clockwise from north, which is j.", [MathLine(.number(.real((bearing * 100).rounded() / 100)), suffix: "°")])], text: input)
            }
            if ask.take(#"\b(?:the )?(?:acute )?(?:angle|direction)\b"#) != nil {
                let toJ = ask.take(#"\b(?:the )?(?:(?:unit )?vector j|j(?:-direction)?|positive y-axis|y-axis|vertical|vector j)\b"#) != nil
                let toI = ask.take(#"\b(?:the )?(?:(?:unit )?vector i|i(?:-direction)?|(?:positive )?x-axis|horizontal|vector i)\b"#) != nil
                ask.drop(#"\b(?:between|makes?|made|and|positive|below|above)\b"#)
                guard toI != toJ, isDone(ask, story) else { return nil }
                let size = toI ? abs(angle(v)) : acos(j / (i * i + j * j).squareRoot()) * 180 / .pi
                var steps = lead + [angleStep(v)]
                if toJ { steps.append(Step("Measure it from j instead", "i and j are at 90°.", [MathLine(.number(.real((size * 100).rounded() / 100)), suffix: "°")])) }
                return Paper.told("angle", .number(.real(size)), unit: "°", decimals: true, note: toI && j < 0 ? "It points below i." : nil, steps, text: input)
            }
            // The sum itself: "Find 2a − b", "(3i + j) + 3(2i − 4j)".
            ask.drop(#"^ ?(?:\w{1,2} ?=)|\b(?:in terms of i and j|in the form|as a (?:single )?vector|(?:the )?value of)\b"#)
            guard isDone(ask, story) else { return nil }
            if lead.isEmpty {
                guard let written = loose.first?.text ?? named.first?.text, all.count == 1, written.range(of: #"\(.*[ij].*\).*[-+].*[ij]|[ij].*[ij].*[ij]"#, options: .regularExpression) != nil else { return nil }
                lead = [Step("Add the i parts and the j parts", "Keep them apart: i goes with i, and j goes with j.", [MathLine(.symbol(written.replacingOccurrences(of: "-", with: "−")), v.expr)])]
            }
            return told(name, v, lead)
        }

        /// So many times as long as the unit vector that way.
        private func scaled(_ v: Vector, _ name: String, to size: Expr) -> Problem? {
            var left = ask
            left.drop(#"\b(?:a |the )?vector (?:of|with) magnitude \#(PaperText.number)(?: (?:units|N|mps))?,? (?:which is |that is |and )?(?:in the (?:same )?direction of|parallel to|in the direction)\b"#)
            guard Paper.size(v.square) > 0, isDone(left, story) else { return nil }
            let by = Paper.worked(size / v.size), result = v.times(by)
            return told("vector", result, [sizeStep(name, v), Step("Make it \(Paper.text(size)) long", "Divide by its size, then multiply by \(Paper.text(size)).", [MathLine(.multiply([n(size), .power(v.size, .minusOne), .add([v.expr])]), result.expr)])])
        }

        private func sumStep(_ name: String, _ v: Vector) -> Step {
            var line = name.replacingOccurrences(of: "-", with: "−")
            for one in named.sorted(by: { $0.name.count > $1.name.count }) { line = line.replacingOccurrences(of: one.name, with: "⟦\(one.name)⟧") }
            for one in named { line = line.replacingOccurrences(of: "⟦\(one.name)⟧", with: "(" + Format.text(one.vector.expr) + ")") }
            return Step("Put the vectors in", "Then add the i parts and the j parts.", [MathLine(.symbol(name.replacingOccurrences(of: "-", with: "−")), .symbol(line)), MathLine(.symbol(name.replacingOccurrences(of: "-", with: "−")), v.expr)])
        }

        private func angleStep(_ v: Vector) -> Step {
            let i = Paper.worked(Paper.size(v.i) < 0 ? -v.i : v.i), j = Paper.worked(Paper.size(v.j) < 0 ? -v.j : v.j)
            let acute = atan2(Paper.size(j), Paper.size(i)) * 180 / .pi
            return Step("Use tan for the angle with i", "The j part is opposite it, the i part next to it.", [MathLine(.symbol("tan θ"), .multiply([n(j), .power(n(i), .minusOne)])), MathLine(parts: [.symbol("θ"), .number(.real((acute * 100).rounded() / 100))], relation: "≈", suffix: "°")])
        }

        // MARK: Letters to find

        private func unknowns(_ all: [Vector], _ given: PaperText, _ before: PaperText) -> Problem? {
            var ask = given, story = before
            let letters = all.reduce(into: Set<String>()) { $0.formUnion($1.letters) }
            guard (1...2).contains(letters.count) else { return nil }
            for letter in letters { guard ask.take(#"(?:\b(?:the )?(?:values? of )?(?:the (?:constants?|scalars?) )?)?(?<![A-Za-z])(?-i:\#(letter))(?![A-Za-z])"#) != nil else { return nil } }
            story.drop(#"\b(?:where|and) (?-i:[a-z])(?: and (?-i:[a-z]))? (?:is|are) (?:a )?(?:positive |negative )?constants?\b|\bconstants?\b"#)
            ask.drop(#"\bvalues?\b"#)
            if question.has(#"\bequilibrium\b|\bresultant (?:force )?(?:is|of) zero\b"#), all.count >= 2 {
                story.drop(#"\b(?:in )?equilibrium\b|\bresultant\b|\bzero\b"#)
                guard isDone(ask, story) else { return nil }
                let i = Paper.worked(.add(all.map(\.i))), j = Paper.worked(.add(all.map(\.j)))
                var steps = [Step("In equilibrium the forces add up to nothing", "So the i parts add to 0, and the j parts add to 0.", [MathLine(i, .zero), MathLine(j, .zero)])], found: [String: Expr] = [:]
                for part in [i, j] where !part.symbols.isEmpty {
                    guard part.symbols.count == 1, let letter = part.symbols.first, let solved = GivenFormula.solve(part, .zero, letter, isWanted: true), solved.values.count == 1 else { return nil }
                    found[letter] = solved.values[0]
                }
                guard Set(found.keys) == letters else { return nil }
                let lines = letters.sorted().map { MathLine(.symbol($0), shown(found[$0]!)) }
                steps.append(Step("Solve each one", "Each has only one letter in it.", lines))
                return Paper.told(letters.sorted().joined(separator: " and "), lines, steps, text: input)
            }
            if all.count == 1, letters.count == 1, let letter = letters.first, let m = story.take(#"\b(?:has |with |have |of |and |the )*(?:a )?(?:magnitude|size|modulus|length) (?:of |is |= ?)?(?:the vector )?(?:¦ )?(?:is |= ?)?\#(PaperText.number)\b"#) ?? story.take(#"\| ?(?:[a-z]|¦) ?\| ?= ?\#(PaperText.number)"#), let size = PaperText.value(m[1]) {
                story.drop(#"\bpositive\b|\bnegative\b"#); ask.drop(#"\bpossible\b|\bpositive\b|\bnegative\b|\bexact\b"#)
                guard isDone(ask, story) else { return nil }
                let v = all[0], left = Simplify.run(Simplify.expand(v.i * v.i + v.j * v.j)), right = Paper.worked(size * size)
                guard let squared = solvedBoth(left, right, letter), !squared.isEmpty else { return nil }
                let isPositive = question.has(#"\bpositive\b|\b\#(letter) ?> ?0\b"#), isNegative = question.has(#"\bnegative\b|\b\#(letter) ?< ?0\b"#)
                let kept = squared.filter { isPositive ? Paper.size($0) > 0 : (isNegative ? Paper.size($0) < 0 : true) }
                guard !kept.isEmpty else { return nil }
                let lines = kept.map { MathLine(.symbol(letter), shown($0)) }
                var problem = Paper.told(letter, lines, [Step("Use Pythagoras for the size", "The squares of the parts add up to the size squared.", [MathLine(left, right)]), Step("Solve for \(letter)", "Get \(letter) on its own.", lines)], text: input)
                problem.isTogether = false
                return problem
            }
            if question.has(#"\bresultant\b[^.]*\b(?:parallel to|in the (?:same )?direction (?:of|as))\b|\bresultant\b[^.]*\b(?-i:R)\b.*\b(?-i:R) (?:is|acts)\b[^.]*\bparallel to\b"#), letters.count == 1, let letter = letters.first {
                // The two forces added go the way of the third vector.
                var all = all
                if all.count == 2, let m = story.take(#"\b(?:parallel to|in the (?:same )?direction (?:of|as)) (?:the )?(?:unit )?(?:vector )?(?-i:([ij]))\b"#) { all.append(m[1] == "i" ? Vector(i: .one, j: .zero) : Vector(i: .zero, j: .one)) } else if !named.isEmpty { guard loose.count == 1 else { return nil } }
                guard all.count == 3, all[2].letters.isEmpty, all[0].k == .zero, all[1].k == .zero, all[2].k == .zero else { return nil }
                // (How heavy it is doesn't change which way the force goes.)
                story.drop(#"\bparallel\b|\bresultant\b|\bsame\b|\b(?:of )?mass \#(PaperText.number) kg\b|\bpositive\b|\bgiven by\b|(?<![A-Za-z])(?-i:[FR])₍?\d?\b"#)
                guard isDone(ask, story) else { return nil }
                let sum = Vector(i: Simplify.run(.add([all[0].i, all[1].i])), j: Simplify.run(.add([all[0].j, all[1].j]))), way = all[2]
                guard let solved = GivenFormula.solve(Paper.worked(sum.i * way.j), Paper.worked(sum.j * way.i), letter, isWanted: true), solved.values.count == 1 else { return nil }
                return Paper.told(letter, solved.values[0], unit: nil, decimals: decimals, name: letter, [Step("Add the forces", "Add the i parts, then the j parts.", [MathLine(.symbol("R"), sum.expr)]), Step("Parallel vectors are multiples of each other", "So the i part over the j part is the same for both.", [MathLine(.multiply([n(sum.i), .power(n(way.i), .minusOne)]), .multiply([n(sum.j), .power(n(way.j), .minusOne)]))].filter { _ in way.i != .zero && way.j != .zero })] + solved.steps, text: input)
            }
            guard question.has(#"\bparallel\b"#), all.count == 2, letters.count == 1, let letter = letters.first else { return nil }
            story.drop(#"\bparallel\b"#); ask.drop(#"\bparallel\b"#)
            guard isDone(ask, story) else { return nil }
            // Parallel: the i parts and j parts are in the same proportion.
            let left = Paper.worked(all[0].i * all[1].j), right = Paper.worked(all[0].j * all[1].i)
            guard let solved = GivenFormula.solve(left, right, letter, isWanted: true), solved.values.count == 1 else { return nil }
            func ratio(_ v: Vector) -> Expr { .multiply([n(v.i), .power(n(v.j), .minusOne)]) }
            return Paper.told(letter, solved.values[0], unit: nil, decimals: decimals, name: letter, [Step("Parallel vectors are multiples of each other", "So the i part over the j part is the same for both.", [MathLine(ratio(all[0]), ratio(all[1]))]), Step("Multiply across", "Each top times the other side's bottom.", [MathLine(left, right)])] + solved.steps, text: input)
        }

        /// Both answers of a quadratic in one letter, the bigger first.
        private func solvedBoth(_ left: Expr, _ right: Expr, _ letter: String) -> [Expr]? {
            func at(_ x: Expr) -> Expr { Paper.worked(left.substituting(letter, with: x) - right) }
            let c = at(.zero), a = Paper.worked((at(.one) + at(.minusOne)) * .half - c), b = Paper.worked((at(.one) - at(.minusOne)) * .half)
            guard Paper.size(a) != 0, abs(Paper.size(at(.integer(3))) - (9 * Paper.size(a) + 3 * Paper.size(b) + Paper.size(c))) < 1e-9 else { return nil }
            let D = Paper.worked(b * b - .integer(4) * a * c)
            guard Paper.size(D) >= 0 else { return nil }
            let root = D.squareRoot(), found = [Paper.worked((root - b) / (.two * a)), Paper.worked((-root - b) / (.two * a))].sorted { Paper.size($0) > Paper.size($1) }
            return found[0] == found[1] ? [found[0]] : found
        }

        // MARK: Moving at a steady velocity, and other single steps

        private static let clock = #"\b(?:at |by )?(?:(noon|midday|midnight)|(\d{1,2})(?:[:.](\d\d))? ?(am|pm)|(\d{1,2})[:.](\d\d)|(\d\d)(\d\d) hours)(?!\w|\.\d)"#
        /// Minutes after midnight.
        private static func minutes(_ m: [String]) -> Int? {
            if !m[1].isEmpty { return m[1].lowercased() == "midnight" ? 0 : 720 }
            if let hour = Int(m[2]) { return (1...12).contains(hour) ? (hour % 12 + (m[4].lowercased() == "pm" ? 12 : 0)) * 60 + (Int(m[3]) ?? 0) : nil }
            guard let hour = Int(m[5]) ?? Int(m[7]), let minute = Int(m[6]) ?? Int(m[8]), hour < 24, minute < 60 else { return nil }
            return hour * 60 + minute
        }

        /// Where it is after a time, from where it was and a velocity that doesn't change. By the clock where that's how the times are said.
        private func atSteadyVelocity(_ all: [Vector], _ given: PaperText, _ before: PaperText, isSize: Bool) -> Problem? {
            guard question.has(#"\b(?:constant|uniform|steady) velocity\b|\bvelocity (?:is )?constant\b"#) || question.has(#"\bkmph\b"#) && question.has(#"\bvelocity\b"#), !question.has(#"\bacceler|\bforces?\b|\bcurrent\b|\bwind\b"#), all.count == 2 else { return nil }
            var ask = given, story = before
            // Which vector is which goes by the words before it.
            let start = #" ?(?:(?:is|of|=|with|vector|is given by|(?-i:[a-zA-Z])) ?)*[-( ]*[\d.]*[ij](?![a-z])"#
            let text = question.text, options: String.CompareOptions = [.regularExpression, .caseInsensitive]
            guard let moves = text.range(of: #"\bvelocity(?: vector)?(?: of (?:the \w+|(?-i:[A-Z])))?"# + start, options: options),
                  let stands = text.range(of: #"\bposition(?: vector)?(?: of (?:the \w+|(?-i:[A-Z])))?"# + start, options: options) ?? text.range(of: #"\b(?:starts?|at|from|through)(?: the)?(?: point)?"# + start, options: options), !moves.overlaps(stands) else { return nil }
            let isFirst = stands.lowerBound < moves.lowerBound, from = isFirst ? all[0] : all[1], velocity = isFirst ? all[1] : all[0]
            // How long.
            let hourly = question.has(#"\bkmph\b"#)
            var time: Expr?
            if let one = story.take(Self.clock) {
                guard hourly, let two = ask.take(Self.clock), let a = Self.minutes(one), let b = Self.minutes(two), b > a else { return nil }
                time = Rational.make(b - a, 60).map { .number(.exact($0)) }
            } else {
                story.drop(#"\b(?:at |when )?(?:time )?t ?= ?0(?: s| hours)?\b(?!\.)|\binitially\b"#)
                let unit = hourly ? "(?: hours?)" : "(?: s)"
                if let m = ask.take(#"\b(?:when |at |after )?(?:time )?t ?= ?\#(PaperText.number)\#(unit)?(?!\w|\.\d)"#) ?? ask.take(#"\b(?:after|in) \#(PaperText.number)\#(unit)\b"#) ?? ask.take(#"\b\#(PaperText.number)\#(unit) later\b"#) ?? story.take(#"\bafter \#(PaperText.number)\#(unit)\b"#) { time = PaperText.value(m[1]) }
            }
            guard let time, let wanted = ask.take(#"\b(?:the |its )?(?:new )?(?:position vector|position)\b(?: of (?:the \w+|(?-i:[A-Z])))?|\b(?:the |its )?distance (?:of (?:the \w+|(?-i:[A-Z])) )?from (?:the origin|(?-i:O))\b|\bhow far (?:is )?(?:it|the \w+|(?-i:[A-Z])) (?:is )?from (?:the origin|(?-i:O))\b"#) else { return nil }
            story.drop(#"\bmoves\b|\bto (?:a|the) (?:port|harbour|lighthouse|fixed origin)\b|\b(?:port|harbour|lighthouse)\b|\bconstant\b|\bO\b"#)
            guard isDone(ask, story) else { return nil }
            let isFar = wanted[0].range(of: #"distance|how far"#, options: options) != nil || isSize
            let r = from + velocity.times(time)
            let steps = [Step("Use r = r₀ + vt", "Where it starts, plus the velocity times the time." + (hourly ? " The time is \(Paper.text(time)) hours." : ""), [MathLine(.symbol("r"), .add([from.expr, .multiply([n(time), .add([velocity.expr])])]), r.expr)])]
            return isFar ? told("distance", r.size, hourly ? "km" : "m", steps + [sizeStep("r", r)]) : told("position vector", r, steps, unit: hourly ? "km" : nil)
        }

        /// Half-way between two points.
        private func midpoint(_ all: [Vector], _ given: PaperText, _ before: PaperText) -> Problem? {
            var ask = given
            guard question.has(#"\bposition vectors?\b"#), all.count == 2, ask.take(#"\b(?:the )?position vector of (?:the )?(?:mid-?point|(?-i:[A-Z]), the mid-?point,?)(?: (?-i:[A-Z]))? of (?:the line )?(?-i:[A-Z]{2})\b|\b(?:the )?position vector of (?:the )?mid-?point\b"#) != nil, isDone(ask, before) else { return nil }
            let v = (all[0] + all[1]).times(.half)
            return told("position vector", v, [Step("Add the two position vectors and halve", "The midpoint is the average of the ends.", [MathLine(.symbol("m"), .multiply([.half, .add([.add([all[0].expr]), .add([all[1].expr])])]), v.expr)])])
        }

        /// When it's moving parallel to i, or to j: the other part of the velocity is nothing.
        private func turned(_ all: [Vector], _ given: PaperText, _ before: PaperText) -> Problem? {
            guard question.has(#"\bconstant acceleration\b|\buniform acceleration\b"#), question.has(#"\bvelocity\b"#), all.count == 2, named.isEmpty else { return nil }
            var ask = given, story = before
            guard let m = ask.take(#"\b(?:the )?(?:time|value of t)(?: at which| when| that)? (?:the )?(?:velocity of )?(?:P|it|the \w+|its velocity)? ?(?:is )?(?:moving |travelling )?(?:in a direction )?parallel to (?:the vector )?(?-i:([ij]))\b|\bwhen (?:P|it|the \w+) is (?:moving |travelling )?parallel to (?:the vector )?(?-i:([ij]))\b"#) else { return nil }
            let words = question.text.matches(#"\b(?:acceleration|velocity)\b(?=(?: (?:vector|of|is|=|the|\w+))*? ?[-( ]*[\d.]*[ij](?![a-z]))"#).map { $0.lowercased().hasPrefix("acc") }
            guard words.count == 2, words[0] != words[1] else { return nil }
            let a = words[0] ? all[0] : all[1], u = words[0] ? all[1] : all[0], isAlongI = (m[1].isEmpty ? m[2] : m[1]) == "i"
            story.drop(#"\b(?:at |when )?(?:time )?t ?= ?0(?: s)?\b(?!\.)|\bacceleration\b|\binitially\b|\buniform\b"#)
            let start = isAlongI ? u.j : u.i, change = isAlongI ? a.j : a.i
            guard isDone(ask, story), change != .zero else { return nil }
            let t = Paper.worked(.zero - start / change)
            guard Paper.size(t) > 0 else { return nil }
            let v = Vector(i: Simplify.run(.add([u.i, .multiply([a.i, .symbol("t")])])), j: Simplify.run(.add([u.j, .multiply([a.j, .symbol("t")])])))
            return told("time", t, "seconds", [Step("Use v = u + at", "Collect the i parts and the j parts.", [MathLine(.symbol("v"), .add([.multiply([.add([v.i]), .symbol("i")]), .multiply([.add([v.j]), .symbol("j")])]))]), Step("Parallel to \(isAlongI ? "i" : "j") means no \(isAlongI ? "j" : "i") part", "", [MathLine(isAlongI ? v.j : v.i, .zero), MathLine(.symbol("t"), n(t))])])
        }

        /// The force that isn't known, where they balance: it undoes the others.
        private func balancing(_ all: [Vector], _ given: PaperText, _ before: PaperText, isSize: Bool) -> Problem? {
            var ask = given, story = before
            guard question.has(#"\bforces?\b"#), all.allSatisfy({ $0.letters.isEmpty }), let m = ask.take(#"^ ?(?:the )?(?:(?:third|fourth|other|unknown|missing) force|(?:force )?(?-i:([F-HP-T](?:₍?\d)?)))(?!\w)"#) else { return nil }
            let letter = m[1].isEmpty ? "F" : m[1].replacingOccurrences(of: "₍", with: "")
            // (It has to be one of those acting, with nothing said about it.)
            if !m[1].isEmpty { guard !named.contains(where: { $0.name == letter }), story.take(#"(?<![A-Za-z])(?-i:\#(m[1]))(?![A-Za-z0-9])(?: N)?"#) != nil else { return nil } }
            story.drop(#"\b(?:in )?equilibrium\b|\b(?:third|fourth|other|another|unknown)\b"#)
            guard isDone(ask, story) else { return nil }
            let total = all.dropFirst().reduce(all[0], +), F = total.times(.minusOne)
            let steps = [Step("In equilibrium the forces add up to nothing", "So the last one undoes the others.", [MathLine(.add(all.map { .add([$0.expr]) } + [.symbol(letter)]), .zero)]), Step("Add the others and change the signs", "", [MathLine(.symbol(letter), .multiply([.minusOne, .add([total.expr])]), F.expr)])]
            return isSize ? told("magnitude of \(letter)", F.size, "N", steps + [sizeStep(letter, F)]) : told(letter, F, steps, unit: "N")
        }

        // MARK: Functions of t

        /// r, v or a as a vector with t in it.
        private func moving(_ given: PaperText, _ before: PaperText, isSize: Bool) -> Problem? {
            guard named.count + loose.count == 1, let v = named.first?.vector ?? loose.first?.vector, v.letters == ["t"], v.k == .zero else { return nil }
            var ask = given, story = before
            let name = named.first?.name
            // Which of the three it is: by its letter, or by what it's called.
            let called: String
            switch name {
            case "r"?, "s"?, "x"?: called = "r"
            case "v"?: called = "v"
            case "a"?: called = "a"
            case nil: called = question.has(#"\bposition vector\b[^.]*¦|\bposition vector (?:of|at|r)"#) ? "r" : ""
            default: return nil
            }
            var t: Expr?
            for part in 0..<2 {
                var one = part == 0 ? story : ask
                if t == nil, let m = one.take(#"\b(?:when |at |time |where )?(?-i:t) ?= ?\#(PaperText.number)(?: s\b)?"#) ?? one.take(#"\bafter \#(PaperText.number) s\b"#) { t = PaperText.value(m[1]) }
                if part == 0 { story = one } else { ask = one }
            }
            story.drop(#"\b(?:at )?time (?-i:t)(?: s\b)?|\b(?-i:t) s\b|\b(?-i:t)\b|\bmetres\b|\bseconds\b"#)
            // (Angles that change with time are in radians.)
            func at(_ v: Vector, _ t: Expr) -> Vector {
                v.map { part in
                    let value = MathSettings.$angles.withValue(.radians) { Simplify.run(part.substituting("t", with: t)) }
                    return value.containsTrig ? .number(.real(MathSettings.$angles.withValue(.radians) { value.evaluate() } ?? .nan)) : Paper.worked(value)
                }
            }
            func rate(_ v: Vector) -> Vector? {
                let i = MathSettings.$angles.withValue(.radians) { Calculus.derivative(v.i, "t") }, j = MathSettings.$angles.withValue(.radians) { Calculus.derivative(v.j, "t") }
                return Vector(i: Simplify.run(Simplify.expand(i)), j: Simplify.run(Simplify.expand(j)))
            }
            // The value itself: "(2i + 3j) + t(4i − j) when t = 5", "Find r when t = 5".
            var wanted = ""
            if ask.take(#"\b(?:the )?(?:magnitude of the )?acceleration\b(?: vector)?(?: of (?:the \w+|P))?|(?<![A-Za-z])(?-i:a)(?![A-Za-z])"#) != nil { wanted = "a" }
            else if ask.take(#"\b(?:the )?velocity\b(?: vector)?(?: of (?:the \w+|P))?|(?<![A-Za-z])(?-i:v)(?![A-Za-z])"#) != nil { wanted = "v" }
            else if ask.take(#"\b(?:the )?speed\b(?: of (?:the \w+|P))?"#) != nil { wanted = "speed" }
            else if ask.take(#"\b(?:the )?(?:position vector|position)\b(?: of (?:the \w+|P))?|(?<![A-Za-z])(?-i:r)(?![A-Za-z])"#) != nil { wanted = "r" }
            ask.drop(#"\bin terms of (?-i:t)\b"#)
            guard isDone(ask, story) else { return nil }
            let isSpeed = wanted == "speed"
            let target = isSpeed ? "v" : (wanted.isEmpty ? called : wanted)
            guard !(called.isEmpty && !wanted.isEmpty) else { return nil }
            var steps: [Step] = [], current = v, letter = called
            let order = ["r", "v", "a"]
            if !called.isEmpty, let from = order.firstIndex(of: called), let to = order.firstIndex(of: target) {
                guard to >= from else { return nil }
                for next in order[from..<to].indices {
                    guard let changed = rate(current) else { return nil }
                    current = changed; letter = order[next + 1]
                    steps.append(Step(letter == "v" ? "Velocity is the rate of change of position" : "Acceleration is the rate of change of velocity", "Differentiate each part with respect to t.", [MathLine(.symbol(letter), current.expr)]))
                }
            }
            let unit = ["r": "m", "v": "m/s", "a": "m/s²"][letter]
            let label = letter.isEmpty ? "value" : ["r": "position vector", "v": isSpeed ? "speed" : "velocity", "a": "acceleration"][letter]!
            guard let t else {
                guard !isSpeed, !isSize, !steps.isEmpty else { return nil }
                return told(label, current, steps)
            }
            let value = at(current, t)
            guard value.letters.isEmpty else { return nil }
            steps.append(Step("Put in t = \(Paper.text(t))", "Put it in place of every t, then work out each part.", [letter.isEmpty ? MathLine(value.expr) : MathLine(.symbol(letter), value.expr)]))
            if isSpeed || isSize { return told(isSpeed ? "speed" : "magnitude", value.size, unit, steps + [sizeStep(letter, value)]) }
            return told(label, value, steps)
        }
    }
}
