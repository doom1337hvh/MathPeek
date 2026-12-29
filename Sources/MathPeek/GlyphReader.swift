import Accelerate
import CoreGraphics
import Foundation

/// A second reader of characters, all MathPeek's own: a small network that looks at one patch of
/// ink at a time and says what character it is, and how sure it is. Text recognition misreads
/// single characters of maths the same way every time (9 as g, √ as V, θ as 0), so what it says
/// is checked against this, which makes different mistakes. Plain arithmetic, offline, a few
/// milliseconds a line. The weights are in GlyphWeights.swift, made by reader-bench/glyph.
enum GlyphReader {
    struct Guess: Sendable {
        var character: Character
        var probability: Float
    }

    struct Glyph: Sendable {
        /// Its ink in the picture, in pixels.
        var box: CGRect
        /// Best first, up to five. What's left of 1 is what it might be otherwise.
        var guesses: [Guess]
        var isRaised: Bool
        var isLowered: Bool
    }

    /// What stands between two spaces of a line's text.
    struct Word: Sendable {
        /// Its characters, counted from the start of the text.
        var range: Range<Int>
        /// Its ink, in the picture's pixels.
        var box: CGRect
        /// Where each of its characters is: nil for the ^ ( ) _ written in for a power.
        var places: [CGRect?]
        /// Of its least sure glyph.
        var sureness: Float
        /// Of each of its characters: nil where `places` is.
        var each: [Float?] = []
    }

    struct Line: Sendable {
        /// Powers as ^2 or ^(−3), spaces put in where the gaps are.
        var text: String
        var glyphs: [Glyph]
        var words: [Word]
        /// Of the least sure glyph.
        var confidence: Float
        /// Which glyph that is.
        var lowest: Int
        /// The height of a capital and the row the text sits on, in the picture's pixels.
        var capital: CGFloat
        var baseline: CGFloat
    }
}

// MARK: - The characters it knows

extension GlyphReader {
    /// Every character it can tell, in the order of the network's outputs; the last is none of
    /// them: joined pairs, scraps, letters of other alphabets.
    static let classes: [Character] = Array(
        "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
            + "+−×÷=()[]{}/.,:;!%£$€°√∛πθρλμΔαβ<>≤≥⩽⩾±|∫∞·•'?^*_~≈≠\"\\&@#½¼¾∠∴→σφωΣΩ∝≡") + ["\u{FFFD}"]
    static let junk = classes.count - 1
    static let index: [Character: Int] = Dictionary(uniqueKeysWithValues: classes.enumerated().map { ($1, $0) })
}

// MARK: - The ink

extension GlyphReader {
    /// Part of a picture as how dark each pixel is against its own background: 0 for the page,
    /// 255 for solid ink, whichever of the two is lighter.
    struct Shades: Sendable {
        /// Where its top left corner is in the picture.
        var x0 = 0, y0 = 0
        var width: Int, height: Int
        var dark: [UInt8]

        /// `area` is widened by a pixel or two, for the soft edges of the ink at its sides.
        /// `core`: the rows it's about, whose ink the shades are measured by.
        init?(_ ink: Ink, x: ClosedRange<Int>, y: ClosedRange<Int>, core: ClosedRange<Int>? = nil) {
            let left = max(x.lowerBound, 0), top = max(y.lowerBound, 0)
            let right = min(x.upperBound, ink.width - 1), bottom = min(y.upperBound, ink.height - 1)
            guard right - left > 2, bottom - top > 2,
                  let image = ink.cutOut(CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)),
                  let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data),
                  image.bitsPerPixel == 8, CFDataGetLength(data) >= image.bytesPerRow * (image.height - 1) + image.width else { return nil }
            let w = image.width, h = image.height, stride = image.bytesPerRow
            var grey = [UInt8](repeating: 0, count: w * h)
            for row in 0..<h { for column in 0..<w { grey[row * w + column] = bytes[row * stride + column] } }
            self.init(grey: grey, width: w, height: h, core: core.map { max($0.lowerBound - top, 0)...max($0.upperBound - top, 0) })
            x0 = left
            y0 = top
        }

        /// From plain grey pixels, dark on light or light on dark.
        init?(grey: [UInt8], width: Int, height: Int, core: ClosedRange<Int>? = nil) {
            guard width > 2, height > 2, grey.count == width * height else { return nil }
            var histogram = [Int](repeating: 0, count: 256)
            let from = min(core?.lowerBound ?? 0, height - 1), to = min(max(core?.upperBound ?? height - 1, from), height - 1)
            for value in grey[(from * width)..<((to + 1) * width)] { histogram[Int(value)] += 1 }
            let page = histogram.indices.max { histogram[$0] < histogram[$1] } ?? 255
            // Solid ink is as far from the page as the darkest few pixels are.
            var furthest = 0, seen = 0
            let few = max(3, min((to - from + 1) * width / 2000, 12))
            for distance in stride(from: 255, to: 0, by: -1) {
                if page - distance >= 0 { seen += histogram[page - distance] }
                if page + distance <= 255 { seen += histogram[page + distance] }
                if seen >= few { furthest = distance; break }
            }
            guard furthest >= 24 else { return nil }
            var table = [UInt8](repeating: 0, count: 256)
            for value in 0..<256 { table[value] = UInt8(min(abs(value - page) * 255 / furthest, 255)) }
            dark = grey.map { table[Int($0)] }
            self.width = width
            self.height = height
        }

        /// Darker than this is ink. (A little under Ink's own two fifths: the thin strokes of
        /// small print break at that, and touching characters are parted here anyway.)
        static let threshold: UInt8 = 92
    }

    /// Ink whose pixels all touch.
    struct Patch: Sendable {
        var label: Int32
        var minX: Int, minY: Int, maxX: Int, maxY: Int
        var count: Int
        var width: Int { maxX - minX + 1 }
        var height: Int { maxY - minY + 1 }
    }

    /// The patches of ink in an area, and which patch each pixel is part of (0 for none).
    struct Patches: Sendable {
        var shades: Shades
        var labels: [Int32]
        var all: [Patch]

        init(_ shades: Shades) {
            self.shades = shades
            let w = shades.width, h = shades.height
            var labels = [Int32](repeating: 0, count: w * h)
            var all: [Patch] = []
            var stack: [Int32] = []
            stack.reserveCapacity(1024)
            shades.dark.withUnsafeBufferPointer { dark in
                labels.withUnsafeMutableBufferPointer { labels in
                    var next: Int32 = 1
                    /// All the ink that touches `start` and is darker than `limit`.
                    func fill(from start: Int, over limit: UInt8, with label: Int32) -> Patch {
                        labels[start] = label
                        stack.append(Int32(start))
                        var patch = Patch(label: label, minX: start % w, minY: start / w, maxX: start % w, maxY: start / w, count: 0)
                        while let last = stack.popLast() {
                            let point = Int(last), px = point % w, py = point / w
                            if px < patch.minX { patch.minX = px }
                            if px > patch.maxX { patch.maxX = px }
                            if py > patch.maxY { patch.maxY = py }
                            if py < patch.minY { patch.minY = py }
                            patch.count += 1
                            for ny in max(py - 1, 0)...min(py + 1, h - 1) {
                                for nx in max(px - 1, 0)...min(px + 1, w - 1) {
                                    let near = ny * w + nx
                                    if dark[near] > limit, labels[near] == 0 {
                                        labels[near] = label
                                        stack.append(Int32(near))
                                    }
                                }
                            }
                        }
                        return patch
                    }
                    for start in 0..<(w * h) where dark[start] > Shades.threshold && labels[start] == 0 {
                        all.append(fill(from: start, over: Shades.threshold, with: next))
                        next += 1
                    }
                    // A thin line of small print can be too faint all along to count as ink: the
                    // minus sign of a small power, a point. It stands clear of all the rest, and
                    // out from whatever speckle the page has.
                    var speckle = 0, pages = 0
                    for value in dark where value < 40 { speckle += Int(value) * Int(value); pages += 1 }
                    let faint = UInt8(min(Double(Shades.threshold), max(46, 5 * (Double(speckle) / Double(max(pages, 1))).squareRoot())))
                    guard faint < Shades.threshold else { return }
                    for start in 0..<(w * h) where dark[start] > faint && labels[start] == 0 {
                        // (Tried with a label of its own, and given up if it's the soft edge of something.)
                        let trial: Int32 = -next
                        let patch = fill(from: start, over: faint, with: trial)
                        var isEdge = patch.count < 2
                        if !isEdge {
                            search: for y in patch.minY...patch.maxY {
                                for x in patch.minX...patch.maxX where labels[y * w + x] == trial {
                                    for ny in max(y - 1, 0)...min(y + 1, h - 1) {
                                        for nx in max(x - 1, 0)...min(x + 1, w - 1) where labels[ny * w + nx] > 0 { isEdge = true; break search }
                                    }
                                }
                            }
                        }
                        let own: Int32 = isEdge ? Int32.min : next
                        for y in patch.minY...patch.maxY { for x in patch.minX...patch.maxX where labels[y * w + x] == trial { labels[y * w + x] = own } }
                        if !isEdge { all.append(Patch(label: next, minX: patch.minX, minY: patch.minY, maxX: patch.maxX, maxY: patch.maxY, count: patch.count)); next += 1 }
                    }
                    for i in 0..<(w * h) where labels[i] == Int32.min { labels[i] = 0 }
                }
            }
            self.labels = labels
            self.all = all
        }
    }

    /// One or more patches, or part of one, that might be a character.
    struct Piece: Sendable {
        var labels: [Int32]
        var minX: Int, minY: Int, maxX: Int, maxY: Int
        /// Where it was parted from what it touched: only what's right of `after` and left of
        /// `before` is its own, given for each row of the area.
        var after: [Int16]?
        var before: [Int16]?
        /// How many patches it's made of.
        var parts: Int
        var width: Int { maxX - minX + 1 }
        var height: Int { maxY - minY + 1 }

        init(_ patches: [Patch]) {
            labels = patches.map(\.label)
            minX = patches.map(\.minX).min()!; maxX = patches.map(\.maxX).max()!
            minY = patches.map(\.minY).min()!; maxY = patches.map(\.maxY).max()!
            parts = patches.count
        }
    }

    /// What the network is shown of a piece: its picture, 32 by 32, fitted to its box, and its
    /// measurements in pixels.
    struct Look: Sendable {
        static let side = 32
        var picture: [UInt8]
        /// Its top and bottom rows in the area, to a fraction of a pixel, and its width.
        var top: Float, bottom: Float, width: Float
        /// How much of its box is ink, and how thick its strokes are.
        var fill: Float, stroke: Float
        var parts: Float
    }
}

extension GlyphReader.Patches {
    /// Part of a piece, between two cuts. Nil if there's no ink there.
    func part(of piece: GlyphReader.Piece, after: [Int16]?, before: [Int16]?) -> GlyphReader.Piece? {
        let w = shades.width
        var cut = piece
        cut.after = after ?? piece.after
        cut.before = before ?? piece.before
        cut.minX = .max; cut.maxX = -1; cut.minY = .max; cut.maxY = -1
        for y in piece.minY...piece.maxY {
            let from = max(piece.minX, cut.after.map { Int($0[y]) + 1 } ?? 0), to = min(piece.maxX, cut.before.map { Int($0[y]) - 1 } ?? w)
            guard from <= to else { continue }
            for x in from...to where piece.labels.contains(labels[y * w + x]) {
                cut.minX = min(cut.minX, x); cut.maxX = max(cut.maxX, x)
                cut.minY = min(cut.minY, y); cut.maxY = max(cut.maxY, y)
            }
        }
        return cut.maxX >= 0 ? cut : nil
    }

    /// The piece's own ink, with the soft edge round it, cut out from its neighbours.
    func look(at piece: GlyphReader.Piece) -> GlyphReader.Look {
        let side = GlyphReader.Look.side
        let w = shades.width, h = shades.height
        let bw = piece.width + 2, bh = piece.height + 2
        var own = [Float](repeating: 0, count: bw * bh)
        let single = piece.labels.count == 1 ? piece.labels[0] : -1
        shades.dark.withUnsafeBufferPointer { dark in
            labels.withUnsafeBufferPointer { labels in
                func isOwn(_ label: Int32) -> Bool { single >= 0 ? label == single : label > 0 && piece.labels.contains(label) }
                for by in 0..<bh {
                    let y = piece.minY - 1 + by
                    guard y >= 0, y < h else { continue }
                    let from = piece.after.map { Int($0[y]) + 1 } ?? 0, to = piece.before.map { Int($0[y]) - 1 } ?? w
                    for bx in 0..<bw {
                        let x = piece.minX - 1 + bx
                        guard x >= 0, x < w, x >= from, x <= to else { continue }
                        let at = y * w + x
                        if dark[at] == 0 { continue }
                        var mine = isOwn(labels[at])
                        if !mine, labels[at] == 0 {
                            search: for ny in max(y - 1, 0)...min(y + 1, h - 1) {
                                for nx in max(x - 1, from)...max(max(x - 1, from), min(x + 1, w - 1, to)) where isOwn(labels[ny * w + nx]) { mine = true; break search }
                            }
                        }
                        if mine { own[by * bw + bx] = Float(dark[at]) / 255 }
                    }
                }
            }
        }
        // Its measurements.
        var area: Float = 0, edge: Float = 0
        var rowMost = [Float](repeating: 0, count: bh)
        for y in 0..<bh {
            for x in 0..<bw {
                let value = own[y * bw + x]
                area += value
                rowMost[y] = max(rowMost[y], value)
                if x + 1 < bw { edge += abs(own[y * bw + x + 1] - value) }
                if y + 1 < bh { edge += abs(own[(y + 1) * bw + x] - value) }
            }
        }
        let top = Float(piece.minY) + (1 - rowMost[1]) - rowMost[0]
        let bottom = Float(piece.maxY + 1) - (1 - rowMost[bh - 2]) + rowMost[bh - 1]

        // Its picture: the longer side fills 28 of the 32 pixels.
        let inner = Float(side - 4)
        let scale = inner / Float(max(piece.width, piece.height))
        let across = Self.weights(from: bw, to: side, scale: scale, middle: Float(bw) / 2)
        let down = Self.weights(from: bh, to: side, scale: scale, middle: Float(bh) / 2)
        var half = [Float](repeating: 0, count: side * bh)
        for y in 0..<bh {
            for (x, taps) in across.enumerated() {
                var sum: Float = 0
                for k in 0..<taps.count { sum += taps.weights[k] * own[y * bw + taps.first + k] }
                half[y * side + x] = sum
            }
        }
        var picture = [UInt8](repeating: 0, count: side * side)
        for (y, taps) in down.enumerated() where taps.count > 0 {
            for x in 0..<side {
                var sum: Float = 0
                for k in 0..<taps.count { sum += taps.weights[k] * half[(taps.first + k) * side + x] }
                picture[y * side + x] = UInt8(max(0, min(255, sum * 255 + 0.5)))
            }
        }
        return GlyphReader.Look(picture: picture, top: top, bottom: bottom, width: Float(piece.width),
                                fill: area / Float(piece.width * piece.height), stroke: edge > 0 ? 2 * area / edge : 0, parts: Float(piece.parts))
    }

    /// Which pixels of a row go into each pixel of the row drawn at another size, and how much
    /// of each: evenly spread when it's made smaller, blended when it's made bigger.
    private static func weights(from: Int, to: Int, scale: Float, middle: Float) -> [(first: Int, count: Int, weights: [Float])] {
        let reach = max(1, 1 / scale)
        return (0..<to).map { target in
            let centre = (Float(target) + 0.5 - Float(to) / 2) / scale + middle - 0.5
            let first = max(Int((centre - reach).rounded(.up)), 0), last = min(Int((centre + reach).rounded(.down)), from - 1)
            guard first <= last else { return (0, 0, []) }
            let taps = (first...last).map { max(0, 1 - abs(Float($0) - centre) / reach) }
            // (Past the edge of the box is page: the weights there aren't shared out.)
            var total: Float = 0
            var step = (centre - reach).rounded(.up)
            while step <= centre + reach { total += max(0, 1 - abs(step - centre) / reach); step += 1 }
            return (first, taps.count, total > 0 ? taps.map { $0 / total } : taps)
        }
    }
}

// MARK: - Parting what touches

extension GlyphReader.Shades {
    /// Takes out a rule the text is written on: a thin line running well past the characters,
    /// under their middle. Where a stroke crosses it (the tail of a y) the ink is left.
    /// Only within `rows`. Returns the rows of the last one taken out, if there was one.
    @discardableResult
    mutating func clearRules(in rows: ClosedRange<Int>) -> ClosedRange<Int>? {
        let w = width, h = min(rows.upperBound + 1, height), first = max(rows.lowerBound, 0)
        guard h > first else { return nil }
        let limit = Self.threshold
        var ruled = [Bool](repeating: false, count: h)
        var runs = [(from: Int, to: Int)](repeating: (0, -1), count: h)
        let least = max(w * 6 / 10, min((h - first) * 4, w * 9 / 10), 24)
        for y in (first + (h - first) * 2 / 5)..<h {
            var from = -1, best = (from: 0, to: -1), gap = 0
            for x in 0...w {
                let isInk = x < w && dark[y * w + x] > limit
                if isInk { if from < 0 { from = x }; gap = 0 } else if from >= 0 {
                    gap += 1
                    if gap > 1 || x >= w - 1 {
                        if x - gap - from > best.to - best.from { best = (from, x - gap) }
                        from = -1
                    }
                }
            }
            if best.to - best.from + 1 >= least { ruled[y] = true; runs[y] = best }
        }
        var found: ClosedRange<Int>?
        var y = 0
        while y < h {
            guard ruled[y] else { y += 1; continue }
            var end = y
            while end + 1 < h, ruled[end + 1] { end += 1 }
            if end - y + 1 <= max(4, (h - first) / 10) {
                found = y...end
                // The rule and its own soft edges, a row either side.
                let from = min(runs[y].from, runs[end].from), to = max(runs[y].to, runs[end].to)
                // Strokes that go on the other side of it, leaning or not.
                let lean = max(1, (end - y + 4) / 2)
                var crossed = [Bool](repeating: false, count: w)
                if y >= 2, end + 2 < h {
                    for a in 0..<w where dark[(y - 2) * w + a] > limit {
                        for b in max(a - lean, 0)...min(a + lean, w - 1) where dark[(end + 2) * w + b] > limit { for x in min(a, b)...max(a, b) { crossed[x] = true } }
                    }
                }
                for x in max(from - 1, 0)...min(to + 1, w - 1) {
                    let above = y >= 2 ? dark[(y - 2) * w + x] : 0, below = end + 2 < h ? dark[(end + 2) * w + x] : 0
                    if crossed[x] { continue }
                    for row in y...end { dark[row * w + x] = 0 }
                    if y >= 1, above <= limit { dark[(y - 1) * w + x] = 0 }
                    if end + 1 < h, below <= limit { dark[(end + 1) * w + x] = 0 }
                }
            }
            y = end + 1
        }
        return found
    }
}

extension GlyphReader.Patches {
    /// Where a piece might be two characters that touch: lines down through its thinnest
    /// places, leaning and bending as they need to, best first at most `most` of them, then
    /// left to right.
    func cuts(of piece: GlyphReader.Piece, most: Int = 6) -> [(column: Int, ink: Float, line: [Int16])] {
        let w = shades.width, pw = piece.width, ph = piece.height
        guard pw >= 5, ph >= 5 else { return [] }
        // How much of its ink is at each place.
        var ink = [Float](repeating: 0, count: pw * ph)
        for y in 0..<ph {
            let row = y + piece.minY
            let from = piece.after.map { Int($0[row]) + 1 } ?? 0, to = piece.before.map { Int($0[row]) - 1 } ?? w
            for x in 0..<pw where x + piece.minX >= from && x + piece.minX <= to {
                let at = row * w + x + piece.minX
                if labels[at] == 0 || piece.labels.contains(labels[at]) { ink[y * pw + x] = Float(shades.dark[at]) / 255 }
            }
        }
        let reach = max(2, ph * 3 / 10)
        let step = max(1, pw / 48)
        var tried: [(column: Int, ink: Float, line: [Int16])] = []
        var cost = [Float](repeating: 0, count: ph * (2 * reach + 1))
        var back = [Int8](repeating: 0, count: ph * (2 * reach + 1))
        let span = 2 * reach + 1
        for middle in stride(from: 2, to: pw - 2, by: step) {
            let left = middle - reach
            func at(_ y: Int, _ k: Int) -> Float { let x = left + k; return x >= 1 && x < pw - 1 ? ink[y * pw + x] : (x < 0 || x >= pw ? 9 : 2) }
            for k in 0..<span { cost[k] = at(0, k) + abs(Float(k - reach)) * 0.02 }
            for y in 1..<ph {
                for k in 0..<span {
                    var best = cost[(y - 1) * span + k], from: Int8 = 0
                    if k > 0, cost[(y - 1) * span + k - 1] + 0.05 < best { best = cost[(y - 1) * span + k - 1] + 0.05; from = -1 }
                    if k + 1 < span, cost[(y - 1) * span + k + 1] + 0.05 < best { best = cost[(y - 1) * span + k + 1] + 0.05; from = 1 }
                    cost[y * span + k] = best + at(y, k)
                    back[y * span + k] = from
                }
            }
            var k = (0..<span).min { cost[(ph - 1) * span + $0] + abs(Float($0 - reach)) * 0.02 < cost[(ph - 1) * span + $1] + abs(Float($1 - reach)) * 0.02 }!
            var line = [Int16](repeating: 0, count: shades.height)
            var crossed: Float = 0
            for y in stride(from: ph - 1, through: 0, by: -1) {
                line[y + piece.minY] = Int16(left + k + piece.minX)
                crossed += at(y, k)
                if y > 0 { k += Int(back[y * span + k]) }
            }
            for y in 0..<piece.minY { line[y] = line[piece.minY] }
            if piece.maxY + 1 < shades.height { for y in (piece.maxY + 1)..<shades.height { line[y] = line[piece.maxY] } }
            tried.append((middle + piece.minX, crossed, line))
        }
        // The best of them, no two through the same place.
        var chosen: [(column: Int, ink: Float, line: [Int16])] = []
        let rows = piece.minY...piece.maxY
        for cut in tried.sorted(by: { $0.ink < $1.ink }) where cut.ink <= Float(ph) * 0.55 {
            let isNew = chosen.allSatisfy { other in
                rows.reduce(0) { $0 + abs(Int(cut.line[$1]) - Int(other.line[$1])) } > ph * max(2, ph / 12)
            }
            if isNew { chosen.append(cut) }
            if chosen.count == most { break }
        }
        return chosen.sorted { $0.column < $1.column }
    }

    /// Where the bar over a root begins, if the piece might be a root sign with its bar: the
    /// columns on its right with nothing in them but a thin line along the top.
    func barStart(of piece: GlyphReader.Piece) -> Int? {
        let w = shades.width, ph = piece.height
        guard ph >= 8, piece.width * 2 >= ph else { return nil }
        let deepest = piece.minY + max(3, ph * 22 / 100)
        var column = piece.maxX
        while column > piece.minX {
            var lowest = -1
            for y in stride(from: piece.maxY, through: piece.minY, by: -1) where piece.labels.contains(labels[y * w + column]) { lowest = y; break }
            // (A gap of a column or two is the end of something else.)
            if lowest < 0 || lowest > deepest { break }
            column -= 1
        }
        let length = piece.maxX - column
        return length * 100 >= ph * 35 && column > piece.minX + ph / 5 ? column + 1 : nil
    }
}

// MARK: - The network

extension GlyphReader {
    /// A few layers that look for strokes, then two that weigh them up with the measurements.
    struct Network: Sendable {
        private struct Layer: Sendable {
            var inputs: Int, outputs: Int, kernel: Int, step: Int
            var weights: [Float], bias: [Float]
        }
        private var looks: [Layer] = []
        private var weighs: [Layer] = []
        private var mean: [Float] = [], scale: [Float] = []
        /// Where each character stands and how much blank it has either side, in capitals:
        /// top, bottom, how much each varies, left, right, how much each varies. For level digits and old-style ones.
        private(set) var level: [Float] = [], old: [Float] = []

        static let shared = Network(GlyphWeights.data)

        init?(_ text: String) {
            guard let data = Data(base64Encoded: text), data.count > 64, data.prefix(4) == Data("GR1\0".utf8) else { return nil }
            let bytes = [UInt8](data)
            var at = 4
            func int() -> Int { defer { at += 4 }; return Int(Int32(bitPattern: UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24)) }
            func floats(_ n: Int) -> [Float] { (0..<n).map { _ in Float(bitPattern: UInt32(truncatingIfNeeded: int())) } }
            var vectors: [[Float]] = []
            while at + 20 <= bytes.count {
                let kind = int(), a = int(), b = int(), c = int(), d = int()
                if kind == 3 { vectors.append(floats(a)); continue }
                let kernel = max(c, 1), each = a * kernel * kernel
                let scales = floats(b), bias = floats(b)
                guard at + each * b <= bytes.count else { return nil }
                var weights = [Float](repeating: 0, count: each * b)
                for row in 0..<b { for k in 0..<each { weights[row * each + k] = Float(Int8(bitPattern: bytes[at + row * each + k])) * scales[row] } }
                at += each * b
                let layer = Layer(inputs: a, outputs: b, kernel: kernel, step: max(d, 1), weights: weights, bias: bias)
                if kind == 1 { looks.append(layer) } else { weighs.append(layer) }
            }
            guard vectors.count == 4, weighs.count == 4, !looks.isEmpty, looks.allSatisfy({ ($0.kernel == 3 && $0.step <= 2) || ($0.kernel == 1 && $0.step == 1) }),
                  vectors[2].count == GlyphReader.classes.count * 8, weighs[3].outputs == GlyphReader.classes.count + 3 else { return nil }
            (mean, scale, level, old) = (vectors[0], vectors[1], vectors[2], vectors[3])
        }

        /// What the picture shows, before its size and height are taken into account.
        func strokes(in picture: [UInt8]) -> [Float] {
            var side = Look.side
            var now = [Float](repeating: 0, count: side * side)
            for i in 0..<(side * side) { now[i] = Float(picture[i]) / 255 }
            var columns: [Float] = []
            for layer in looks {
                let next = (side + layer.step - 1) / layer.step, places = next * next
                var made = [Float](repeating: 0, count: layer.outputs * places)
                if layer.kernel == 1 {
                    vDSP_mmul(layer.weights, 1, now, 1, &made, 1, vDSP_Length(layer.outputs), vDSP_Length(places), vDSP_Length(layer.inputs))
                } else {
                    // Every 3 by 3 patch as a column, so that the layer is one multiplication.
                    let rows = layer.inputs * 9
                    if columns.count < rows * places { columns = [Float](repeating: 0, count: rows * places) }
                    columns.withUnsafeMutableBufferPointer { columns in
                        now.withUnsafeBufferPointer { now in
                            for c in 0..<layer.inputs {
                                for ky in 0..<3 {
                                    for kx in 0..<3 {
                                        let row = columns.baseAddress! + ((c * 9) + ky * 3 + kx) * places
                                        for y in 0..<next {
                                            let sy = y * layer.step + ky - 1
                                            let out = row + y * next
                                            guard sy >= 0, sy < side else { out.update(repeating: 0, count: next); continue }
                                            // (Copied whole rows at a time, with a blank past either end.)
                                            let source = now.baseAddress! + (c * side + sy) * side
                                            if layer.step == 1 {
                                                switch kx {
                                                case 0: out[0] = 0; (out + 1).update(from: source, count: next - 1)
                                                case 1: out.update(from: source, count: next)
                                                default: out.update(from: source + 1, count: next - 1); out[next - 1] = 0
                                                }
                                            } else {
                                                // (Every other one: the last is always inside.)
                                                let first = kx == 0 ? 1 : 0
                                                if kx == 0 { out[0] = 0 }
                                                let from = source + (kx - 1)
                                                for x in first..<next { out[x] = from[x &* 2] }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    vDSP_mmul(layer.weights, 1, columns, 1, &made, 1, vDSP_Length(layer.outputs), vDSP_Length(places), vDSP_Length(rows))
                }
                made.withUnsafeMutableBufferPointer { made in
                    var least: Float = 0
                    for c in 0..<layer.outputs {
                        var bias = layer.bias[c]
                        let own = made.baseAddress! + c * places
                        vDSP_vsadd(own, 1, &bias, own, 1, vDSP_Length(places))
                        vDSP_vthr(own, 1, &least, own, 1, vDSP_Length(places))
                    }
                }
                now = made
                side = next
            }
            return now
        }

        private func weigh(_ layer: Layer, _ input: [Float], rectify: Bool) -> [Float] {
            var made = [Float](repeating: 0, count: layer.outputs)
            vDSP_mmul(layer.weights, 1, input, 1, &made, 1, vDSP_Length(layer.outputs), 1, vDSP_Length(layer.inputs))
            for i in made.indices { made[i] = rectify ? max(made[i] + layer.bias[i], 0) : made[i] + layer.bias[i] }
            return made
        }

        /// How likely each character is, and each place (on the line, raised, lowered).
        /// `capital` nil: the height of the line isn't known, and it goes by shape alone.
        func judge(_ strokes: [Float], _ look: Look, capital: Float?, baseline: Float) -> (kinds: [Float], places: [Float]) {
            var measured = Self.measures(look, capital: capital, baseline: baseline)
            for i in measured.indices { measured[i] = (measured[i] - mean[i]) / scale[i] }
            let size = weigh(weighs[1], weigh(weighs[0], measured, rectify: true), rectify: true)
            let out = weigh(weighs[3], weigh(weighs[2], strokes + size, rectify: true), rectify: false)
            let n = GlyphReader.classes.count
            return (Self.shares(out[0..<n]), Self.shares(out[n...]))
        }

        private static func shares(_ values: ArraySlice<Float>) -> [Float] {
            let most = values.max() ?? 0
            let powers = values.map { exp($0 - most) }, total = powers.reduce(0, +)
            return powers.map { $0 / total }
        }

        /// (The same sums as features() in reader-bench/glyph/model.py.)
        static func measures(_ look: Look, capital: Float?, baseline: Float) -> [Float] {
            func within(_ v: Float, _ a: Float, _ b: Float) -> Float { min(max(v, a), b) }
            let top = baseline - look.top, bottom = baseline - look.bottom
            let known: Float = capital == nil ? 0 : 1, cap = max(capital ?? 20, 1)
            let height = max(look.bottom - look.top, 0.5), longest = max(height, look.width)
            return [known, known * within(height / cap, 0, 3), known * within(look.width / cap, 0, 4), known * within(bottom / cap, -2, 2), known * within(top / cap, -2, 3),
                    known * within((top + bottom) / (2 * cap), -2, 3), within(log(look.width / height) / 2, -2, 2), log(longest / 20) / 1.5, min(look.fill, 1.5),
                    min(look.stroke / longest * 4, 3), known * min(look.stroke / cap * 4, 3), look.parts / 3, known * log(cap / 20)]
        }
    }
}

// MARK: - Reading

extension GlyphReader {
    /// What one patch of ink is, given the line's capital height and baseline in pixels.
    static func guesses(for box: CGRect, in ink: Ink, capital: CGFloat, baseline: CGFloat) -> [Guess] {
        let box = box.intersection(CGRect(x: 0, y: 0, width: ink.width, height: ink.height))
        guard let network = Network.shared, !box.isNull, box.width >= 1, box.height >= 1, capital >= 1, capital < 2000 else { return [] }
        let x = Int(box.minX.rounded(.down))...Int(box.maxX.rounded(.up) - 1), y = Int(box.minY.rounded(.down))...Int(box.maxY.rounded(.up) - 1)
        // (Some page round it, to tell the page's shade by.)
        let margin = max(4, Int(capital * 0.4))
        guard let shades = Shades(ink, x: (x.lowerBound - margin)...(x.upperBound + margin), y: (y.lowerBound - margin)...(y.upperBound + margin)) else { return [] }
        let patches = Patches(shades)
        let left = x.lowerBound - shades.x0, right = x.upperBound - shades.x0, top = y.lowerBound - shades.y0, bottom = y.upperBound - shades.y0
        // The ink that's in the box, but for what only leans into it from beside it.
        var within = [Int32: Int]()
        guard max(top, 0) <= min(bottom, shades.height - 1), max(left, 0) <= min(right, shades.width - 1) else { return [] }
        for row in max(top, 0)...min(bottom, shades.height - 1) {
            for column in max(left, 0)...min(right, shades.width - 1) {
                let label = patches.labels[row * shades.width + column]
                if label > 0 { within[label, default: 0] += 1 }
            }
        }
        guard let most = within.values.max() else { return [] }
        let own = patches.all.filter { patch in
            guard let count = within[patch.label] else { return false }
            return count == patch.count || count * 10 >= patch.count * 9 || (count == most && count * 3 >= patch.count) || count * 2 >= most
        }
        guard !own.isEmpty else { return [] }
        var piece: Piece? = Piece(own)
        if own.contains(where: { within[$0.label]! * 10 < $0.count * 9 }) {
            // It was parted from something it touches: only what's between the box's sides.
            piece = patches.part(of: piece!, after: [Int16](repeating: Int16(left - 1), count: shades.height), before: [Int16](repeating: Int16(right + 1), count: shades.height))
        }
        guard let piece else { return [] }
        let look = patches.look(at: piece)
        let judged = network.judge(network.strokes(in: look.picture), look, capital: Float(capital), baseline: Float(baseline) - Float(shades.y0))
        return best(judged.kinds)
    }

    /// The likeliest characters, best first.
    static func best(_ shares: [Float], most: Int = 5) -> [Guess] {
        shares.indices.dropLast().sorted { shares[$0] > shares[$1] }.prefix(most).filter { shares[$0] > 0.0005 }.map { Guess(character: classes[$0], probability: shares[$0]) }
    }

    /// Reads a whole line of ink on its own, without Vision: finds its characters, the line they
    /// stand on and how tall its capitals are, which of them are powers, and what each one is.
    /// `rows` and `columns` are the picture's pixels. A character that the ends of `columns` cut
    /// through is left out if most of it is outside them.
    /// (They may take in some of the lines over and under it: it's the one nearest the middle of
    /// `rows`, or `near`, that's read.)
    static func line(in ink: Ink, rows: ClosedRange<Int>, columns: ClosedRange<Int>, near: Int? = nil) -> Line? {
        // (A little more is looked at than was asked for, to see what's cut through.)
        let beyond = min(max(rows.count / 2, 8), 60)
        guard let network = Network.shared,
              let shades = Shades(ink, x: (columns.lowerBound - beyond)...(columns.upperBound + beyond), y: (rows.lowerBound - beyond)...(rows.upperBound + beyond),
                                  core: (rows.lowerBound - 2)...(rows.upperBound + 2)) else { return nil }
        var reader = LineReader(shades, network, rows: (rows.lowerBound - shades.y0)...(rows.upperBound - shades.y0),
                                columns: (columns.lowerBound - shades.x0)...(columns.upperBound - shades.x0), near: near.map { $0 - shades.y0 })
        return reader.read()
    }
}

/// One line being read.
private struct LineReader {
    typealias R = GlyphReader

    /// A piece of ink that may be a character, and what the network makes of it.
    struct Candidate {
        var piece: R.Piece
        var look: R.Look
        var strokes: [Float]
        /// By its shape alone, and with the line's height known.
        var shape: [Float]
        var kinds: [Float]
        var places: [Float] = [1, 0, 0]
        /// It was cut from something it touches.
        var isCut = false
        /// Something's odd about where it is: its reading isn't to be relied on as much.
        var doubt: Float = 1
        /// A root whose bar goes on to this column.
        var barEnd: Int?
        var hasDotOver = false
        /// One of the limits of an integral.
        var isLimit = false
        /// The fraction set as one character that it is with the slash and the number after it.
        var fraction: Character?
        var midX: Float { Float(piece.minX + piece.maxX) / 2 }
    }

    /// The height of a capital, the row the text stands on, and whether the digits are old-style.
    struct Level {
        var capital: Float, baseline: Float
        var isOld: Bool
        var fit: Float
        /// Other heights that fit nearly as well (a V, or a tall v?), and how likely they are
        /// next to it.
        var rivals: [(capital: Float, baseline: Float, weight: Float)] = []
    }

    let network: R.Network
    let patches: R.Patches
    let rows: ClosedRange<Int>
    var typical = 0
    var level = Level(capital: 0, baseline: 0, isOld: false, fit: 0)
    var isBetween = false

    static let junk = R.junk
    static func kind(_ c: Character) -> Int { R.index[c]! }
    /// Characters made of more than one patch of ink.
    static let several = Set("ij=÷%:;!?≤≥⩽⩾±\"≈≡½¼¾∴∛≠Σ".map { R.index[$0]! })

    /// The rows of a rule the text was written on, taken out.
    let rule: ClosedRange<Int>?
    /// The row the line is about.
    let near: Int

    let columns: ClosedRange<Int>

    init(_ shades: R.Shades, _ network: R.Network, rows: ClosedRange<Int>, columns: ClosedRange<Int>, near: Int?) {
        self.columns = columns
        self.near = near ?? (rows.lowerBound + rows.upperBound) / 2
        var shades = shades
        rule = shades.clearRules(in: (rows.lowerBound - 2)...(rows.upperBound + 2))
        self.network = network
        self.rows = rows
        patches = R.Patches(shades)
    }

    func candidate(_ piece: R.Piece) -> Candidate {
        let look = patches.look(at: piece)
        let strokes = network.strokes(in: look.picture)
        let shape = network.judge(strokes, look, capital: nil, baseline: 0).kinds
        return Candidate(piece: piece, look: look, strokes: strokes, shape: shape, kinds: shape)
    }

    func settle(_ candidate: inout Candidate) {
        (candidate.kinds, candidate.places) = network.judge(candidate.strokes, candidate.look, capital: level.capital, baseline: level.baseline)
        guard !level.rivals.isEmpty else { return }
        // Not sure how tall the line is: no surer than that of what goes by it.
        let total = 1 + level.rivals.reduce(0) { $0 + $1.weight }
        for i in candidate.kinds.indices { candidate.kinds[i] /= total }
        for i in candidate.places.indices { candidate.places[i] /= total }
        for rival in level.rivals {
            let other = network.judge(candidate.strokes, candidate.look, capital: rival.capital, baseline: rival.baseline)
            for i in other.kinds.indices { candidate.kinds[i] += other.kinds[i] * rival.weight / total }
            for i in other.places.indices { candidate.places[i] += other.places[i] * rival.weight / total }
        }
    }

    /// The likeliest character it could be, and how likely.
    static func top(_ shares: [Float]) -> (kind: Int, share: Float) {
        var best = 0
        for i in 0..<junk where shares[i] > shares[best] { best = i }
        return (best, shares[best])
    }

    /// How much of a patch's ink is in some rows and columns.
    private func inside(_ patch: R.Patch, x: ClosedRange<Int>, y: ClosedRange<Int>) -> Int {
        let (left, right) = (max(patch.minX, x.lowerBound), min(patch.maxX, x.upperBound)), (top, bottom) = (max(patch.minY, y.lowerBound), min(patch.maxY, y.upperBound))
        guard left <= right, top <= bottom else { return 0 }
        if left == patch.minX, right == patch.maxX, top == patch.minY, bottom == patch.maxY { return patch.count }
        var sum = 0
        for row in top...bottom { for column in left...right where patches.labels[row * patches.shades.width + column] == patch.label { sum += 1 } }
        return sum
    }

    mutating func read() -> R.Line? {
        let across = patches.all.filter { $0.maxY >= rows.lowerBound && $0.minY <= rows.upperBound && inside($0, x: columns, y: 0...patches.shades.height) * 10 >= $0.count * 7 }
            .sorted { $0.minX < $1.minX }
        // What the ends of the rows cut through is another line's, or a power the rows were too
        // tight for: that's told by where it is, once it's known where the line is.
        var isWithin = across.map { inside($0, x: 0...patches.shades.width, y: rows) * 2 >= $0.count }
        if !isWithin.contains(true) { isWithin = isWithin.map { _ in true } }
        guard let first = read(zip(across, isWithin).filter(\.1).map(\.0)) else { return nil }
        guard isWithin.contains(false) else { return first }
        var isMore = false
        for i in across.indices where !isWithin[i] {
            let patch = across[i]
            guard Float(patch.maxY + 1) > level.baseline - level.capital * 0.85, Float(patch.minY) < level.baseline - 0.5, Float(patch.height) < level.capital * 2 else { continue }
            isWithin[i] = true
            isMore = true
        }
        return isMore ? read(zip(across, isWithin).filter(\.1).map(\.0)) : first
    }

    private mutating func read(_ patchesOfIt: [R.Patch]) -> R.Line? {
        isBetween = false
        // The ink, but for specks and rules.
        var all = patchesOfIt
        guard !all.isEmpty, all.count <= 260 else { return nil }
        let every = all.filter { $0.count >= 3 }.map(\.height)
        guard let tallest = every.max() else { return nil }
        // (Signs lie flat: they don't say how tall a character is.)
        let heights = every.filter { $0 * 5 >= tallest * 2 }.sorted()
        typical = max(heights[(heights.count - 1) * 3 / 4], 5)
        // (The point of small print on a plain screen is a pixel across, and not all black.)
        let speck = max(0.45, Float(typical * typical) * 0.0035)
        all = all.filter { patch in
            guard patch.count < 12 else { return true }
            var sum: Float = 0
            for y in max(patch.minY - 1, 0)...min(patch.maxY + 1, patches.shades.height - 1) {
                for x in max(patch.minX - 1, 0)...min(patch.maxX + 1, patches.shades.width - 1) {
                    let at = y * patches.shades.width + x
                    if patches.labels[at] == 0 || patches.labels[at] == patch.label { sum += Float(patches.shades.dark[at]) / 255 }
                }
            }
            return sum >= speck
        }
        let thin = max(3, typical / 8)
        var hasStack = false
        var blanks = Set<Int32>()
        all = all.filter { patch in
            guard patch.height <= thin, patch.width >= typical * 3 else { return true }
            // A long thin line: a rule over or under the text, or the bar of a fraction.
            let over = all.contains { $0.maxY < patch.minY && $0.height > thin && $0.maxX >= patch.minX && $0.minX <= patch.maxX }
            let under = all.contains { $0.minY > patch.maxY && $0.height > thin && $0.maxX >= patch.minX && $0.minX <= patch.maxX }
            if over && under { hasStack = true }
            if !over, !under { blanks.insert(patch.label) }
            return over == under
        }
        guard !all.isEmpty else { return nil }

        // (A blank to write an answer on isn't looked at with the rest.)
        var found = glyphs(from: all.filter { !blanks.contains($0.label) })
        let lines = all.filter { blanks.contains($0.label) }
        guard !found.isEmpty, found.count <= 160 else { return nil }
        level = levels(of: found)
        found = oneLine(found)
        for i in found.indices { settle(&found[i]) }
        // What reads as nothing in particular may be two characters that touch.
        var parted = false
        let dotted = dotsOver(found)
        var settledDots: [Int: R.Piece] = [:]
        for dots in dotted.values { for dot in dots { settledDots[dot] = found[dot].piece } }
        var spent = Set<Int>()
        found = found.enumerated().flatMap { k, one -> [Candidate] in
            if let dots = dotted[k], let pieces = split(one, dots: dots.map { found[$0].piece }) { spent.formUnion(dots.map { $0 }); parted = true; return pieces }
            guard let pieces = split(one) ?? withPower(one) else { return [one] }
            parted = true
            return pieces
        }
        // (The dots that have found their letters aren't points of their own.)
        if !spent.isEmpty { found = found.filter { one in !spent.contains { dot in one.piece.parts == 1 && one.piece.labels == settledDots[dot]?.labels } } }
        if parted {
            level = levels(of: found)
            for i in found.indices { settle(&found[i]) }
        }
        for line in lines {
            var one = candidate(R.Piece([line]))
            one.kinds = one.kinds.map { _ in 0 }
            one.places = [1, 0, 0]
            let isLow = Float(line.maxY) > level.baseline - level.capital * 0.2
            one.kinds[Self.kind(isLow ? "_" : "−")] = isLow ? 0.99 : 0.5
            found.append(one)
        }
        found.sort { ($0.barEnd == nil ? $0.midX : Float($0.piece.minX)) < ($1.barEnd == nil ? $1.midX : Float($1.piece.minX)) }
        fractions(&found)
        let limits = limits(&found)
        points(&found)
        bars(&found)
        context(&found)
        cases(&found)
        doubts(&found, limits: limits)
        if hasUntold(found, among: patchesOfIt) { for i in found.indices { found[i].doubt = min(found[i].doubt, 0.3) } }
        if isBetween { for i in found.indices { found[i].doubt = min(found[i].doubt, 0.5) } }
        if hasStack { for i in found.indices { found[i].doubt = min(found[i].doubt, 0.3) } }
        return written(found)
    }

    /// Whether there's ink on the line that nothing found stands for: something's been left out,
    /// as thin and faint as a small minus sign may be.
    private func hasUntold(_ found: [Candidate], among own: [R.Patch]) -> Bool {
        let w = patches.shades.width, h = patches.shades.height, dark = patches.shades.dark, labels = patches.labels
        // (What reaches up into the line above is that line's.)
        let told = Set(found.flatMap(\.piece.labels)), others = Set(patches.all.map(\.label)).subtracting(own.filter { Float($0.minY) > level.baseline - level.capital * 1.7 || Float($0.maxY + 1) > level.baseline - level.capital * 0.85 }.map(\.label))
        let left = max(columns.lowerBound, 0), right = min(columns.upperBound, w - 1)
        let top = max(Int(level.baseline - level.capital * 1.35), 0), bottom = min(Int(level.baseline + level.capital * 0.3), h - 1)
        guard left < right, top < bottom else { return false }
        // What's taken for ink here stands out from the page's own speckle.
        var speckle = 0, pages = 0
        for y in top...bottom { for x in left...right where dark[y * w + x] < 40 { let value = Int(dark[y * w + x]); speckle += value * value; pages += 1 } }
        let limit = max(56, 5 * (Double(speckle) / Double(max(pages, 1))).squareRoot())
        let least = max(0.9, level.capital * level.capital * 0.006)
        // (Over the capitals there's only a line above to be seen, but beside a power.)
        let high = Int(level.baseline - level.capital * 1.1)
        let powers = found.filter { $0.piece.minY < high }.map(\.piece)
        /// Ink that's no part of a character, or of its soft edge, or of something cut off by the ends.
        func isLoose(_ x: Int, _ y: Int) -> Bool {
            guard Double(dark[y * w + x]) > limit else { return false }
            if y < high, !powers.contains(where: { $0.minY <= y + 1 && max($0.minX - x, x - $0.maxX) < Int(level.capital * 1.2) }) { return false }
            for ny in max(y - 1, 0)...min(y + 1, h - 1) { for nx in max(x - 1, 0)...min(x + 1, w - 1) { let label = labels[ny * w + nx]; if label > 0, told.contains(label) || others.contains(label) { return false } } }
            return true
        }
        var seen = Set<Int>()
        for y in top...bottom {
            for x in left...right where !seen.contains(y * w + x) && isLoose(x, y) {
                var sum: Float = 0, next = [(x, y)]
                seen.insert(y * w + x)
                while let (px, py) = next.popLast() {
                    sum += Float(dark[py * w + px]) / 255
                    for ny in max(py - 1, top)...min(py + 1, bottom) { for nx in max(px - 1, left)...min(px + 1, right) where !seen.contains(ny * w + nx) && isLoose(nx, ny) { seen.insert(ny * w + nx); next.append((nx, ny)) } }
                }
                if sum >= least { return true }
            }
        }
        return false
    }

    // MARK: Which ink goes together

    private func glyphs(from all: [R.Patch]) -> [Candidate] {
        var singles = all.map { candidate(R.Piece([$0])) }
        var used = [Bool](repeating: false, count: all.count)
        var out: [Candidate] = []
        // Root signs with a bar over what's after them.
        for i in all.indices {
            let piece = singles[i].piece
            guard piece.height >= typical * 3 / 4, let start = patches.barStart(of: piece) else { continue }
            let isOver = all.indices.contains { k in
                k != i && (all[k].minX + all[k].maxX) / 2 >= start && (all[k].minX + all[k].maxX) / 2 <= piece.maxX && all[k].minY >= piece.minY && all[k].height * 3 >= typical
                    && all[k].minY < piece.maxY
            }
            guard isOver else { continue }
            let edge = [Int16](repeating: Int16(min(start + piece.height / 10, piece.maxX) + 1), count: patches.shades.height)
            // (With the 3 of a cube root, tucked into its elbow.)
            var whole = piece
            let index = all.indices.filter { k in k != i && !used[k] && all[k].maxX < start && all[k].minX >= piece.minX - typical / 2 && all[k].maxY < (piece.minY + piece.maxY) / 2 + 2 && all[k].height * 5 >= typical && all[k].maxX > piece.minX }
            guard let sign = patches.part(of: piece, after: nil, before: edge) else { continue }
            var made = candidate(sign)
            if index.count == 1 {
                whole = R.Piece([all[index[0]], all[i]])
                if let both = patches.part(of: whole, after: nil, before: edge) {
                    let cube = candidate(both)
                    if cube.shape[Self.kind("∛")] > 0.5 { made = cube; used[index[0]] = true }
                }
            }
            guard made.shape[Self.kind("√")] + made.shape[Self.kind("∛")] > 0.5 else { continue }
            made.barEnd = piece.maxX
            used[i] = true
            out.append(made)
        }
        // Patches that may be parts of one character: one over another, a stroke broken at its
        // faintest, a pair of ticks.
        var sets: [[Int]] = []
        var joins = [[Int]](repeating: [], count: all.count)
        let wide = all.map(\.width).max() ?? 0
        for i in all.indices where !used[i] {
            for j in (i + 1)..<max(all.count, i + 1) where !used[j] {
                let (a, b) = (all[i], all[j])
                if b.minX > a.maxX + max(3, typical * 2 / 5) || b.minX - a.minX > wide { continue }
                let overlap = min(a.maxX, b.maxX) - max(a.minX, b.minX) + 1
                let height = max(a.maxY, b.maxY) - min(a.minY, b.minY) + 1, width = max(a.maxX, b.maxX) - min(a.minX, b.minX) + 1
                guard height <= typical * 2, width <= typical * 2 else { continue }
                let slight = min(a.width, b.width)
                let isStacked = overlap * 10 >= slight * 3
                let downGap = max(a.minY, b.minY) - min(a.maxY, b.maxY)
                let small = a.count < b.count ? a : b, big = a.count < b.count ? b : a
                let isBroken = overlap >= -1 && downGap <= 2 && small.count * 3 <= big.count && max(small.width, small.height) * 5 <= typical * 3
                let isTicks = max(a.height, b.height) * 2 <= typical && min(a.height, b.height) * 10 >= max(a.height, b.height) * 7 && abs(a.minY - b.minY) * 8 <= typical
                    && max(a.width, b.width) * 3 <= typical && a.height * 10 >= a.width * 9
                // The rings of a per cent sign stand either side of its stroke.
                let tall = a.height > b.height ? a : b, short = a.height > b.height ? b : a
                let isRing = overlap >= -1 && tall.height * 10 >= typical * 8 && tall.width * 4 <= tall.height * 3 && short.height * 100 >= tall.height * 30 && short.height * 100 <= tall.height * 68
                    && short.width * 10 >= short.height * 6
                    && (short.label == (a.minX < b.minX ? a : b).label ? short.minY - tall.minY : tall.maxY - short.maxY) * 5 <= typical
                // (A rule taken out from under a character can leave it in two: the foot of an S.)
                let isRuled = isOnRule(a) && isOnRule(b) && overlap * -3 <= typical && width <= typical * 5 / 4
                if isStacked || isBroken || isTicks || isRing || isRuled { joins[i].append(j); joins[j].append(i); sets.append([i, j]) }
            }
        }
        for i in all.indices {
            for (x, a) in joins[i].enumerated() { for b in joins[i][(x + 1)...] { let three = [i, a, b].sorted(); if !sets.contains(three) { sets.append(three) } } }
        }
        if sets.count > all.count * 4 { sets = Array(sets.prefix(all.count * 4)) }
        var tried: [(set: [Int], made: Candidate, score: Float)] = []
        for set in sets {
            let members = set.map { all[$0] }
            let height = members.map(\.maxY).max()! - members.map(\.minY).min()! + 1, width = members.map(\.maxX).max()! - members.map(\.minX).min()! + 1
            guard height <= typical * 2, width <= typical * 2 else { continue }
            let made = candidate(R.Piece(members))
            let (kind, share) = Self.top(made.shape)
            guard share >= 0.35 else { continue }
            if !Self.several.contains(kind) {
                // Not a character of several parts: only if it's a broken one, that reads worse
                // without the scrap.
                let biggest = set.max { all[$0].count < all[$1].count }!
                let alone = Self.top(singles[biggest].shape)
                let scraps = set.filter { $0 != biggest }.reduce(0) { $0 + all[$1].count }
                guard scraps * 2 <= all[biggest].count || set.allSatisfy({ singles[$0].shape[Self.junk] > 0.3 }), share > alone.share - 0.03,
                      set.allSatisfy({ $0 == biggest || isBridged(all[$0], all[biggest]) || isOnRule(all[$0]) && isOnRule(all[biggest]) && Self.top(singles[$0].shape).share < 0.8 }) else { continue }
            }
            // (÷ before the : its dots would make without its bar.)
            tried.append((set, made, min(share, 0.6) + Float(set.count) * 0.2 + share * 0.05))
        }
        for (set, made, _) in tried.sorted(by: { $0.score > $1.score }) where set.allSatisfy({ !used[$0] }) {
            for k in set { used[k] = true }
            out.append(made)
        }
        for i in all.indices where !used[i] { singles[i].kinds = singles[i].shape; out.append(singles[i]) }
        return out
    }

    /// Whether a patch stands on the rule that was taken out, or did.
    private func isOnRule(_ patch: R.Patch) -> Bool { rule.map { patch.maxY + 3 >= $0.lowerBound && patch.minY <= $0.lowerBound } ?? false }

    /// Whether a scrap broke off a bigger patch: there's faint ink all the way between them,
    /// where a comma beside a digit has page.
    private func isBridged(_ scrap: R.Patch, _ other: R.Patch) -> Bool {
        let w = patches.shades.width, h = patches.shades.height, dark = patches.shades.dark
        for y in scrap.minY...scrap.maxY {
            for x in scrap.minX...scrap.maxX where patches.labels[y * w + x] == scrap.label {
                for dy in -2...2 {
                    for dx in -2...2 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, nx < w, ny >= 0, ny < h, patches.labels[ny * w + nx] == other.label else { continue }
                        if max(abs(dx), abs(dy)) <= 1 { return true }
                        let between = dark[(y + dy / 2) * w + x + dx / 2], beside = dark[(y + dy - dy / 2) * w + x + dx - dx / 2]
                        if max(between, beside) >= 45 { return true }
                    }
                }
            }
        }
        return false
    }

    // MARK: Where the line is

    /// The level and height that the characters agree on: each one stands where it does, on the
    /// line or hanging below it, and is as tall as it is, going by what it looks like.
    private func levels(of found: [Candidate]) -> Level {
        struct Seen { var top: Float; var bottom: Float; var kinds: [(kind: Int, share: Float)]; var isFirst: Bool; var least: Float }
        // (Root signs, integral signs and brackets are drawn as tall as they need to be, and these
        // others stand higher in one font than in the next.)
        let stretchy = Set("√∛∫()[]{}|*^~°'\"·•".map { Self.kind($0) })
        // (Brackets still have a say, a small one: most are the height the font has them.)
        let brackets = Set("()[]{}".map { Self.kind($0) })
        let steady = found.filter { $0.barEnd == nil && (!stretchy.contains(Self.top($0.shape).kind) || brackets.contains(Self.top($0.shape).kind) && $0.shape[Self.top($0.shape).kind] > 0.8) }
        let isBrackets = steady.allSatisfy { brackets.contains(Self.top($0.shape).kind) }
        let first = found.map(\.piece.minX).min() ?? 0
        let seen: [Seen] = (isBrackets ? found : steady).compactMap { one in
            // (A sign whose height says little, or that's a scrap, has no say.)
            let known = 1 - one.shape[Self.junk]
            guard known > 0.4 else { return nil }
            let kinds = one.shape.indices.filter { $0 != Self.junk && one.shape[$0] > 0.04 }.sorted { one.shape[$0] > one.shape[$1] }.prefix(4).map { ($0, one.shape[$0] / known) }
            guard !kinds.isEmpty else { return nil }
            return Seen(top: one.look.top, bottom: one.look.bottom, kinds: Array(kinds), isFirst: one.piece.minX == first, least: !isBrackets && brackets.contains(kinds[0].0) ? 0.15 : 0.0015)
        }
        var best = Level(capital: Float(typical), baseline: Float(found.map(\.piece.maxY).sorted()[found.count / 2] + 1), isOld: false, fit: -.infinity)
        var tried: [(capital: Float, baseline: Float, fit: Float)] = []
        for isOld in [false, true] {
            let table = isOld ? network.old : network.level
            func stands(_ kind: Int) -> (top: Float, bottom: Float, st: Float, sb: Float) { (table[kind * 8], table[kind * 8 + 1], max(table[kind * 8 + 2], 0.035), max(table[kind * 8 + 3], 0.03)) }
            func fit(_ capital: Float, _ baseline: Float) -> Float {
                var total: Float = isOld ? -1.5 : 0
                let soft = 0.45 / capital
                // How likely the last one was on the line, raised, lowered: what's beside a raised
                // one is raised as often as not (all of 2^(−1/2) but the 2).
                var on: Float = 1, up: Float = 0, down: Float = 0
                // How far off the line the last raised one's foot is.
                var lastRise: Float?
                for one in seen {
                    let top = (baseline - one.top) / capital, bottom = (baseline - one.bottom) / capital
                    var likely: Float = 0, high: Float = 0, low: Float = 0, ownRise: Float?, mostHigh: Float = 0
                    for (kind, share) in one.kinds {
                        let s = stands(kind)
                        guard s.st < 5 else { continue }
                        let dt = (top - s.top) / (s.st + soft), db = (bottom - s.bottom) / (s.sb + soft)
                        likely += share * exp(-0.5 * (dt * dt + db * db))
                        // Or it's a power, or an index: smaller, and set off the line. (Not the first
                        // of all: there's nothing for it to be a power of.)
                        if one.isFirst { continue }
                        // (A dash is a dash's thickness whatever its size.)
                        let isFlat = s.top - s.bottom < 0.2
                        let size = isFlat ? 0.75 : (top - bottom) / (s.top - s.bottom), rise = isFlat ? (top + bottom) / 2 - (s.top + s.bottom) * 0.375 : bottom - s.bottom * size
                        if size > 0.45, size < 0.95, rise > 0.18, rise < 0.95 {
                            // (Nearly as big as it would be on the line, it's likelier a letter on the line
                            // beside a digit that hangs below it. And few powers are capitals.)
                            // (A stroke or a sign is of no one size to go by.)
                            let sort = Self.sorts[kind], isSized = sort == .small || sort == .capital || sort == .digit
                            let here = share * (sort == .capital ? 0.1 : 1) * (isSized ? min(max((0.92 - size) / 0.06, 0.05), 1) : 1)
                            high += here
                            if isSized, here > mostHigh { mostHigh = here; ownRise = rise }
                        }
                        if size > 0.45, size < 0.9, rise < -0.08, rise > -0.45 { low += share }
                    }
                    let nextOn = (on * 0.9 + (up + down) * 0.5) * (likely + one.least), even = lastRise.flatMap { last in ownRise.map { exp(-0.5 * pow(($0 - last) / 0.1, 2)) + 0.03 } } ?? 1
                    let nextUp = (on * 0.2 + up * 0.7 * even) * (high * 0.6 + 0.0004), nextDown = (on * 0.05 + down * 0.5) * (low * 0.6 + 0.0004)
                    let sum = nextOn + nextUp + nextDown
                    total += log(sum)
                    (on, up, down) = (nextOn / sum, nextUp / sum, nextDown / sum)
                    lastRise = up > 0.02 ? ownRise ?? lastRise : nil
                }
                return total
            }
            for one in seen {
                for (kind, share) in one.kinds.prefix(3) where share > 0.1 && one.least < 0.1 {
                    let s = stands(kind)
                    guard s.st < 0.2, s.top - s.bottom > 0.35 else { continue }
                    let capital = (one.bottom - one.top) / (s.top - s.bottom)
                    guard capital >= 5, capital < Float(patches.shades.height) * 1.6 else { continue }
                    let baseline = one.bottom + s.bottom * capital
                    let f = fit(capital, baseline)
                    tried.append((capital, baseline, f))
                    if f > best.fit { best = Level(capital: capital, baseline: baseline, isOld: isOld, fit: f) }
                }
            }
            guard best.isOld == isOld, best.fit > -.infinity else { continue }
            // Nudged to where they all fit best.
            for step in [Float(0.04), 0.02, 0.01] {
                var moved = true, rounds = 0
                while moved, rounds < 6 {
                    moved = false; rounds += 1
                    for (dc, db) in [(step, 0), (-step, 0), (0, step), (0, -step)] as [(Float, Float)] {
                        let c = best.capital * (1 + dc), b = best.baseline + db * best.capital, f = fit(c, b)
                        if f > best.fit + 0.001 { best.capital = c; best.baseline = b; best.fit = f; moved = true }
                    }
                }
            }
        }
        // (Another height, or the same on another row: 3x with the 3 hanging low, or with the x raised.)
        func isOther(_ c: Float, _ b: Float, _ capital: Float, _ baseline: Float) -> Bool { abs(log(c / capital)) > 0.1 || abs(b - baseline) > max(capital * 0.12, 1.2) }
        for one in tried.sorted(by: { $0.fit > $1.fit }) where one.fit > best.fit - 5 && isOther(one.capital, one.baseline, best.capital, best.baseline) {
            if best.rivals.allSatisfy({ isOther(one.capital, one.baseline, $0.capital, $0.baseline) }) { best.rivals.append((one.capital, one.baseline, exp((one.fit - best.fit) * 0.8))) }
            if best.rivals.count == 3 { break }
        }
        best.fit = seen.isEmpty ? -9 : best.fit / Float(seen.count)
        return best
    }

    /// Only what's on one line, where the rows take in some of another: the one nearest the
    /// middle of them.
    private mutating func oneLine(_ found: [Candidate]) -> [Candidate] {
        var left = found
        for _ in 0..<3 {
            let c = level.capital, b = level.baseline
            var above = left.filter { $0.look.bottom < b - c * 1.12 }
            // (Not a power's minus sign, high as it may be: it's level with something that's on this line.)
            let highest = left.filter { $0.look.bottom >= b - c * 1.12 && $0.look.top < b - c * 0.6 && $0.look.top > b - c * 2 }
            above = above.filter { one in
                let middle = (one.look.top + one.look.bottom) / 2
                return !highest.contains { $0.look.top <= middle && Float(max($0.piece.minX - one.piece.maxX, one.piece.minX - $0.piece.maxX)) < c * 1.2 }
            }
            let below = left.filter { $0.look.top > b + c * 0.12 && $0.look.bottom > b + c * 0.5 }
            guard !above.isEmpty || !below.isEmpty else { return left }
            // How far each of the two or three is from the row it's about.
            func away(_ some: [Candidate]) -> Float {
                guard some.contains(where: { $0.look.bottom - $0.look.top > c * 0.5 }) else { return .infinity }
                let top = some.map(\.look.top).min()!, bottom = some.map(\.look.bottom).max()!
                return abs((top + bottom) / 2 - Float(near))
            }
            let own = abs(b - c / 2 - Float(near))
            // (Two lines as near as each other: which one was meant is a guess.)
            isBetween = isBetween || min(abs(own - away(above)), abs(own - away(below))) < c * 0.4
            /// Those, and what's joined to one of them from this line: a root the tail of a y runs into.
            func with(_ some: [Candidate]) -> [Candidate] {
                let top = some.map(\.look.top).min()!, bottom = some.map(\.look.bottom).max()!, own = Set(some.map(\.piece.minX))
                return left.filter { own.contains($0.piece.minX) || min($0.look.bottom, bottom) - max($0.look.top, top) > (bottom - top) * 0.5 }
            }
            if above.count > 1, away(above) < own, away(above) <= away(below) { left = with(above) } else if below.count > 1, away(below) < own { left = with(below) } else {
                let far = Set(above.map(\.piece.minX))
                left = left.filter { !($0.look.bottom < b - c * 1.12 && far.contains($0.piece.minX)) && !($0.look.top > b + c * 0.12 && $0.look.bottom > b + c * 0.5) }
                return left.isEmpty ? found : left
            }
            level = levels(of: left)
        }
        return left
    }

    // MARK: Characters that touch

    /// `dots`: loose dots standing over it, that belong to an i or a j in it.
    private func split(_ one: Candidate, dots: [R.Piece] = []) -> [Candidate]? {
        let whole = Self.top(one.kinds)
        guard one.barEnd == nil, whole.share < 0.9 || !dots.isEmpty, Float(one.piece.width) >= level.capital * 0.35, one.piece.height * 4 >= typical, one.piece.width <= typical * 9 else { return nil }
        let cuts = patches.cuts(of: one.piece, most: min(5 + dots.count + one.piece.width * 4 / max(typical, 1), 16))
        guard !cuts.isEmpty else { return nil }
        let edges: [[Int16]?] = [nil] + cuts.map { Optional($0.line) } + [nil]
        let last = edges.count - 1
        var best = [Float](repeating: -.infinity, count: edges.count), from = [Int](repeating: -1, count: edges.count)
        var made: [Int: Candidate] = [:]
        // (No part may be less likely than this, so what's past one that is isn't looked at.)
        let least = max(dots.isEmpty ? whole.share * 1.1 : 0, 0.3)
        best[0] = 0
        for b in 1...last {
            for a in 0..<b where !(a == 0 && b == last) && best[a] > -.infinity {
                guard let part = patches.part(of: one.piece, after: edges[a], before: edges[b]), Float(part.width) <= level.capital * 1.6, part.width >= 2, Float(part.width) >= level.capital * 0.06 else { continue }
                var piece = part
                piece.parts = 1
                // The dots over the middle of this part go with it.
                for dot in dots where (dot.minX + dot.maxX) / 2 >= part.minX - 1 && (dot.minX + dot.maxX) / 2 <= part.maxX + 1 {
                    piece.labels += dot.labels
                    piece.parts += 1
                    piece.minX = min(piece.minX, dot.minX); piece.maxX = max(piece.maxX, dot.maxX); piece.minY = min(piece.minY, dot.minY)
                    // (The cut is through what touches, not through the dot.)
                    if let after = piece.after { piece.after = after.enumerated().map { $0.offset <= dot.maxY + 1 ? min($0.element, Int16(dot.minX - 2)) : $0.element } }
                    if let before = piece.before { piece.before = before.enumerated().map { $0.offset <= dot.maxY + 1 ? max($0.element, Int16(dot.maxX + 2)) : $0.element } }
                }
                var c = candidate(piece)
                c.isCut = true
                settle(&c)
                let share = Self.top(c.kinds).share
                guard share > least else { continue }
                let score = best[a] + log(share) - 0.05
                made[a * 100 + b] = c
                if score > best[b] { best[b] = score; from[b] = a }
            }
        }
        guard best[last] > -.infinity else { return nil }
        var out: [Candidate] = [], b = last
        while b > 0 { let a = from[b]; guard a >= 0, let c = made[a * 100 + b] else { return nil }; out.append(c); b = a }
        guard out.count >= 2 else { return nil }
        // Every dot has to have found its letter.
        if !dots.isEmpty { guard out.filter({ $0.piece.parts > 1 }).allSatisfy({ "ij".contains(R.classes[Self.top($0.kinds).kind]) }) else { return nil } }
        return out.reversed()
    }

    /// A letter whose power touches it, "t²" in small print: nothing goes down between the two, as the power
    /// stands over the letter's own arm, so the corner it's in is cut out.
    private func withPower(_ one: Candidate) -> [Candidate]? {
        let piece = one.piece, capital = level.capital, w = patches.shades.width
        guard one.barEnd == nil, Self.top(one.kinds).share < 0.5, piece.after == nil, piece.before == nil, Float(piece.width) >= capital * 0.45, Float(piece.width) <= capital * 1.6,
              Float(piece.height) >= capital * 0.8, Float(piece.height) <= capital * 1.7 else { return nil }
        func ink(_ x: Int, _ y: Int) -> Float { piece.labels.contains(patches.labels[y * w + x]) ? Float(patches.shades.dark[y * w + x]) / 255 : 0 }
        // The corners with the least ink along their two sides.
        var corners: [(ink: Float, column: Int, row: Int)] = []
        for row in stride(from: piece.minY + piece.height * 3 / 10, through: piece.minY + piece.height * 13 / 20, by: 1) {
            var along: Float = 0
            for column in stride(from: piece.maxX, through: piece.minX + piece.width / 4, by: -1) {
                along += ink(column, row)
                guard piece.maxX - column >= piece.width / 5 else { continue }
                corners.append(((piece.minY..<row).reduce(along) { $0 + ink(column, $1) }, column, row))
            }
        }
        func look(_ part: R.Piece?) -> Candidate? {
            guard var part else { return nil }
            part.parts = 1
            var c = candidate(part)
            c.isCut = true
            settle(&c)
            return c
        }
        var tried: [(column: Int, row: Int)] = [], best: (share: Float, parts: [Candidate])?
        let stroke = max(2, Int(capital * 0.17))
        for corner in corners.sorted(by: { $0.ink < $1.ink }) where corner.ink < capital * 0.5 {
            if tried.contains(where: { abs($0.column - corner.column) + abs($0.row - corner.row) <= max(2, piece.height / 12) }) { continue }
            tried.append((corner.column, corner.row))
            let heights = 0..<patches.shades.height
            guard let above = look(patches.part(of: piece, after: heights.map { Int16($0 <= corner.row ? corner.column : piece.maxX + 1) }, before: nil)), case let power = Self.top(above.kinds), power.share > 0.9, Self.sorts[power.kind] == .digit else { continue }
            // (The foot of the power can lie along the letter's own arm: what they share belongs to both.)
            for shared in [0, stroke, stroke * 2] {
                let line = heights.map { Int16($0 > corner.row ? piece.maxX + 1 : ($0 > corner.row - stroke ? corner.column + shared : corner.column)) }
                guard let below = look(patches.part(of: piece, after: nil, before: line)), case let letter = Self.top(below.kinds) else { continue }
                if [.small, .capital, .greek].contains(Self.sorts[letter.kind]), letter.share * power.share > max(best?.share ?? 0, 0.5) { best = (letter.share * power.share, [below, above]) }
            }
            if tried.count == 24 { break }
        }
        return best?.parts
    }

    /// Loose dots standing over each thing that's wider than an i, by its place in the list.
    private func dotsOver(_ found: [Candidate]) -> [Int: [Int]] {
        var out: [Int: [Int]] = [:]
        for d in found.indices {
            let dot = found[d].piece
            guard found[d].barEnd == nil, dot.parts == 1, Float(dot.height) < level.capital * 0.34, Float(dot.width) < level.capital * 0.34,
                  found[d].look.bottom < level.baseline - level.capital * 0.6 else { continue }
            let middle = (dot.minX + dot.maxX) / 2
            if let host = found.indices.first(where: { k in
                let piece = found[k].piece
                return k != d && found[k].barEnd == nil && middle >= piece.minX - 1 && middle <= piece.maxX + 1 && piece.minY > dot.minY && piece.maxY > dot.maxY + piece.height / 3
                    && Float(piece.width) >= level.capital * 0.35
            }) { out[host, default: []].append(d) }
        }
        return out
    }

    // MARK: What to make of them together

    /// What sort of character it is, for what goes beside what.
    private enum Sort: Int { case digit, small, capital, greek, sign, open, close, point, comma, slash, money, after, root, bar, other }
    private static let sorts: [Sort] = R.classes.map { c in
        if c.isASCII, c.isNumber { return .digit }
        if c.isASCII, c.isLetter { return c.isLowercase ? .small : .capital }
        switch c {
        case "π", "θ", "ρ", "λ", "μ", "Δ", "α", "β", "σ", "φ", "ω", "Σ", "Ω": return .greek
        case "+", "−", "×", "÷", "=", "<", ">", "≤", "≥", "⩽", "⩾", "±", "≈", "≠", "≡", "·", "*", "→", "∝", "~": return .sign
        case "(", "[", "{": return .open
        case ")", "]", "}": return .close
        case ".": return .point
        case ",", ";", ":": return .comma
        case "/", "\\": return .slash
        case "£", "$", "€": return .money
        case "%", "°", "!", "'", "\"", "?": return .after
        case "√", "∛", "∫", "∠": return .root
        case "|": return .bar
        default: return .other
        }
    }

    /// Letters drawn like a 0 or a 1, that nobody uses for a number.
    private static func isWordy(_ c: Character) -> Bool { c == "o" || c == "O" || c == "l" || c == "I" }

    /// How often one character comes straight after another in maths and in words, roughly.
    private static func goes(_ a: Int?, _ b: Int, spaced: Bool) -> Float {
        let to = sorts[b]
        let isTimes = R.classes[b] == "×" || R.classes[b] == "÷"
        guard let a else { return to == .small ? 0.5 : (to == .bar ? 0.4 : (to == .slash || isTimes ? 0.02 : 1)) }
        let from = sorts[a]
        if from == .sign || from == .open || from == .slash || from == .root {
            // Nothing to divide or multiply yet.
            if to == .slash || isTimes || to == .after && R.classes[b] != "'" && R.classes[b] != "\"" { return 0.02 }
        }
        if (R.classes[a] == "×" || R.classes[a] == "÷"), to == .sign, spaced || R.classes[b] != "−" && R.classes[b] != "+" { return 0.05 }
        if spaced { return to == .small ? 0.7 : (to == .capital ? 0.5 : (to == .bar ? 0.4 : 1)) }
        switch (from, to) {
        case (.digit, .digit): return 1
        case (.digit, .small): return 0.25
        case (.digit, .capital): return 0.05
        case (.digit, .bar): return 0.08
        case (.small, .digit), (.capital, .digit): return 0.04
        case (.small, .small): return 1
        case (.small, .capital): return 0.02
        case (.small, .bar), (.capital, .bar): return 0.08
        case (.capital, .small): return 0.6
        case (.capital, .capital): return 0.2
        case (.point, .small), (.point, .capital), (.comma, .small), (.comma, .capital): return 0.08
        case (.money, .small), (.money, .capital), (.money, .bar): return 0.005
        case (.slash, .small), (.root, .small), (.sign, .small), (.open, .small): return 0.5
        case (.slash, .capital), (.root, .capital), (.sign, .capital), (.open, .capital): return 0.15
        case (.bar, .small): return 0.5
        case (.bar, .digit): return 0.6
        default: return 1
        }
    }

    /// For each character of a run with no spaces in it, whether it's in a number (1), in a word
    /// (−1) or neither (0), going by the nearest ones on either side that can't be mistaken: an
    /// o after a digit is a nought, and an o on its own is too.
    private func company(_ chain: [(at: Int, joined: Int)], _ found: [Candidate]) -> [Int] {
        let kinds = chain.map { R.classes[Self.top(found[$0.at].kinds).kind] }
        func isUnsettled(_ k: Int) -> Bool {
            let shares = found[chain[k].at].kinds
            return Self.isWordy(kinds[k]) || (kinds[k] == "0" || kinds[k] == "1") && "oOlI".contains { shares[R.index[$0]!] > 0.02 }
        }
        return chain.indices.map { k in
            func nearest(_ step: Int) -> Character? {
                var at = k
                while true {
                    let joint = step < 0 ? at : at + 1
                    guard joint > 0, joint < chain.count, chain[joint].joined == 0 else { return nil }
                    at += step
                    if !isUnsettled(at) { return kinds[at] }
                }
            }
            let left = nearest(-1), right = nearest(1)
            func isLetter(_ c: Character?) -> Bool { c.map { $0.isASCII && $0.isLetter } ?? false }
            func isDigit(_ c: Character?) -> Bool { c.map { $0.isASCII && $0.isNumber || $0 == "." || $0 == "," } ?? false }
            if isDigit(left) { return 1 }
            if isLetter(left) { return isDigit(right) ? 0 : -1 }
            if isLetter(right) { return left == nil ? -1 : 0 }
            return isDigit(right) ? 1 : 2
        }
    }

    /// The point of a power, x^0.5, is as high as a dot for "times" is: it's told by the digits
    /// beside it, that it's level with the feet of.
    private func points(_ found: inout [Candidate]) {
        let dots = ["·", ".", "•"].map { Self.kind($0) }, point = Self.kind(".")
        guard found.count >= 3 else { return }
        for k in 1..<(found.count - 1) {
            let one = found[k], a = found[k - 1], b = found[k + 1]
            func isDigit(_ c: Candidate) -> Bool { let top = Self.top(c.kinds); return top.kind < 10 && c.places[1] > 0.5 }
            guard one.barEnd == nil, one.piece.parts == 1, one.look.bottom - one.look.top < level.capital * 0.3, isDigit(a), isDigit(b),
                  abs(one.look.bottom - (a.look.bottom + b.look.bottom) / 2) < max(1, level.capital * 0.1), abs(a.look.bottom - b.look.bottom) < max(1, level.capital * 0.08),
                  Float(b.piece.minX - a.piece.maxX) < level.capital * 0.75 else { continue }
            let sum = dots.reduce(0) { $0 + one.kinds[$1] }
            guard sum > 0.3 else { continue }
            for dot in dots { found[k].kinds[dot] = 0 }
            found[k].kinds[point] = sum
            found[k].places = [0.02, 0.98, 0]
        }
    }

    /// The bars of |x − 3|: in many fonts nothing but what's round them tells them from an l or an
    /// I. Two plain uprights alike, close round a sum, a number or one letter.
    private func bars(_ found: inout [Candidate]) {
        let l = Self.kind("l"), i = Self.kind("I"), bar = Self.kind("|")
        func plain(_ k: Int) -> Float { found[k].kinds[l] + found[k].kinds[i] + found[k].kinds[bar] }
        let uprights = found.indices.filter { plain($0) >= 0.85 && found[$0].places[1] < 0.5 && found[$0].look.width < level.capital * 0.3 }
        guard uprights.count >= 2 else { return }
        let gaps = spaces(found)
        func character(_ k: Int) -> Character { R.classes[Self.top(found[k].kinds).kind] }
        func isLetter(_ k: Int) -> Bool { character(k).isASCII && character(k).isLetter }
        var k = 0
        while k + 1 < uprights.count {
            let (a, b) = (uprights[k], uprights[k + 1])
            let (la, lb) = (found[a].look, found[b].look)
            // (Their own blank either side is wider than a letter's in some fonts: the same at both ends.)
            func blank(_ k: Int) -> Float { Float(found[k].piece.minX - found[k - 1].piece.maxX - 1) / level.capital }
            var isPair = b > a + 1 && blank(a + 1) < 0.42 && blank(b) < 0.42 && abs(blank(a + 1) - blank(b)) < 0.18 && abs((la.bottom - la.top) - (lb.bottom - lb.top)) <= max(1.2, level.capital * 0.06) && abs(la.top - lb.top) <= max(1.2, level.capital * 0.06)
            if a > 0, isLetter(a - 1), gaps[a] < 0.5 { isPair = false }
            if b + 1 < found.count, isLetter(b + 1), gaps[b + 1] < 0.5 { isPair = false }
            if isPair {
                // Not round a word, or part of one.
                var run = 0
                for m in (a + 1)..<b { run = isLetter(m) && !(run > 0 && gaps[m] > 0.5) ? run + 1 : (isLetter(m) ? 1 : 0); if run >= 2 { isPair = false } }
            }
            if isPair {
                for m in [a, b] { let sum = plain(m); found[m].kinds[bar] = max(sum * 0.996, found[m].kinds[bar]); found[m].kinds[l] = sum * 0.002; found[m].kinds[i] = sum * 0.002 }
                k += 2
            } else { k += 1 }
        }
    }

    /// Weighs each character's likely readings against its neighbours' (powers go with powers,
    /// and what's on the line with what's on the line).
    private func context(_ found: inout [Candidate]) {
        let n = found.count, gaps = spaces(found)
        func raised(_ k: Int) -> Int { k > 0 && found[k].places[1] > 0.5 ? 1 : (k > 0 && found[k].places[2] > 0.5 ? 2 : 0) }
        var chains: [[(at: Int, joined: Int)]] = []   // joined: 0 beside the last, 1 a space between, 2 something else between
        var main: [(at: Int, joined: Int)] = [], small: [(at: Int, joined: Int)] = []
        for k in 0..<n {
            let level = raised(k)
            if level == 0 {
                if !small.isEmpty { chains.append(small); small = [] }
                main.append((k, main.isEmpty ? 0 : (main.last!.at != k - 1 ? 2 : (gaps[k] > 0.5 ? 1 : 0))))
            } else {
                if let last = small.last, raised(last.at) != level { chains.append(small); small = [] }
                small.append((k, small.isEmpty ? 0 : (gaps[k] > 0.5 ? 1 : 0)))
            }
        }
        if !small.isEmpty { chains.append(small) }
        if !main.isEmpty { chains.append(main) }
        // (A formula in capitals, V = I × R, may have an I in it.)
        let isFormula = found.indices.contains { k in
            let top = Self.top(found[k].kinds)
            func isLetter(_ m: Int) -> Bool { found.indices.contains(m) && { $0.isASCII && $0.isLetter }(R.classes[Self.top(found[m].kinds).kind]) }
            return top.share > 0.9 && Self.sorts[top.kind] == .capital && R.classes[top.kind] != "I" && !(isLetter(k - 1) && gaps[k] < 0.5) && !(isLetter(k + 1) && gaps[k + 1] < 0.5)
        }
        // (Beside a β or a θ it may well be an α, drawn like an a in some fonts.)
        let isAngles = found.contains { let top = Self.top($0.kinds); return top.share > 0.8 && Self.sorts[top.kind] == .greek && !"πΣΔ".contains(R.classes[top.kind]) }
        for chain in chains {
            let beside = company(chain, found)
            // (What a line's fraction or root is followed by is read as a line of its own, "× π × 6²": an x
            // with a number or a π standing clear after it would be nothing.)
            let startsWithTimes = chain.count > 1 && chain[1].joined == 1 && found[chain[0].at].kinds[Self.kind("×")] > 0.05
                && { let next = R.classes[Self.top(found[chain[1].at].kinds).kind]; return next.isNumber || "π√∛".contains(next) }()
            for (k, link) in chain.enumerated() {
                var shares = found[link.at].kinds
                // (In a number, or on its own, it isn't an o or an l. In a word it may yet be a digit.)
                // Old-style, a nought is an o to the last pixel.
                if beside[k] > 0 { shares[0] += shares[Self.kind("o")] * 0.98; shares[Self.kind("o")] *= 0.02 }
                for c in ["o", "O", "l", "I"] as [Character] where beside[k] > 0 { shares[R.index[c]!] *= beside[k] == 1 ? 0.0005 : (c == "I" ? (isFormula ? 3 : 0.5) : (c == "l" ? 0.1 : (c == "o" ? 0.0001 : 0.003))) }
                if beside[k] == -1 { shares[0] *= 0.2; shares[1] *= 0.2 }
                if isAngles, beside[k] >= 0 { shares[Self.kind("α")] *= 10 }
                // The first letter of a word: In and It and Is, but ln 5.
                if k == 0 || chain[k].joined == 1, shares[Self.kind("I")] + shares[Self.kind("l")] > 0.5, k + 1 < chain.count, chain[k + 1].joined == 0 {
                    func next(_ step: Int) -> Character? { k + step < chain.count ? R.classes[Self.top(found[chain[k + step].at].kinds).kind] : nil }
                    // ("ln 5", "ln(x)", "ln x", but "In all", "Instructions".)
                    let isWord = next(2)?.isLetter == true && (chain[k + 2].joined == 0 || (3...7).contains { next($0 - 1)?.isLetter == true && next($0)?.isLetter == true && chain[k + $0].joined == 0 })
                    if next(1) == "n", !isWord { shares[Self.kind("I")] *= 0.003 } else if let c = next(1), "nfstmdr".contains(c) { shares[Self.kind("l")] *= 0.03 }
                }
                // A times sign stands evenly between two things: "2x − 3" has none.
                if shares[Self.kind("×")] > 0.001 {
                    let before = k > 0 && chain[k].joined != 2 ? chain[k].joined == 1 : nil as Bool?, after = k + 1 < chain.count ? chain[k + 1].joined == 1 : nil as Bool?
                    if k == 0, startsWithTimes { shares[Self.kind("x")] *= 0.05; shares[Self.kind("X")] *= 0.05 }
                    else if k == 0 || k + 1 == chain.count && chain[k].at + 1 >= found.count { shares[Self.kind("×")] *= 0.05 }
                    if !(k == 0 && startsWithTimes), let before, let after, before != after { shares[Self.kind("×")] *= 0.05 }
                }
                // (Shared out again among the characters; how likely it is to be none of them stays.)
                let known = 1 - shares[Self.junk], total = shares.dropLast().reduce(0, +)
                if total > 0 { for c in 0..<Self.junk { shares[c] *= known / total } }
                found[link.at].kinds = shares
            }
            let choices: [[(kind: Int, share: Float)]] = chain.map { link in
                let shares = found[link.at].kinds, least = 0.002 * (1 - shares[Self.junk])
                let some = shares.indices.filter { $0 != Self.junk && shares[$0] > least }.sorted { shares[$0] > shares[$1] }.prefix(6).map { ($0, shares[$0]) }
                return some.isEmpty ? [(Self.top(shares).kind, max(Self.top(shares).share, 1e-4))] : Array(some)
            }
            func weight(_ k: Int, _ a: Int, _ b: Int) -> Float {
                chain[k].joined == 2 ? 1 : Self.goes(choices[k - 1][a].kind, choices[k][b].kind, spaced: chain[k].joined == 1)
            }
            var forward = [[Float]](), backward = choices.map { [Float](repeating: 1, count: $0.count) }
            for k in choices.indices {
                var row = choices[k].indices.map { b -> Float in
                    let before: Float = k == 0 ? (startsWithTimes ? 1 : Self.goes(nil, choices[k][b].kind, spaced: false)) : choices[k - 1].indices.reduce(0) { $0 + forward[k - 1][$1] * weight(k, $1, b) }
                    return before * choices[k][b].share
                }
                let total = row.reduce(0, +)
                if total > 0 { row = row.map { $0 / total } }
                forward.append(row)
            }
            for k in choices.indices.dropLast().reversed() {
                var row = choices[k].indices.map { a in choices[k + 1].indices.reduce(Float(0)) { $0 + weight(k + 1, a, $1) * choices[k + 1][$1].share * backward[k + 1][$1] } }
                let total = row.reduce(0, +)
                if total > 0 { row = row.map { $0 / total } }
                backward[k] = row
            }
            for k in choices.indices {
                let both = choices[k].indices.map { forward[k][$0] * backward[k][$0] }, total = both.reduce(0, +)
                guard total > 0 else { continue }
                let mass = choices[k].reduce(0) { $0 + $1.share }
                for (c, share) in zip(choices[k], both) { found[chain[k].at].kinds[c.kind] = share / total * mass }
            }
            // Something that never comes there (a slash first of all, "×" after "=") is misread,
            // whatever it looks like.
            for k in chain.indices where chain[k].joined != 2 {
                let own = Self.top(found[chain[k].at].kinds).kind, last = k > 0 ? Self.top(found[chain[k - 1].at].kinds).kind : nil
                if k == 0, chain[k].at > 0 || startsWithTimes { continue }
                if Self.goes(last, own, spaced: chain[k].joined == 1) <= 0.03, Self.sorts[own] != .capital { found[chain[k].at].doubt = min(found[chain[k].at].doubt, 0.6) }
            }
        }
    }

    /// A letter by itself, the x of "x₃", has nothing beside it to say which size it is: where both are as
    /// likely it's the small one, and as sure as the two together.
    private func cases(_ found: inout [Candidate]) {
        for (small, big) in Self.pairs {
            for k in found.indices where found[k].barEnd == nil {
                let sum = found[k].kinds[small] + found[k].kinds[big]
                if sum > 0.9, found[k].kinds[small] >= 0.3, found[k].kinds[big] >= 0.05 { found[k].kinds[small] = sum * 0.999; found[k].kinds[big] = sum * 0.001 }
            }
        }
    }
    private static let pairs = "coxsuvwz".map { (LineReader.kind($0), LineReader.kind(Character($0.uppercased()))) }

    /// ½ and ⅔ set as one character: a small number at the top of the line, a slash and a small number standing
    /// on it, hard up against each other. Told from those three, as each fraction isn't a shape of its own to
    /// the reader, and a third and two thirds look much the same as a whole.
    private func fractions(_ found: inout [Candidate]) {
        let capital = level.capital, base = level.baseline, slash = Self.kind("/")
        // What each could be as a digit: at that height, hard up against a slash, it's nothing else.
        func digits(_ k: Int) -> [(digit: Character, share: Float)] {
            guard found[k].barEnd == nil, found[k].look.bottom - found[k].look.top < capital * 0.78 else { return [] }
            var shares = "123456789".map { (digit: $0, share: found[k].kinds[Self.kind($0)]) }
            shares[0].share += "lI|".reduce(0) { $0 + found[k].kinds[Self.kind($1)] }
            return shares.reduce(0) { $0 + $1.share } > 0.15 ? shares : []
        }
        var k = 0
        while k + 2 < found.count {
            defer { k += 1 }
            guard Self.top(found[k + 1].kinds).kind == slash else { continue }
            let over = digits(k), under = digits(k + 2)
            let could = over.flatMap { a in under.compactMap { b in Self.vulgar["\(a.digit)/\(b.digit)"].map { (whole: $0, share: a.share * b.share) } } }
            // (The likeliest two digits have to be a fraction there's a character for, not the next best.)
            guard let best = could.max(by: { $0.share < $1.share }), let a = over.map(\.share).max(), let b = under.map(\.share).max(), best.share >= a * b else { continue }
            let whole = best.whole, sure = best.share / could.reduce(0) { $0 + $1.share }
            let first = found[k].look, middle = found[k + 1].look, last = found[k + 2].look, reach = Int(capital * 0.2)
            guard first.top < base - capital * 0.8, first.bottom < base - capital * 0.25, last.top > base - capital * 0.72, last.bottom > base - capital * 0.15,
                  last.bottom < base + capital * 0.2, middle.bottom - middle.top > capital * 0.8,
                  found[k + 1].piece.minX - found[k].piece.maxX < reach, found[k + 2].piece.minX - found[k + 1].piece.maxX < reach else { continue }
            var one = found[k]
            for part in found[(k + 1)...(k + 2)] {
                one.piece.labels += part.piece.labels; one.piece.parts += part.piece.parts
                one.piece.minX = min(one.piece.minX, part.piece.minX); one.piece.maxX = max(one.piece.maxX, part.piece.maxX)
                one.piece.minY = min(one.piece.minY, part.piece.minY); one.piece.maxY = max(one.piece.maxY, part.piece.maxY)
            }
            one.look.top = min(first.top, middle.top); one.look.bottom = max(last.bottom, middle.bottom); one.look.width = Float(one.piece.width)
            // (To everything after, it's what a half is.)
            one.kinds = one.kinds.map { _ in 0 }
            one.kinds[Self.kind("½")] = sure; one.kinds[Self.junk] = 1 - sure
            one.places = [1, 0, 0]
            one.fraction = whole
            found.replaceSubrange(k...(k + 2), with: [one])
        }
    }
    private static let vulgar: [String: Character] = ["1/2": "½", "1/3": "⅓", "2/3": "⅔", "1/4": "¼", "3/4": "¾", "1/5": "⅕", "2/5": "⅖", "3/5": "⅗", "4/5": "⅘",
                                                      "1/6": "⅙", "5/6": "⅚", "1/7": "⅐", "1/8": "⅛", "3/8": "⅜", "5/8": "⅝", "7/8": "⅞", "1/9": "⅑"]

    /// The limits of an integral stand at the two ends of its sign, one over the other: they're put
    /// in order, the lower first, as raised and lowered whatever their height (a sign drawn tall
    /// has them further off the line than any power). Returns whose limit each character is, by the
    /// sign's place in the list, and leaves the sign's own reading as it is.
    private func limits(_ found: inout [Candidate]) -> [Int: Int] {
        let integral = Self.kind("∫")
        var out: [Int: Int] = [:]
        var k = 0
        while k < found.count {
            defer { k += 1 }
            let sign = found[k].look, tall = sign.bottom - sign.top
            guard found[k].barEnd == nil, found[k].kinds[integral] > 0.5, tall > level.capital * 1.05 else { continue }
            let middle = (sign.top + sign.bottom) / 2
            var over: [Candidate] = [], under: [Candidate] = [], next = k + 1
            // How far along each has got: the lower one is tucked in under the slant of the sign.
            var overEnd = Float(found[k].piece.maxX), underEnd = Float(found[k].piece.minX + found[k].piece.maxX) / 2
            while next < found.count {
                let one = found[next], look = one.look, height = look.bottom - look.top
                guard one.barEnd == nil, height < tall * 0.6, height < level.capital * 0.95 else { break }
                // (Typed on the line, "∫_0^1": the mark itself says that what follows is a limit.)
                if one.kinds[Self.kind("_")] > 0.5 { break }
                let centre = (look.top + look.bottom) / 2, left = Float(one.piece.minX)
                // (Clear of the middle of the line, where the first thing to be integrated is.)
                if centre < middle - tall * 0.16, look.bottom < middle + tall * 0.1, left - overEnd < level.capital * 0.5, one.places[0] < 0.5 || centre < middle - tall * 0.3 {
                    over.append(one); overEnd = Float(one.piece.maxX)
                } else if centre > middle + tall * 0.16, look.top > middle - tall * 0.1, left - underEnd < level.capital * 0.75, one.places[0] < 0.5 || centre > middle + tall * 0.3 {
                    under.append(one); underEnd = max(underEnd, Float(one.piece.maxX))
                } else { break }
                next += 1
            }
            guard !over.isEmpty || !under.isEmpty else { continue }
            for i in over.indices { over[i].places = [0, 1, 0]; over[i].isLimit = true }
            for i in under.indices { under[i].places = [0, 0, 1]; under[i].isLimit = true }
            found.replaceSubrange((k + 1)..<next, with: under + over)
            for at in (k + 1)..<next { out[at] = k }
            k = next - 1
        }
        return out
    }

    private func doubts(_ found: inout [Candidate], limits: [Int: Int]) {
        // A power stands right after what it's a power of, never after a sign or a space.
        let gaps = spaces(found)
        for k in found.indices.dropFirst() where found[k].places[0] < 0.5 && found[k - 1].places[0] >= 0.5 && limits[k] == nil {
            let last = Self.sorts[Self.top(found[k - 1].kinds).kind]
            // (Nor is it as big as it would be on the line.)
            let kind = Self.top(found[k].kinds).kind, table = level.isOld ? network.old : network.level, usual = (table[kind * 8] - table[kind * 8 + 1]) * level.capital
            if Self.sorts[kind] == .small || Self.sorts[kind] == .digit, found[k].look.bottom - found[k].look.top > usual * 1.04 + 1 { found[k].doubt = min(found[k].doubt, 0.5) }
            if gaps[k] > 0.5 || last == .sign || last == .open || last == .slash || last == .root { found[k].doubt = min(found[k].doubt, 0.5) }
        }
        for i in found.indices {
            // A dot over a digit marks a recurring decimal.
            let one = found[i].piece
            // An upright much taller than the text is a line of a table more likely than a bar.
            if R.classes[Self.top(found[i].kinds).kind] == "|", Float(one.height) > level.capital * 1.5 { found[i].doubt = min(found[i].doubt, 0.5) }
            // On a rule the tail of a comma is lost in it, and of a y now and then.
            if let rule, abs(one.maxY + 2 - rule.lowerBound) <= 2, "vV".contains(R.classes[Self.top(found[i].kinds).kind]) { found[i].doubt = min(found[i].doubt, 0.5) }
            if let rule, one.maxY + 3 >= rule.lowerBound, one.minY <= rule.upperBound, ".:".contains(R.classes[Self.top(found[i].kinds).kind]) { found[i].doubt = min(found[i].doubt, 0.5) }
            guard found[i].barEnd == nil else { continue }
            for j in found.indices where j != i && found[j].barEnd == nil {
                let other = found[j].piece
                // Something right over or under it that isn't part of it.
                let overlap = min(one.maxX, other.maxX) - max(one.minX, other.minX) + 1
                let slight = min(one.width, other.width)
                let isWithin = one.parts > 1 && other.minY > one.minY && other.maxY < one.maxY
                // (Two limits of one integral, or a limit and its sign.)
                if let sign = limits[i] ?? limits[j], sign == limits[i] ?? i, sign == limits[j] ?? j { continue }
                if overlap * 10 >= slight * 7, one.maxY < other.minY || other.maxY < one.minY || isWithin {
                    found[i].doubt = min(found[i].doubt, 0.4)
                }
            }
        }
    }

    /// What a fraction or a root that is one character says, by the small digits in it: its two
    /// either side of the slash, or the one in the crook of the root. Nil if it isn't one of
    /// those, or its digits run into the rest of it.
    private func byItsDigits(_ one: Candidate) -> (sign: Character, sureness: Float)? {
        let sign = R.classes[Self.top(one.kinds).kind]
        guard "½¼¾∛".contains(sign) else { return nil }
        let own = patches.all.filter { one.piece.labels.contains($0.label) && $0.count >= 4 }
        guard own.count >= 2, let tallest = own.max(by: { $0.height < $1.height }), tallest.height * 10 >= one.piece.height * 8 else { return nil }
        func digit(_ patches: [R.Patch]) -> (digit: Character, share: Float)? {
            guard !patches.isEmpty else { return nil }
            let kinds = candidate(R.Piece(patches)).shape
            let shares = (1...9).map { kinds[R.index[Character(String($0))]!] }
            guard let best = shares.indices.max(by: { shares[$0] < shares[$1] }) else { return nil }
            return (Character(String(best + 1)), shares[best] / max(kinds.reduce(0, +), 1e-6))
        }
        let rest = own.filter { $0.label != tallest.label }, middle = (one.piece.minY + one.piece.maxY) / 2
        if sign == "∛" {
            guard let index = digit(rest.filter { ($0.minX + $0.maxX) / 2 < (tallest.minX + tallest.maxX) / 2 }) else { return nil }
            if index.digit == "4" { return ("∜", index.share) }
            return index.digit == "3" ? (sign, 1) : (sign, 0.3)
        }
        guard let top = digit(rest.filter { ($0.minY + $0.maxY) / 2 < middle }), let foot = digit(rest.filter { ($0.minY + $0.maxY) / 2 >= middle }) else { return nil }
        guard let made = Self.vulgar["\(top.digit)/\(foot.digit)"] else { return (sign, 0.3) }
        return made == sign ? (sign, 1) : (made, min(top.share, foot.share))
    }

    private func written(_ found: [Candidate]) -> R.Line? {
        guard !found.isEmpty else { return nil }
        // (⅓ and ∜ that weren't parted into their digits are told from ½ and ∛, the only ones of their kind it knows, by those.)
        let signs = Dictionary(uniqueKeysWithValues: found.indices.compactMap { k in found[k].fraction == nil ? byItsDigits(found[k]).map { (k, $0) } : nil })
        func character(_ k: Int) -> Character { found[k].fraction ?? signs[k]?.sign ?? R.classes[Self.top(found[k].kinds).kind] }
        let gaps = spaces(found)
        // (A question's own number or letter looks raised beside something tall: "(b) ∫ x²", "Q12 180 − 360/9".)
        let label = Self.label(found.indices.prefix(6).map(character), gaps)
        // (A degree sign is always up there: "90°", not "90^°".)
        func isRaised(_ k: Int) -> Bool { k >= max(label, 1) && found[k].places[1] > 0.5 && Self.top(found[k].kinds).kind != Self.kind("°") }
        func isLowered(_ k: Int) -> Bool { k >= max(label, 1) && found[k].places[2] > 0.5 }
        var glyphs: [R.Glyph] = [], sureness: [Float] = []
        for (k, one) in found.enumerated() {
            var guesses = R.best(one.kinds)
            if let whole = one.fraction { guesses = [R.Guess(character: whole, probability: Self.top(one.kinds).share)] }
            let box = CGRect(x: one.piece.minX + patches.shades.x0, y: one.piece.minY + patches.shades.y0, width: one.piece.width, height: one.piece.height)
            glyphs.append(R.Glyph(box: box, guesses: guesses, isRaised: isRaised(k), isLowered: isLowered(k)))
            var sure = max(0, (guesses.first?.probability ?? 0) * one.doubt)
            if let told = signs[k] { sure = min(sure, told.sureness) }
            // (A power read as a number beside it is as wrong as a wrong digit.)
            if k > 0 { sure = min(sure, max(one.places[0], one.places[1], one.places[2])) }
            // Whether there's a space between two digits changes the sum: 1 3/4 or 13/4.
            if k > 0, isRaised(k) == isRaised(k - 1), character(k).isNumber, character(k - 1).isNumber { sure = min(sure, max(gaps[k], 1 - gaps[k])) }
            sureness.append(sure)
        }
        // The text, and which glyph each of its characters is.
        var text: [Character] = [], source: [Int?] = [], starts: [Int] = [0]
        // What a root's bar goes over is put in brackets, unless it's just a number or a letter
        // with nothing straight after it to be taken in too.
        var closes: [Int: Int] = [:], opens = Set<Int>()
        for k in found.indices {
            guard let end = found[k].barEnd else { continue }
            let under = found.indices.filter { $0 > k && found[$0].midX <= Float(end) + 1 }
            guard let last = under.last else { continue }
            let isNumber = under.allSatisfy { !isRaised($0) && !isLowered($0) && (character($0).isNumber || character($0) == ".") } || under.count == 1
            let next = last + 1 < found.count && gaps[last + 1] < 0.5 && !isRaised(last + 1) ? character(last + 1) : " "
            if !isNumber || next.isLetter || next.isNumber || next == "." || next == "(" { opens.insert(k); closes[last, default: 0] += 1 }
        }
        // (The index of a root, set small and high in front of it: "³√27".)
        func rootIndex(_ k: Int) -> Character? {
            guard k + 1 < found.count, character(k + 1) == "√", let sign = ["3": "∛", "4": "∜"][character(k)] as Character?, gaps[k + 1] < 0.5,
                  k == 0 || gaps[k] > 0.5 || "+−×÷=(".contains(character(k - 1)),
                  Float(found[k].piece.height) < level.capital * 0.76, Float(found[k].piece.maxY) < level.baseline - level.capital * 0.2 else { return nil }
            return sign
        }
        func close(_ k: Int) { for _ in 0..<(closes[k] ?? 0) { text.append(")"); source.append(nil) } }
        var i = 0
        while i < found.count {
            if i > 0, gaps[i] > 0.5 { text.append(" "); source.append(nil); starts.append(text.count) }
            let up = isRaised(i), down = isLowered(i)
            if let sign = rootIndex(i) { text.append(sign); source.append(i); if opens.contains(i + 1) { text.append("("); source.append(nil) }; close(i + 1); i += 2; continue }
            guard up || down else {
                text.append(character(i)); source.append(i)
                if opens.contains(i) { text.append("("); source.append(nil) }
                close(i); i += 1; continue
            }
            var end = i
            while end + 1 < found.count, isRaised(end + 1) == up, isLowered(end + 1) == down { end += 1 }
            if up, end == i, end + 1 < found.count, gaps[end + 1] < 0.5 {
                // The mark ^ itself, typed out: "2^(1/3)", "5^3". What's after it is on the line, which
                // is never so after a power of N.
                let next = character(end + 1)
                if "N^".contains(character(i)), next.isNumber || "(-−".contains(next) || next.isLetter {
                    text.append("^"); source.append(i); close(i); i = end + 1; continue
                }
                // The ring of a % sign, "20%", parted from the rest of it.
                if "0oO°".contains(character(i)), next == "%" { i = end + 1; continue }
            }
            text.append(up ? "^" : "_"); source.append(nil)
            // (Limits always in brackets: "∫_4^1 2x" with its space closed up would go up to 12.)
            let isBracketed = end > i || found[i].isLimit
            if isBracketed { text.append("("); source.append(nil) }
            for k in i...end { text.append(character(k)); source.append(k) }
            if isBracketed { text.append(")"); source.append(nil) }
            for k in i...end { close(k) }
            i = end + 1
        }
        let ends = starts.dropFirst().map { $0 - 1 } + [text.count]
        let words = zip(starts, ends).filter { $0 < $1 }.map { start, end in
            let own = source[start..<end]
            return R.Word(range: start..<end, box: own.compactMap { $0 }.reduce(CGRect.null) { $0.union(glyphs[$1].box) },
                          places: own.map { $0.map { glyphs[$0].box } }, sureness: own.compactMap { $0 }.map { sureness[$0] }.min() ?? 0,
                          each: own.map { $0.map { sureness[$0] } })
        }
        let lowest = sureness.indices.min { sureness[$0] < sureness[$1] } ?? 0
        return R.Line(text: String(text), glyphs: glyphs, words: words, confidence: sureness[lowest], lowest: lowest,
                      capital: CGFloat(level.capital), baseline: CGFloat(level.baseline) + CGFloat(patches.shades.y0))
    }

    /// How many of the first characters are a question's number or a part's letter, "(b)", "(iv)", "Q12", with a space after.
    private static func label(_ first: [Character], _ gaps: [Float]) -> Int {
        let isOpen = first.first == "("
        guard isOpen || first.first == "Q", first.count >= 3 else { return 0 }
        let inside = first.dropFirst().prefix { isOpen ? $0 != ")" : $0.isNumber }
        let end = inside.count + (isOpen ? 2 : 1)
        guard end < first.count, !inside.isEmpty, inside.count <= (isOpen ? 4 : 2), gaps[end] > 0.5, !"=+−×÷/".contains(first[end]),
              inside.allSatisfy(\.isNumber) && inside.count <= 2 || inside.count == 1 && "abcdefgh".contains(inside.first!) || inside.allSatisfy({ "ivx".contains($0) }) else { return 0 }
        return end
    }

    // MARK: Spaces

    /// How likely there's a space before each character. Told by the blank between it and the
    /// one before, less the blank those two have beside them anyway, and by how wide the line's
    /// other blanks are; in a fixed-width font by the cells the characters stand in.
    private func spaces(_ found: [Candidate]) -> [Float] {
        var out = [Float](repeating: 0, count: found.count)
        guard found.count >= 2 else { return out }
        let capital = level.capital, table = level.isOld ? network.old : network.level
        func place(_ k: Int) -> Int { k > 0 && found[k].places[1] > 0.5 ? 1 : (k > 0 && found[k].places[2] > 0.5 ? 2 : 0) }
        // The blank over what's usual, and how sure that is.
        var over = [Float](repeating: 0, count: found.count), spread = over
        for k in 1..<found.count {
            let a = found[k - 1], b = found[k], ka = Self.top(a.kinds).kind, kb = Self.top(b.kinds).kind
            let sa: Float = place(k - 1) == 0 ? 1 : 0.72, sb: Float = place(k) == 0 ? 1 : 0.72
            let right = Float(a.barEnd ?? a.piece.maxX)
            over[k] = (Float(b.piece.minX) - right - 1) / capital - table[ka * 8 + 5] * sa - table[kb * 8 + 4] * sb
            let ra = min(table[ka * 8 + 7], 0.2), lb = min(table[kb * 8 + 6], 0.2)
            spread[k] = (ra * ra + lb * lb + 0.03 * 0.03 + pow(0.5 / capital, 2)).squareRoot() + (place(k - 1) != place(k) ? 0.05 : 0)
        }
        func density(_ x: Float, _ s: Float) -> Float { exp(-0.5 * x * x / (s * s)) / s + 0.002 }
        var best = -Float.infinity, wide: Float = 0.38, loose: Float = 0
        for w in stride(from: Float(0.24), through: 0.74, by: 0.04) {
            for t in [Float(-0.05), 0, 0.05] {
                var total = -0.4 * abs(log(w / 0.38)) * 3 - (t == 0 ? 0 : 1)
                for k in 1..<found.count where place(k) == place(k - 1) || place(k) == 0 {
                    total += log(0.75 * density(over[k] - t, spread[k]) + 0.25 * density(over[k] - t - w, (spread[k] * spread[k] + 0.0016).squareRoot()))
                }
                if total > best { best = total; wide = w; loose = t }
            }
        }
        for k in 1..<found.count {
            if over[k] - loose >= wide { out[k] = 1; continue }
            let without = 0.75 * density(over[k] - loose, spread[k]), with = 0.25 * density(over[k] - loose - wide, (spread[k] * spread[k] + 0.0016).squareRoot())
            out[k] = over[k] - loose <= 0 ? 0 : with / (with + without)
            if place(k) != 0, place(k - 1) == 0 { out[k] = over[k] > wide * 1.5 ? out[k] : 0 }   // (a power isn't set off by a space)
        }
        // Fixed-width: every character on the line in the middle of a cell of the same width.
        let main = found.indices.filter { place($0) == 0 && found[$0].barEnd == nil }
        let narrow = main.filter { Float(found[$0].piece.width) < capital * 0.36 && !found[$0].isCut }
        if main.count >= 4, narrow.count >= 1 {
            var pitch: Float = 0, least: Float = 0.085
            for p in stride(from: capital * 0.72, through: capital * 1.02, by: capital * 0.004) {
                var sum: Float = 0, count: Float = 0
                for (a, b) in zip(main, main.dropFirst()) where b == a + 1 {
                    let cells = (found[b].midX - found[a].midX) / p, off = cells - max(cells.rounded(), 1)
                    sum += off * off; count += 1
                }
                guard count >= 3 else { break }
                let rms = (sum / count).squareRoot()
                if rms < least { least = rms; pitch = p }
            }
            if pitch > 0 {
                for (a, b) in zip(main, main.dropFirst()) {
                    if b == a + 1 {
                        let cells = (found[b].midX - found[a].midX) / pitch
                        out[b] = cells >= 1.5 ? 1 : 0
                    } else {
                        // A power between them, in cells of its own size.
                        out[b] = Float(found[b].piece.minX - found[b - 1].piece.maxX) / pitch > 0.75 + (pitch - Float(found[b].piece.width)) / pitch / 2 ? 1 : 0
                    }
                }
            }
        }
        return out
    }
}
