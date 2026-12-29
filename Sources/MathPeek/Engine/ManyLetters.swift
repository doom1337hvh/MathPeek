import Foundation

/// A sum of terms in any number of letters, 3x²y − 4xy + 7, with exact numbers in front. For what a
/// polynomial in one letter can't do: factorising x² + 5xy + 6y² and ab + ac + 2b + 2c, cancelling
/// (x² − y²)/(x + y), and putting a formula over one denominator.
struct ManyLetters: Equatable {
    /// The letters of a term with their powers, x²y as [x: 2, y: 1]. A number has none.
    typealias Letters = [String: Int]
    private(set) var terms: [Letters: Rational]

    static let zero = ManyLetters(terms: [:])
    static let one = ManyLetters(number: Rational(1))

    init(terms: [Letters: Rational]) { self.terms = terms.filter { !$0.value.isZero } }
    init(number: Rational) { self.init(terms: [[:]: number]) }
    init(letter: String) { self.init(terms: [[letter: 1]: Rational(1)]) }

    /// Nil unless `expr` is made of letters, exact numbers, +, −, × and whole powers. (π is kept as a letter of its own.)
    init?(_ expr: Expr) {
        guard let (top, bottom) = Self.fraction(expr), let number = bottom.number, let flipped = Rational(1) / number, let scaled = top.scaled(by: flipped) else { return nil }
        self = scaled
    }

    var isZero: Bool { terms.isEmpty }
    var number: Rational? {
        if terms.isEmpty { return Rational(0) }
        return terms.count == 1 ? terms[[:]] : nil
    }
    var letters: Set<String> { Set(terms.keys.flatMap(\.keys)) }
    func degree(in letter: String) -> Int { terms.keys.map { $0[letter] ?? 0 }.max() ?? 0 }
    /// The most letters multiplied together in any term.
    var degree: Int { terms.keys.map { $0.values.reduce(0, +) }.max() ?? 0 }

    var expr: Expr {
        let parts = terms.map { letters, number -> Expr in
            Simplify.multiply([.number(.exact(number))] + letters.sorted { $0.key < $1.key }.map { Simplify.power($0.key == "π" ? .pi : .symbol($0.key), .integer($0.value)) })
        }
        return Simplify.add(parts.sorted { Format.text($0) < Format.text($1) })
    }

    // MARK: Sums and products (nil where a number gets too big to hold)

    func plus(_ other: ManyLetters) -> ManyLetters? {
        var result = terms
        for (letters, number) in other.terms {
            guard let sum = (result[letters] ?? Rational(0)) + number else { return nil }
            result[letters] = sum
        }
        return ManyLetters(terms: result)
    }

    func scaled(by number: Rational) -> ManyLetters? {
        var result: [Letters: Rational] = [:]
        for (letters, own) in terms {
            guard let product = own * number else { return nil }
            result[letters] = product
        }
        return ManyLetters(terms: result)
    }

    var negated: ManyLetters { ManyLetters(terms: terms.mapValues(\.negated)) }
    func minus(_ other: ManyLetters) -> ManyLetters? { plus(other.negated) }

    func times(_ other: ManyLetters) -> ManyLetters? {
        guard terms.count * other.terms.count <= 4000 else { return nil }
        var result: [Letters: Rational] = [:]
        for (a, m) in terms {
            for (b, n) in other.terms {
                let letters = a.merging(b, uniquingKeysWith: +)
                guard let product = m * n, let sum = (result[letters] ?? Rational(0)) + product else { return nil }
                result[letters] = sum
            }
        }
        return ManyLetters(terms: result)
    }

    func power(_ n: Int) -> ManyLetters? {
        guard n >= 0, n <= 12 else { return nil }
        var result = ManyLetters.one
        for _ in 0..<n { guard let next = result.times(self) else { return nil }; result = next }
        return result
    }

    // MARK: Order, division

    /// The term that comes first when letters are taken in order and higher powers go first.
    private var leading: (letters: Letters, number: Rational)? {
        let order = letters.sorted()
        return terms.max { a, b in
            for letter in order {
                let (m, n) = (a.key[letter] ?? 0, b.key[letter] ?? 0)
                if m != n { return m < n }
            }
            return false
        }.map { ($0.key, $0.value) }
    }

    private static func over(_ a: Letters, _ b: Letters) -> Letters? {
        var result = a
        for (letter, power) in b {
            let left = (result[letter] ?? 0) - power
            guard left >= 0 else { return nil }
            result[letter] = left == 0 ? nil : left
        }
        return result
    }

    /// What `divisor` goes into this exactly, or nil if it leaves something over.
    func divided(by divisor: ManyLetters) -> ManyLetters? {
        guard !divisor.isZero else { return nil }
        // (The same order of letters for both, so that the first terms match.)
        let order = letters.union(divisor.letters).sorted()
        func first(_ of: ManyLetters) -> (Letters, Rational)? {
            of.terms.max { a, b in
                for letter in order { let (m, n) = (a.key[letter] ?? 0, b.key[letter] ?? 0); if m != n { return m < n } }
                return false
            }.map { ($0.key, $0.value) }
        }
        guard let (head, size) = first(divisor) else { return nil }
        var left = self, result = ManyLetters.zero
        for _ in 0..<2000 {
            guard let (letters, number) = first(left) else { return result }
            guard let part = Self.over(letters, head), let share = number / size else { return nil }
            let term = ManyLetters(terms: [part: share])
            guard let more = result.plus(term), let product = term.times(divisor), let rest = left.minus(product) else { return nil }
            result = more
            left = rest
        }
        return nil
    }

    // MARK: What goes into every term

    /// The number that goes into every term, with the sign of the first: 6x − 9 is 3 times 2x − 3.
    var commonNumber: Rational {
        guard !terms.isEmpty else { return Rational(1) }
        var top = 0, bottom = 1
        for number in terms.values {
            top = Rational.gcd(top, abs(number.numerator))
            bottom = Rational.lcm(bottom, number.denominator) ?? bottom
        }
        return Rational.make(top == 0 ? 1 : top, bottom) ?? Rational(1)
    }

    /// Whole numbers with nothing going into all of them, and the first term positive.
    var plain: ManyLetters {
        guard !isZero, let flipped = Rational(1) / commonNumber, let scaled = scaled(by: flipped) else { return self }
        return (scaled.leading?.number.numerator ?? 1) < 0 ? scaled.negated : scaled
    }

    /// What multiplies each power of a letter: x²y + 3x in x is [1: 3, 2: y].
    func coefficients(in letter: String) -> [Int: ManyLetters] {
        var result: [Int: [Letters: Rational]] = [:]
        for (letters, number) in terms {
            var rest = letters
            let power = rest.removeValue(forKey: letter) ?? 0
            result[power, default: [:]][rest] = number
        }
        return result.mapValues { ManyLetters(terms: $0) }
    }

    /// What goes into both, in plain whole numbers: 1 where nothing but a number does.
    static func common(_ a: ManyLetters, _ b: ManyLetters, depth: Int = 0) -> ManyLetters? {
        if a.isZero { return b.plain }
        if b.isZero { return a.plain }
        guard depth < 12 else { return nil }
        if a.number != nil || b.number != nil { return .one }
        let shared = a.letters.intersection(b.letters)
        // A letter in only one of them: what's common goes into everything that multiplies its powers.
        if let lone = a.letters.subtracting(shared).sorted().first {
            var result: ManyLetters? = b
            for part in a.coefficients(in: lone).values { result = result.flatMap { common($0, part, depth: depth + 1) } }
            return result
        }
        if let lone = b.letters.subtracting(shared).sorted().first {
            var result: ManyLetters? = a
            for part in b.coefficients(in: lone).values { result = result.flatMap { common($0, part, depth: depth + 1) } }
            return result
        }
        guard let letter = shared.sorted().min(by: { a.degree(in: $0) + b.degree(in: $0) < a.degree(in: $1) + b.degree(in: $1) }) else { return .one }
        func content(_ of: ManyLetters) -> ManyLetters? {
            var result: ManyLetters? = .zero
            for part in of.coefficients(in: letter).values { result = result.flatMap { common($0, part, depth: depth + 1) } }
            return result
        }
        guard let ca = content(a), let cb = content(b), var p = a.divided(by: ca)?.plain, var q = b.divided(by: cb)?.plain, let outside = common(ca, cb, depth: depth + 1) else { return nil }
        if p.degree(in: letter) < q.degree(in: letter) { swap(&p, &q) }
        // Dividing one by the other and keeping what's left over, till nothing is.
        for _ in 0..<40 {
            if q.isZero { break }
            if q.degree(in: letter) == 0 { return outside }
            var left = p
            let size = q.degree(in: letter)
            guard let head = q.coefficients(in: letter)[size] else { return nil }
            for _ in 0..<40 {
                let degree = left.degree(in: letter)
                guard !left.isZero, degree >= size, let first = left.coefficients(in: letter)[degree] else { break }
                let shift = ManyLetters(terms: degree == size ? [[:]: Rational(1)] : [[letter: degree - size]: Rational(1)])
                guard let up = left.times(head), let down = first.times(shift)?.times(q), let next = up.minus(down) else { return nil }
                left = next
            }
            guard let c = left.isZero ? .one : content(left), let rest = left.divided(by: c) else { return nil }
            (p, q) = (q, rest.plain)
        }
        guard q.isZero else { return nil }
        return outside.times(p)?.plain
    }

    /// The square root, where this is a square: x² + 6xy + 9y² is (x + 3y)².
    var squareRoot: ManyLetters? {
        if isZero { return self }
        guard let first = leading, let root = Self.root(of: first) else { return nil }
        var result = ManyLetters(terms: [root.letters: root.number])
        for _ in 0..<12 {
            guard let square = result.times(result), let left = minus(square) else { return nil }
            if left.isZero { return result }
            guard let next = left.leading, let part = Self.over(next.letters, root.letters), let twice = root.number * Rational(2), let share = next.number / twice,
                  let more = result.plus(ManyLetters(terms: [part: share])), more.terms.count > result.terms.count else { return nil }
            result = more
        }
        return nil
    }

    private static func root(of term: (letters: Letters, number: Rational)) -> (letters: Letters, number: Rational)? {
        guard term.number.numerator > 0, term.letters.values.allSatisfy({ $0 % 2 == 0 }), let top = Rational.exactRoot(term.number.numerator, 2),
              let bottom = Rational.exactRoot(term.number.denominator, 2), let number = Rational.make(top, bottom) else { return nil }
        return (term.letters.mapValues { $0 / 2 }, number)
    }

    // MARK: Fractions

    /// An expression as one thing over another, not yet cancelled. Nil where there's a root, a function or a letter in a power.
    static func fraction(_ expr: Expr) -> (top: ManyLetters, bottom: ManyLetters)? {
        switch expr {
        case .number(let value):
            guard let number = value.rational else { return nil }
            return (ManyLetters(number: number), .one)
        case .symbol(let name): return (ManyLetters(letter: name), .one)
        case .constant(.pi): return (ManyLetters(letter: "π"), .one)
        case .constant, .function: return nil
        case .add(let parts):
            var top = ManyLetters.zero, bottom = ManyLetters.one
            for part in parts {
                guard let (a, b) = fraction(part) else { return nil }
                // (Over the smallest thing both bottoms go into.)
                guard let shared = common(bottom, b), let extra = b.divided(by: shared), let own = bottom.divided(by: shared),
                      let left = top.times(extra), let right = a.times(own), let sum = left.plus(right), let whole = bottom.times(extra) else { return nil }
                top = sum
                bottom = whole
            }
            return (top, bottom)
        case .multiply(let parts):
            var top = ManyLetters.one, bottom = ManyLetters.one
            for part in parts {
                guard let (a, b) = fraction(part), let up = top.times(a), let down = bottom.times(b) else { return nil }
                top = up
                bottom = down
            }
            return (top, bottom)
        case .power(let base, let exponent):
            guard let n = exponent.number?.integer ?? Simplify.run(exponent).number?.integer, abs(n) <= 12, let (a, b) = fraction(base) else { return nil }
            if n < 0, a.isZero { return nil }
            guard let up = (n < 0 ? b : a).power(abs(n)), let down = (n < 0 ? a : b).power(abs(n)) else { return nil }
            return (up, down)
        }
    }

    /// The same fraction with everything cancelled: whole numbers, and the bottom starting positive.
    static func lowest(_ top: ManyLetters, _ bottom: ManyLetters) -> (top: ManyLetters, bottom: ManyLetters)? {
        guard !bottom.isZero else { return nil }
        if top.isZero { return (.zero, .one) }
        guard let shared = common(top, bottom), let a = top.divided(by: shared), let b = bottom.divided(by: shared) else { return nil }
        let plainTop = a.plain, plainBottom = b.plain
        // What's in front: a is some number times its plain self, and so is b.
        guard let m = a.divided(by: plainTop)?.number, let n = b.divided(by: plainBottom)?.number, let scale = m / n,
              let up = plainTop.scaled(by: Rational(scale.numerator)), let down = plainBottom.scaled(by: Rational(scale.denominator)) else { return nil }
        return (up, down)
    }

    // MARK: Factorising

    /// The factors, with a number in front: 2x² − 18y² is 2, x + 3y and x − 3y. A factor that's there twice is in the list twice.
    var factors: (number: Rational, parts: [ManyLetters])? {
        guard !isZero else { return nil }
        if let number { return (number, []) }
        let whole = plain
        guard let front = divided(by: whole)?.number else { return nil }
        // Letters that go into every term.
        var parts: [ManyLetters] = []
        var rest = whole
        for letter in letters.sorted() {
            let lowest = rest.terms.keys.map { $0[letter] ?? 0 }.min() ?? 0
            guard lowest > 0, let next = rest.divided(by: ManyLetters(terms: [[letter: lowest]: Rational(1)])) else { continue }
            parts += Array(repeating: ManyLetters(letter: letter), count: lowest)
            rest = next
        }
        guard let more = Self.split(rest, depth: 0) else { return nil }
        // (Taking signs into the brackets leaves the number in front to be put right.)
        var product: ManyLetters? = .one
        for part in parts + more { product = product.flatMap { $0.times(part) } }
        guard let product, let sign = whole.divided(by: product)?.number, let number = front * sign else { return nil }
        return (number, parts + more)
    }

    private static func split(_ whole: ManyLetters, depth: Int) -> [ManyLetters]? {
        guard depth < 10 else { return nil }
        if whole.number != nil { return [] }
        let letters = whole.letters.sorted()
        // Something with no other letter's powers in it that goes into every term, as b + c does in ab + ac + 2b + 2c.
        for letter in letters where whole.letters.count > 1 {
            var shared: ManyLetters? = .zero
            for part in whole.coefficients(in: letter).values { shared = shared.flatMap { common($0, part) } }
            if let shared, shared.number == nil, let rest = whole.divided(by: shared)?.plain, let a = split(rest, depth: depth + 1), let b = split(shared, depth: depth + 1) { return a + b }
        }
        // A quadratic in one of the letters: it splits where b² − 4ac is a square.
        for letter in letters where whole.degree(in: letter) == 2 {
            let parts = whole.coefficients(in: letter)
            guard let a = parts[2] else { continue }
            let b = parts[1] ?? .zero, c = parts[0] ?? .zero
            guard let bb = b.times(b), let ac = a.times(c)?.scaled(by: Rational(4)), let under = bb.minus(ac), let root = under.squareRoot,
                  let twice = a.scaled(by: Rational(2))?.times(ManyLetters(letter: letter)), let middle = twice.plus(b),
                  let one = middle.plus(root), let other = middle.minus(root) else { continue }
            // Each is one of the brackets times something that goes into the whole of it.
            guard let first = common(whole, one), first.number == nil, let second = whole.divided(by: first)?.plain, second.number == nil, other.number == nil else { continue }
            guard let p = split(first, depth: depth + 1), let q = split(second, depth: depth + 1) else { return nil }
            return p + q
        }
        // Higher powers of one letter: by its fraction roots.
        if letters.count == 1, let letter = letters.first, whole.degree(in: letter) > 2 {
            let numbers = whole.coefficients(in: letter)
            let polynomial = Polynomial((0...whole.degree(in: letter)).map { numbers[$0]?.number ?? Rational(0) }, variable: letter)
            if let root = polynomial.rationalRoots.first {
                let bracket = ManyLetters(terms: [[letter: 1]: Rational(root.denominator), [:]: Rational(-root.numerator)])
                if let rest = whole.divided(by: bracket)?.plain, let more = split(rest, depth: depth + 1) { return [bracket] + more }
            }
        }
        // Even powers only, x⁴ − y⁴ or 16x⁴ − 81: one square take away another.
        if whole.terms.count == 2, let (one, other) = whole.squares, let sum = one.plus(other), let difference = one.minus(other),
           let p = split(sum.plain, depth: depth + 1), let q = split(difference.plain, depth: depth + 1) { return p + q }
        return [whole]
    }

    /// What is squared in "one square take away another", 9x² − 25y²: 3x and 5y.
    var squares: (ManyLetters, ManyLetters)? {
        guard terms.count == 2 else { return nil }
        let both = terms.map { ($0.key, $0.value) }
        guard let plus = both.first(where: { $0.1.numerator > 0 }), let minus = both.first(where: { $0.1.numerator < 0 }),
              let a = Self.root(of: (plus.0, plus.1)), let b = Self.root(of: (minus.0, minus.1.negated)) else { return nil }
        return (ManyLetters(terms: [a.letters: a.number]), ManyLetters(terms: [b.letters: b.number]))
    }
}
