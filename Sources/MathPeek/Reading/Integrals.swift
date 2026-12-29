import CoreGraphics
import Foundation

/// An integral sign and its limits, found in the ink. Text recognition has no name for the sign
/// (it comes back as S, J, f, [, a bar or nothing at all), and its limits, set small at its two
/// ends one over the other, come back run into it or into the first thing to be integrated.
struct Integral: Sendable {
    /// The sign, in the picture's pixels.
    var sign: CGRect
    /// The ink of each limit: none for an integral without them.
    var lower: [CGRect]
    var upper: [CGRect]
    /// The left edge of the first thing to be integrated, and the height of a capital there.
    var edge: CGFloat
    var tall: CGFloat

    var marks: [CGRect] { [sign] + lower + upper }
    var box: CGRect { marks.reduce(sign) { $0.union($1) } }
}

extension Ink {
    /// Whether the ink that fills `box` is an integral sign: one thin stroke, upright or leaning to
    /// the right, that hooks over to the right at the top and to the left at the foot. An S runs the
    /// other way through its middle; an f has a bar across; a J or a j turns at the foot only; a
    /// bracket's ends turn the same way; a slash's don't turn.
    func isIntegralSign(_ box: CGRect) -> Bool {
        guard box.height >= 14, box.width >= 4, box.width <= box.height * 0.75 else { return false }
        guard let own = stroke(filling: box) else { return false }
        let h = own.height, tall = Double(h)
        // The stem: the middle two fifths, one narrow run of ink in every row.
        let from = h * 3 / 10, to = h * 7 / 10
        var widths: [Int] = []
        for y in from...to {
            guard own.runs[y] == 1 else { return false }
            widths.append(own.right[y] - own.left[y] + 1)
        }
        let thick = Double(widths.sorted()[widths.count / 2])
        guard thick <= max(3, tall * 0.17), Double(widths.max()!) <= max(4, tall * 0.24) else { return false }
        func middle(_ y: Int) -> Double { Double(own.left[y] + own.right[y]) / 2 }
        let span = max(2, (to - from) / 4)
        let high = (0..<span).reduce(0.0) { $0 + middle(from + $1) } / Double(span), low = (0..<span).reduce(0.0) { $0 + middle(to - $1) } / Double(span)
        let lean = (high - low) / Double(to - from - span + 1)
        guard lean >= -0.03, lean <= 0.5 else { return false }
        /// Where the middle of the stem would be in a row, drawn on straight.
        func line(_ y: Int) -> Double { (high + low) / 2 + lean * (Double(from + to) / 2 - Double(y)) }
        let turn = max(1.4, tall * 0.045), half = thick / 2
        var over = -Double.infinity, overBack = Double.infinity, under = Double.infinity, underBack = -Double.infinity
        for y in 0..<(h / 4) where own.runs[y] > 0 {
            over = max(over, Double(own.right[y]) - line(y)); overBack = min(overBack, Double(own.left[y]) - line(y))
        }
        for y in (h - h / 4)..<h where own.runs[y] > 0 {
            under = min(under, Double(own.left[y]) - line(y)); underBack = max(underBack, Double(own.right[y]) - line(y))
        }
        return over >= half + turn && under <= -half - turn && overBack >= -half - turn && underBack <= half + turn
    }

    /// Whether the ink that fills `box` is one straight upright stroke: a bar of |x − 2| drawn tall.
    func isUprightBar(_ box: CGRect) -> Bool {
        guard box.height >= 14, box.width <= max(4, box.height * 0.12), let own = stroke(filling: box) else { return false }
        return own.runs.allSatisfy { $0 == 1 } && own.left.max()! - own.left.min()! <= 1 && own.right.max()! - own.right.min()! <= 1
    }
}

extension Flattener {
    /// The integral signs near pieces of text that may be what's integrated (there's a "dx" at the
    /// end of it, however it was read), with their limits.
    /// `roots`: where a root sign was surely read. In a few fonts it's drawn without its bar, as a
    /// stroke that turns at its two ends much as this one does.
    func integrals(near pieces: [(box: CGRect, tall: CGFloat?, text: String)], roots: [CGRect]) -> [Integral] {
        let measured = pieces.filter { $0.tall != nil }
        guard !measured.isEmpty else { return [] }
        let areas = pieces.flatMap { piece -> [(area: CGRect, tall: CGFloat)] in
            // (In a small area, by any of the text: what's by the sign may have been read as anything.)
            guard pieces.count <= 12 || piece.text.contains(where: { "dD∫".contains($0) }) else { return [] }
            let nearest = measured.filter { other in piece.tall.map { other.tall! < $0 * 0.85 } ?? true }.min { hypot($0.box.midX - piece.box.midX, $0.box.midY - piece.box.midY) < hypot($1.box.midX - piece.box.midX, $1.box.midY - piece.box.midY) }
            // (A line with a fraction in it measures too big: the size of the text beside it is tried as well.)
            let sizes = [piece.tall, nearest?.tall].compactMap { $0 }.filter { $0 >= 8 }
            // (A stretch of it may not have been read at all, a fraction before the "dx".)
            return sizes.map { tall in
                (CGRect(x: piece.box.minX - tall * 12, y: piece.box.midY - tall * 4, width: piece.box.width + tall * 17, height: tall * 8), tall)
            }
        }
        let found = areas.mapAtOnce { signs(in: $0.area, tall: $0.tall) }.flatMap { $0 }
        var kept: [Integral] = []
        for one in found.sorted(by: { $0.marks.count > $1.marks.count }) where !kept.contains(where: { $0.sign.insetBy(dx: -2, dy: -2).intersects(one.sign) }) {
            guard !roots.contains(where: { $0.contains(CGPoint(x: one.sign.midX, y: one.sign.midY)) }) else { continue }
            // (With a "dx", a "dt" to end it, somewhere along its line, unless nothing could be made of that.)
            guard pieces.contains(where: { piece in
                piece.box.maxX > one.sign.maxX && piece.box.minY < one.sign.maxY && piece.box.maxY > one.sign.minY
                    && (piece.text.isEmpty || piece.text.range(of: #"[dD]\s?[A-Za-z0θ×]"#, options: .regularExpression) != nil)
            }) else { continue }
            kept.append(one)
        }
        return kept
    }

    private func signs(in area: CGRect, tall near: CGFloat) -> [Integral] {
        let all = ink.patches(in: area).filter { $0.height >= 2 || $0.width >= 3 }.map(\.box)
        guard all.count >= 3, all.count <= 400 else { return [] }
        let edges = area.insetBy(dx: 1, dy: 1)
        return all.compactMap { sign in
            guard sign.height >= near * 0.9, sign.height <= near * 5, edges.contains(sign), ink.isIntegralSign(sign) else { return nil }
            let middle = sign.midY
            let after = all.filter { $0.minX > sign.midX && $0.minX < sign.maxX + near * 14 && $0.minY < middle && $0.maxY > middle && $0 != sign }
            guard !after.isEmpty else { return nil }
            // What follows it on its own level says how big the text is, the d of dx if nothing else,
            // where the size of the line was taken from the sign itself, or from a fraction's top.
            let tallest = after.filter { $0.width >= $0.height * 0.35 && $0.width <= $0.height * 1.8 && $0.height < sign.height * 0.95 }.map(\.height).max()
            let tall = tallest.map { $0 >= 8 && (near > $0 * 1.3 || near < $0 * 0.85) ? $0 : near } ?? near
            guard sign.height >= tall * 1.12 else { return nil }
            // (The limits typed on the line, "∫_0^1", are read along with it.)
            if let next = all.first(where: { $0.minX > sign.midX && $0.minX - sign.maxX < tall * 0.6 && $0.midY > middle }), next.height <= max(3, tall * 0.16), next.width >= tall * 0.35 { return nil }
            func isOnLine(_ box: CGRect) -> Bool {
                abs(box.midY - middle) < tall * 0.18 || (box.minY < middle - tall * 0.2 && box.maxY > middle + tall * 0.2)
            }
            // (An f, an ∫ with nothing after it, a bracket of a table: something has to stand close after it.)
            guard let edge = all.filter({ $0 != sign && $0.minX > sign.midX && isOnLine($0) }).map(\.minX).min(), edge - sign.maxX <= tall * 5.5 else { return nil }
            // A limit is small, and starts beside its end of the sign; then as far as it goes.
            func limit(isUpper: Bool) -> [CGRect] {
                var chain: [CGRect] = [], end = sign.maxX
                let near = all.filter { box in
                    guard box != sign, box.height <= tall * 0.95, box.midX < edge, box.midX > sign.midX - (isUpper ? 0 : tall * 0.3), !isOnLine(box) else { return false }
                    return isUpper ? box.midY < middle && box.maxY > sign.minY - tall * 0.1 : box.midY > middle && box.minY < sign.maxY + tall * 0.1
                }
                for box in near.sorted(by: { $0.minX < $1.minX }) {
                    guard box.minX - end <= tall * 0.6 else { break }
                    chain.append(box); end = max(end, box.maxX)
                }
                guard let first = chain.first else { return [] }
                // What stands on the bar of a fraction, the π of π/2, may be clear over the sign.
                let own = chain.reduce(first) { $0.union($1) }
                if isUpper {
                    for box in all where box != sign && !chain.contains(box) && box.height <= tall * 0.95 && box.midX > own.minX - tall * 0.2 && box.midX < own.maxX + tall * 0.2
                        && box.maxY <= own.midY && own.minY - box.maxY <= max(tall * 0.3, own.height * 0.4) && box.midX < edge { chain.append(box) }
                }
                return chain
            }
            let upper = limit(isUpper: true), lower = limit(isUpper: false)
            // (One limit without the other: the other wasn't seen, or it's no limit.)
            guard upper.isEmpty == lower.isEmpty else { return nil }
            return Integral(sign: sign, lower: lower, upper: upper, edge: edge, tall: tall)
        }
    }

    /// The lines the integrals are in, with the sign and its limits written in before what's to be
    /// integrated. `expressions`: the lines that have a fraction or a root in them, already set
    /// out from the ink without the integrals. `self.ink` is without them too; `whole` has the limits.
    func withIntegrals(_ expressions: [Expression], _ integrals: [Integral], limitsIn whole: Flattener) -> [Expression] {
        var expressions = expressions
        for one in integrals.sorted(by: { $0.sign.minX > $1.sign.minX }) {
            let box = one.box, tall = one.tall, middle = one.sign.midY
            let own = whole.pieces(of: one)
            if let index = expressions.firstIndex(where: { line in
                line.region.minY < middle && line.region.maxY > middle && line.region.maxX > one.edge && line.region.minX < one.edge + tall * 0.6
            }) {
                var pieces: [(piece: Piece, source: CGRect, group: Int?)] = [], isIn = false
                for piece in expressions[index].pieces {
                    if !isIn, piece.source.maxX > one.sign.midX {
                        if case .stretch(let stretch) = piece.piece, stretch.minX < one.sign.minX {
                            // The line runs on from before the sign to after it.
                            let before = CGRect(x: stretch.minX, y: stretch.minY, width: one.sign.minX - 1 - stretch.minX, height: stretch.height)
                            let after = CGRect(x: one.edge - 1, y: stretch.minY, width: stretch.maxX - one.edge + 1, height: stretch.height)
                            if !ink.patches(in: before).isEmpty { pieces.append((.stretch(before), before, nil)) }
                            pieces += own
                            if after.width > 2 { pieces.append((.stretch(after), after, nil)) }
                            isIn = true
                            continue
                        }
                        pieces += own
                        isIn = true
                    }
                    pieces.append(piece)
                }
                guard isIn else { continue }
                expressions[index].pieces = pieces
                expressions[index].region = expressions[index].region.union(box)
            } else if let line = line(after: one) {
                expressions.append(Expression(pieces: own + line.pieces, region: line.region.union(box), tall: tall, baseline: line.baseline))
            }
        }
        return expressions
    }

    /// ∫, and its limits as _(0)^(π/2).
    private func pieces(of one: Integral) -> [(piece: Piece, source: CGRect, group: Int?)] {
        // (A group of its own, so that nothing's put between its parts.)
        let group = -1 - Int(one.sign.minX), box = one.box
        var pieces: [(piece: Piece, source: CGRect, group: Int?)] = [(.sign("∫"), box, group)]
        func limit(_ marks: [CGRect], _ opening: String) {
            guard let first = marks.first else { return }
            let own = marks.reduce(first) { $0.union($1) }
            pieces.append((.sign(opening), box, group))
            let digits = marks.map(\.height).max() ?? one.tall
            // A fraction, π over 2: a thin mark with something wholly over it and something wholly under it.
            func beside(_ bar: CGRect, over: Bool) -> [CGRect] {
                marks.filter { $0 != bar && $0.midX > bar.minX - digits * 0.5 && $0.midX < bar.maxX + digits * 0.5 && (over ? $0.maxY <= bar.minY + 1 : $0.minY >= bar.maxY - 1) }
            }
            let bar = marks.first { $0.width >= $0.height * 2 && $0.height <= max(3, digits * 0.22) && !beside($0, over: true).isEmpty && !beside($0, over: false).isEmpty }
            if let bar {
                let over = beside(bar, over: true).reduce(CGRect.null) { $0.union($1) }, under = beside(bar, over: false).reduce(CGRect.null) { $0.union($1) }
                // (What's before it: the minus sign of −π/2.)
                let before = marks.filter { $0 != bar && $0.maxX <= min(bar.minX, over.minX, under.minX) + 1 }
                if let first = before.first { pieces.append((.part(before.reduce(first) { $0.union($1) }.insetBy(dx: -1, dy: -1)), box, group)) }
                for (part, sign) in [(over, "/"), (under, "")] {
                    let isOne = marks.filter { part.insetBy(dx: -1, dy: -1).contains($0) }.count == 1
                    pieces.append((.sign(isOne ? "" : "("), box, group))
                    pieces.append((.part(part.insetBy(dx: -1, dy: -1)), box, group))
                    pieces.append((.sign((isOne ? "" : ")") + sign), box, group))
                }
            } else {
                pieces.append((.part(own.insetBy(dx: -1, dy: -1)), box, group))
            }
            pieces.append((.sign(")"), box, group))
        }
        limit(one.lower, "_(")
        limit(one.upper, "^(")
        pieces.append((.sign(" "), box, group))
        return pieces
    }

    /// The rest of a line after an integral sign, as far as it goes without a wide gap.
    private func line(after one: Integral) -> (pieces: [(piece: Piece, source: CGRect, group: Int?)], region: CGRect, baseline: CGFloat)? {
        let tall = one.tall, middle = one.sign.midY
        let band = CGRect(x: one.edge - 1, y: middle - max(tall * 1.45, one.sign.height * 0.7), width: tall * 40, height: max(tall * 2.6, one.sign.height * 1.4))
        var end = one.edge, marks: [CGRect] = []
        for box in ink.patches(in: band).map(\.box) {
            // (Whole, and level with the line or raised a little over it.)
            guard box.minY > band.minY + 1, box.maxY < band.maxY - 2, box.midY > middle - tall * 1.1, box.midY < middle + tall * 0.75 else { continue }
            guard box.minX - end <= tall * 1.7 else { break }
            marks.append(box); end = max(end, box.maxX)
        }
        // Bars and brackets drawn as tall as the sign: too tall to read along with the line. They're
        // known by their shape, and written in.
        var high = marks.filter { $0.height >= tall * 1.4 }.compactMap { box -> (box: CGRect, sign: String)? in
            if let sign = ink.bracket(box) { return (box, sign) }
            return ink.isUprightBar(box) ? (box, "|") : nil
        }
        // (A bar on its own is the edge of something.)
        if high.filter({ $0.sign == "|" }).count % 2 == 1 { high.removeAll { $0.sign == "|" } }
        let plain = marks.filter { mark in !high.contains { $0.box == mark } }
        guard let last = marks.last, let first = marks.first, !plain.isEmpty else { return nil }
        let feet = plain.filter { $0.height >= tall * 0.5 }.map(\.maxY).sorted()
        let baseline = feet.isEmpty ? middle + tall * 0.36 : feet[feet.count / 2]
        var pieces: [(piece: Piece, source: CGRect, group: Int?)] = []
        func stretch(_ from: CGFloat, _ to: CGFloat) {
            let own = plain.filter { $0.midX > from && $0.midX < to }
            guard let left = own.map(\.minX).min(), let right = own.map(\.maxX).max(), let highest = own.map(\.minY).min() else { return }
            let top = min(baseline - tall * 1.35, highest - 1)
            let box = CGRect(x: left - 1, y: top, width: right - left + 2, height: baseline + tall * 0.5 - top)
            pieces.append((.stretch(box), box, nil))
        }
        var from = first.minX - 2
        for item in high.sorted(by: { $0.box.minX < $1.box.minX }) {
            stretch(from, item.box.minX)
            pieces.append((.sign(item.sign), item.box, nil))
            from = item.box.maxX
            guard item.sign == ")" else { continue }
            // A power straight after it, "(1 + cos x)² dx", with nothing on the line for its size to be told by.
            var power = CGRect.null
            for mark in plain where mark.minX > from - 1 && mark.minX - (power.isNull ? item.box.maxX : power.maxX) <= tall * (power.isNull ? 0.6 : 0.3) {
                guard mark.maxY <= baseline - tall * 0.3, mark.minY < baseline - tall * 0.9 else { break }
                power = power.union(mark)
            }
            guard !power.isNull else { continue }
            pieces += [(.sign("^("), power, nil), (.part(power.insetBy(dx: -1, dy: -1)), power, nil), (.sign(")"), power, nil)]
            from = power.maxX
        }
        stretch(from, .infinity)
        return (pieces, marks.reduce(last) { $0.union($1) }, baseline)
    }
}
