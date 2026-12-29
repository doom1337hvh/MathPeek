import CoreGraphics

/// Fractions that aren't on the line but above it: the 3/2 of x^(3/2), and the π/2 at the top
/// of an integral sign. They're set small beside something, wholly above the foot of it, where
/// a fraction on the line (or the ½ of 3½) has its bottom well under the line's foot.
extension Flattener {
    /// Where a fraction above the line belongs.
    struct Perch {
        /// What it stands beside: the x of x^(3/2), a closing bracket, an integral sign.
        var base: CGRect
        /// The foot of the line, and about how tall the line's capitals are.
        var baseline: CGFloat
        var tall: CGFloat
        /// The fraction, with the minus sign in front of it if it has one.
        var box: CGRect
        var hasMinus: Bool
        /// Beside an integral sign, at its top or its foot: a limit, not a power.
        var isLimit: Bool
    }

    /// About how tall a capital is in part of the picture, going by its characters one by one:
    /// what the taller third of them reach. A fraction's top and bottom are characters like any
    /// other here, where a line measured by its rows takes a fraction for one tall character.
    func usualTall(in area: CGRect) -> CGFloat? {
        let heights = ink.patches(in: area).filter { $0.height >= 6 && $0.width >= 2 && $0.height * 3 >= $0.width }.map(\.height).sorted()
        return heights.isEmpty ? nil : CGFloat(heights[heights.count * 7 / 10])
    }

    /// How tall the digits of a fraction are: the taller of its top and bottom.
    static func digits(of structure: Structure) -> CGFloat {
        if case .fraction(let over, let under, _) = structure { return max(over.height, under.height) }
        return structure.box.height
    }

    /// The minus sign just before a fraction, at the height of its bar.
    func minus(before structure: Structure) -> CGRect? {
        let small = Self.digits(of: structure), box = structure.box
        let area = CGRect(x: box.minX - small * 1.6, y: structure.axis - small * 0.45, width: small * 1.6 - 1, height: small * 0.9)
        // (The whole of it: not a slice of the letter before, cut off by the edge of the area.
        // And not the bar of a ÷, with a dot over it and a dot under.)
        let all = ink.patches(in: area.insetBy(dx: -small, dy: -small)).map(\.box)
        func isDivision(_ dash: CGRect) -> Bool {
            let dots = all.filter { $0.midX > dash.minX && $0.midX < dash.maxX && max($0.width, $0.height) <= dash.width * 0.5 }
            return dots.contains { $0.maxY <= dash.minY } && dots.contains { $0.minY >= dash.maxY }
        }
        return all.first {
            $0.height <= max(2, small * 0.2) && $0.width >= small * 0.3 && $0.width <= small * 1.2
                && $0.minX >= area.minX && $0.maxX <= area.maxX && $0.midY >= area.minY && $0.midY <= area.maxY && !isDivision($0)
        }
    }

    /// What a fraction stands on, if it's a power or a limit. Nil for one on the line. `others`
    /// are the other fractions there: the b of a/b − c/d isn't something for c/d to be a power of.
    func perch(of structure: Structure, besides others: [Structure] = []) -> Perch? {
        guard case .fraction(let over, let under, _) = structure else { return nil }
        let small = Self.digits(of: structure)
        guard small >= 5, over.height <= small * 1.6, under.height <= small * 1.6 else { return nil }
        let sign = minus(before: structure)
        for dash in sign == nil ? [nil] : [sign, nil] {
            let box = dash.map { structure.box.union($0) } ?? structure.box
            // The nearest thing to the left that's tall enough to be a character.
            // (With room for the whole of a bracket or an integral sign, several times as tall.)
            let beside = CGRect(x: box.minX - small * 4, y: box.minY - small * 6, width: small * 4 + small * 0.2, height: box.height + small * 14)
            let marks = ink.patches(in: beside).map(\.box).filter {
                // (The top of an integral sign leans out over its lower limit.)
                $0.height >= small * 0.6 && $0.minX < box.minX - small * 0.2 && $0.maxY > box.midY && $0.minY < box.maxY + small * 0.2
                    && ($0.maxX <= box.minX + small * 0.2 || ($0.height >= small * 2.4 && $0.maxX <= box.maxX))
            }
            guard let base = marks.max(by: { $0.maxX < $1.maxX }), box.minX - base.maxX <= small * 0.75,
                  !others.contains(where: { other in if case .fraction = other { return other.box.insetBy(dx: -1, dy: -1).contains(base) }; return false }) else { continue }
            // An integral sign: far taller than its limit's digits, and thin for its height. The
            // line runs through its middle.
            if base.height >= small * 2.4, base.height >= base.width * 1.5, ink.bracket(base) == nil {
                guard ink.isIntegral(base), abs(box.midY - base.midY) >= base.height * 0.15 else { continue }
                return Perch(base: base, baseline: base.midY + small * 0.7, tall: small * 1.95, box: box, hasMinus: dash != nil, isLimit: true)
            }
            if base.height >= small * 2 {
                guard ink.bracket(base) == ")", box.maxY <= base.maxY - base.height * 0.28, box.minY <= base.minY + base.height * 0.2 else { continue }
            } else {
                // (Not a stroke with no width to it: the bar of |x|, the side of a table.)
                guard base.width > base.height * 0.16, box.maxY <= base.maxY + small * 0.12, box.minY <= base.minY - small * 0.25 else { continue }
            }
            // The foot of the line: where most of the characters near it end.
            let near = CGRect(x: box.minX - small * 14, y: box.maxY - small * 2, width: box.width + small * 28, height: small * 5)
            let around = ink.patches(in: near).map(\.box).filter { $0.height >= small * 0.6 && !$0.intersects(box) && $0.maxY < near.maxY - 1 }
            // (A bracket's own foot hangs below the line; its middle is level with a bar on the line.)
            let foot = base.height >= small * 2 ? base.midY + small * 0.68 : base.maxY
            let feet = (around.filter { $0.height <= small * 2.4 }.map(\.maxY).filter { abs($0 - foot) <= small * 0.6 } + (base.height < small * 2 ? [base.maxY] : [])).sorted()
            let baseline = feet.isEmpty ? foot : feet[feet.count / 2]
            // A fraction in a power is set at half the size of the line or a bit over: how tall a
            // capital is goes by the tallest character on the line, if there's one of that size.
            let tallest = around.filter { abs($0.maxY - baseline) <= small * 0.25 && $0.height <= small * 2.4 }.map(\.height).max() ?? 0
            return Perch(base: base, baseline: baseline, tall: tallest >= small * 1.3 ? tallest : small * 1.9, box: box, hasMinus: dash != nil, isLimit: false)
        }
        return nil
    }

    /// A limit of an integral: a fraction (by its place among those found), or ink on one row.
    enum Limit {
        case fraction(Int)
        case run(CGRect)
        var index: Int? { if case .fraction(let index) = self { index } else { nil } }
    }

    /// Both limits of an integral sign with a fraction for one of them at least. `small` is the
    /// height of a limit's digits; `others` are the fractions on the line, whose bottoms can be as
    /// near as the limit's next digit. Nil where there's only one to be found.
    func limits(of sign: CGRect, small: CGFloat, besides others: [CGRect], fractions: [(index: Int, box: CGRect)]) -> (lower: Limit, upper: Limit)? {
        let beside = CGRect(x: sign.midX, y: sign.minY - small * 1.5, width: sign.width / 2 + small * 4, height: sign.height + small * 3)
        let marks = ink.patches(in: beside).map(\.box).filter { mark in
            // (Whole, and no further from the sign than a limit is: not the foot of the line above.)
            mark.height <= small * 1.7 && mark.minX > beside.minX && mark.minY > beside.minY + 1 && mark.maxY < beside.maxY - 1
                && mark.midY >= sign.minY - small * 0.9 && mark.midY <= sign.maxY + small * 0.9 && !others.contains { $0.insetBy(dx: -1, dy: -1).contains(mark) }
        }.sorted { $0.minX < $1.minX }
        func limit(isUpper: Bool) -> Limit? {
            func isLevel(_ box: CGRect) -> Bool { isUpper ? box.midY < sign.midY - sign.height * 0.2 : box.midY > sign.midY + sign.height * 0.2 }
            if let fraction = fractions.first(where: { isLevel($0.box) && $0.box.minX <= sign.maxX + small && $0.box.minX >= sign.minX }) { return .fraction(fraction.index) }
            var run: CGRect?
            for mark in marks where isLevel(mark) && !fractions.contains(where: { $0.box.insetBy(dx: -1, dy: -1).contains(mark) }) {
                guard mark.minX - (run?.maxX ?? sign.maxX) <= small * (run == nil ? 0.7 : 0.45) else { break }
                run = run?.union(mark) ?? mark
            }
            return run.flatMap { $0.height >= small * 0.45 ? .run($0) : nil }
        }
        guard let lower = limit(isUpper: false), let upper = limit(isUpper: true) else { return nil }
        return (lower, upper)
    }
}

extension Ink {
    /// An integral sign: a tall thin stroke that hooks to the right at the top and to the left
    /// at the bottom. (A bracket bows the same way at both ends; a bar or a slash hooks nowhere.)
    func isIntegral(_ box: CGRect) -> Bool {
        let strip = max(1, box.height * 0.16)
        func middle(_ y: CGFloat) -> (from: CGFloat, to: CGFloat)? {
            let inked = patches(in: CGRect(x: box.minX, y: y, width: box.width, height: strip)).map(\.box)
            guard let from = inked.map(\.minX).min(), let to = inked.map(\.maxX).max() else { return nil }
            return (from, to)
        }
        guard let top = middle(box.minY), let waist = middle(box.midY - strip / 2), let foot = middle(box.maxY - strip) else { return false }
        return top.to > waist.to + box.width * 0.15 && foot.from < waist.from - box.width * 0.15 && waist.to - waist.from <= box.width * 0.5
    }
}
