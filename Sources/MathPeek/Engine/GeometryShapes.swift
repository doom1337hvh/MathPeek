import Foundation

/// One shape or solid and its measurements: "A cylinder has radius 5 cm and height 2 m. Work out its
/// volume in cm³", "The area of a circle is 81π cm². Find the radius". Each shape has what can be
/// measured on it and the formulas that join those, used whichever way round the question needs.
enum GeometryShapes {
    /// Something that can be measured on a shape.
    struct Quantity {
        let key: String
        /// 1 for a length, 2 for an area, 3 for a volume, 0 for an angle.
        let power: Int
        /// The ways it's named.
        let names: String
        let label: String
    }

    /// One quantity from others.
    struct Rule {
        let out: String
        let needs: [String]
        let why: String
        let sum: ([String]) -> String
        let make: ([Expr]) -> Expr
    }

    struct Shape {
        let name: String
        /// The words that name it.
        let words: String
        /// Other words a question about it may have that change nothing.
        let extra: String
        let quantities: [Quantity]
        let rules: [Rule]
    }

    private static func q(_ key: String, _ power: Int, _ names: String, _ label: String) -> Quantity { Quantity(key: key, power: power, names: names, label: label) }
    private static func r(_ out: String, _ needs: [String], _ why: String, _ sum: @escaping ([String]) -> String, _ make: @escaping ([Expr]) -> Expr) -> Rule {
        Rule(out: out, needs: needs, why: why, sum: sum, make: make)
    }
    private static func n(_ value: Int) -> Expr { .integer(value) }
    private static func root(_ expr: Expr) -> Expr { .power(Simplify.run(expr), .half) }
    private static func cubeRoot(_ expr: Expr) -> Expr { .power(Simplify.run(expr), .fraction(1, 3)) }
    private static func sq(_ expr: Expr) -> Expr { .power(expr, .two) }

    // MARK: The shapes

    private static let radius = q("r", 1, #"(?:base |circular )?radius(?: of (?:its |the )(?:circular )?(?:base|end|cross[- ]section))?"#, "radius")
    private static let diameter = q("d", 1, #"(?:base |circular )?diameter(?: of (?:its |the )(?:circular )?(?:base|end|cross[- ]section))?"#, "diameter")
    nonisolated(unsafe) private static let round = [
        r("r", ["d"], "The radius is half the diameter.", { "\($0[0]) ÷ 2" }, { $0[0] / n(2) }),
        r("d", ["r"], "The diameter is twice the radius.", { "2 × \($0[0])" }, { n(2) * $0[0] }),
    ]
    nonisolated(unsafe) private static let circular = [
        r("r", ["C"], "The circumference is 2 × π × radius, so divide it by 2π.", { "\($0[0]) ÷ (2 × π)" }, { $0[0] / (n(2) * .pi) }),
        r("C", ["r"], "The circumference is 2 × π × radius, which is π × diameter.", { "2 × π × \($0[0])" }, { .multiply([n(2), .pi, $0[0]]) }),
        r("r", ["B"], "The area of a circle is π × radius², so divide it by π and take the square root.", { "√(\($0[0]) ÷ π)" }, { root($0[0] / .pi) }),
        r("B", ["r"], "The area of a circle is π × radius².", { "π × \($0[0])²" }, { .pi * sq($0[0]) }),
    ]
    private static let circleBase = q("B", 2, #"area of (?:its|the|one) (?:circular )?(?:base|end|face|cross[- ]section)|base area|cross[- ]sectional area"#, "area of the base")
    private static let around = q("C", 1, #"(?:base )?circumference(?: of (?:its |the )(?:circular )?(?:base|end))?"#, "circumference")
    private static let curved = q("K", 2, #"curved surface area|curved area|area of (?:its |the )?curved surface|lateral surface area"#, "curved surface area")

    nonisolated(unsafe) static let all: [Shape] = [
        Shape(name: "semicircle", words: #"semi-?circle|semi-?circular"#, extra: "circle|closed",
              quantities: [q("arc", 1, #"(?:curved |arc )length|length of (?:its |the )?(?:arc|curved (?:edge|part|side))|arc"#, "arc length"), q("P", 1, "perimeter", "perimeter"), q("A", 2, "area", "area"), diameter, radius],
              rules: round + [
                r("arc", ["r"], "The curved edge is half the circumference of the whole circle: π × radius.", { "π × \($0[0])" }, { .pi * $0[0] }),
                r("A", ["r"], "It's half the area of the whole circle.", { "π × \($0[0])² ÷ 2" }, { .pi * sq($0[0]) / n(2) }),
                r("P", ["arc", "d"], "The curved edge and the straight edge, which is the diameter.", { "\($0[0]) + \($0[1])" }, { $0[0] + $0[1] }),
                r("r", ["A"], "The area is π × radius² ÷ 2. So double it, divide by π and take the square root.", { "√(2 × \($0[0]) ÷ π)" }, { root(n(2) * $0[0] / .pi) }),
                r("r", ["arc"], "The curved edge is π × radius.", { "\($0[0]) ÷ π" }, { $0[0] / .pi }),
                r("r", ["P"], "The perimeter is π × radius + 2 × radius, which is (π + 2) × radius.", { "\($0[0]) ÷ (π + 2)" }, { $0[0] / (.pi + n(2)) }),
              ]),
        Shape(name: "quarter circle", words: #"quarter[- ](?:of a )?circle|quarter of (?:a|the) circle|quadrant"#, extra: "circle",
              quantities: [q("arc", 1, #"arc length|length of (?:its |the )?(?:arc|curved (?:edge|part|side))|arc"#, "arc length"), q("P", 1, "perimeter", "perimeter"), q("A", 2, "area", "area"), radius],
              rules: round + [
                r("arc", ["r"], "The curved edge is a quarter of the circumference of the whole circle.", { "2 × π × \($0[0]) ÷ 4" }, { n(2) * .pi * $0[0] / n(4) }),
                r("A", ["r"], "It's a quarter of the area of the whole circle.", { "π × \($0[0])² ÷ 4" }, { .pi * sq($0[0]) / n(4) }),
                r("P", ["arc", "r"], "The curved edge and two straight edges, each a radius.", { "\($0[0]) + 2 × \($0[1])" }, { $0[0] + n(2) * $0[1] }),
                r("r", ["A"], "The area is π × radius² ÷ 4. So multiply by 4, divide by π and take the square root.", { "√(4 × \($0[0]) ÷ π)" }, { root(n(4) * $0[0] / .pi) }),
                r("r", ["P"], "The perimeter is π × radius ÷ 2 + 2 × radius, which is (π ÷ 2 + 2) × radius.", { "\($0[0]) ÷ (π ÷ 2 + 2)" }, { $0[0] / (.pi / n(2) + n(2)) }),
                r("r", ["arc"], "The curved edge is 2 × π × radius ÷ 4.", { "4 × \($0[0]) ÷ (2 × π)" }, { n(2) * $0[0] / .pi }),
              ]),
        Shape(name: "sector", words: "sector", extra: "circle|minor|subtends|subtended|centre|shaded",
              quantities: [q("seg", 2, #"area of (?:its |the )?(?:shaded |minor )*segment|(?:shaded )?segment area"#, "area of the segment"),
                           q("arc", 1, #"(?:minor )?arc length|length of (?:its |the |an )?(?:minor )?arc(?: (?-i:[A-Z]{2,3}))?|(?:minor )?arc(?: (?-i:[A-Z]{2,3}))?"#, "arc length"),
                           q("chord", 1, #"(?:length of (?:the )?)?chord(?: (?-i:[A-Z]{2}))?"#, "chord"),
                           q("P", 1, "perimeter", "perimeter"), q("A", 2, "(?:shaded )?area", "area"),
                           q("t", 0, #"(?:centre |central |sector )?angle(?: at (?:its |the )?centre)?(?: of (?:the |this )?sector)?(?: (?-i:[A-Z]O[A-Z]))?(?: at (?:its |the )?centre)?"#, "angle"),
                           q("B", 2, #"area of (?:the|a|its) (?:whole |full )?circle"#, "area of the circle"), q("C", 1, #"circumference(?: of (?:the|a|its) (?:whole |full )?circle)?"#, "circumference"),
                           diameter, q("r", 1, #"radius|(?-i:O[A-Z](?: = O[A-Z])?)"#, "radius")],
              rules: round + circular + [
                r("arc", ["t", "r"], "The angle is that many degrees out of 360°: take that fraction of the circumference, 2 × π × radius.", { "\($0[0])∕360 × 2 × π × \($0[1])" }, { .multiply([$0[0] / n(360), n(2), .pi, $0[1]]) }),
                r("A", ["t", "r"], "The angle is that many degrees out of 360°: take that fraction of the circle's area, π × radius².", { "\($0[0])∕360 × π × \($0[1])²" }, { .multiply([$0[0] / n(360), .pi, sq($0[1])]) }),
                r("P", ["arc", "r"], "The arc and two straight edges, each a radius.", { "\($0[0]) + 2 × \($0[1])" }, { $0[0] + n(2) * $0[1] }),
                r("arc", ["P", "r"], "The perimeter is the arc and two radii, so take the radii off.", { "\($0[0]) − 2 × \($0[1])" }, { $0[0] - n(2) * $0[1] }),
                r("t", ["arc", "r"], "The arc is the same fraction of the circumference as the angle is of 360°.", { "\($0[0]) ÷ (2 × π × \($0[1])) × 360" }, { .multiply([$0[0], .power(.multiply([n(2), .pi, $0[1]]), .minusOne), n(360)]) }),
                r("t", ["A", "r"], "The sector is the same fraction of the circle's area as the angle is of 360°.", { "\($0[0]) ÷ (π × \($0[1])²) × 360" }, { .multiply([$0[0], .power(.pi * sq($0[1]), .minusOne), n(360)]) }),
                r("r", ["arc", "t"], "The arc is angle/360 of the circumference, 2 × π × radius. Undo each of those.", { "\($0[0]) × 360 ÷ \($0[1]) ÷ (2 × π)" }, { .multiply([$0[0], n(360), .power($0[1], .minusOne), .power(n(2) * .pi, .minusOne)]) }),
                r("r", ["A", "t"], "The area is angle/360 of π × radius². Undo each of those, then take the square root.", { "√(\($0[0]) × 360 ÷ \($0[1]) ÷ π)" }, { root(.multiply([$0[0], n(360), .power($0[1], .minusOne), .power(.pi, .minusOne)])) }),
                r("chord", ["r", "t"], "The two radii and the chord make an isosceles triangle. Half of it is right-angled, with half the angle in it.", { "2 × \($0[0]) × sin(\($0[1])° ÷ 2)" }, { .multiply([n(2), $0[0], .function(.sin, Simplify.run($0[1] / n(2)))]) }),
                r("seg", ["A", "r", "t"], "The sector less the triangle made by the two radii, whose area is ½ × radius² × sin of the angle.", { "\($0[0]) − ½ × \($0[1])² × sin \($0[2])°" }, { $0[0] - .multiply([.half, sq($0[1]), .function(.sin, $0[2])]) }),
              ]),
        Shape(name: "circle", words: "circle", extra: "",
              quantities: [q("C", 1, #"circumference|perimeter|distance (?:all the way )?a?round(?: the (?:outside|edge))?"#, "circumference"), q("B", 2, "area", "area"), diameter, radius],
              rules: round + circular),
        Shape(name: "cylinder", words: "cylinder", extra: "solid|closed|circular|base|circle",
              quantities: [curved, q("S", 2, "(?:total )?surface area", "total surface area"), circleBase, q("V", 3, "volume|capacity", "volume"), around, diameter, radius, q("h", 1, #"(?:perpendicular |vertical )?height|length|depth"#, "height")],
              rules: round + [
                r("V", ["r", "h"], "The area of the circle at its end, π × radius², times its height.", { "π × \($0[0])² × \($0[1])" }, { .multiply([.pi, sq($0[0]), $0[1]]) }),
                r("V", ["B", "h"], "The area of its end times its height.", { "\($0[0]) × \($0[1])" }, { $0[0] * $0[1] }),
                r("K", ["r", "h"], "Unrolled, the curved surface is a rectangle: the circumference, 2 × π × radius, by the height.", { "2 × π × \($0[0]) × \($0[1])" }, { .multiply([n(2), .pi, $0[0], $0[1]]) }),
                r("S", ["r", "h"], "The curved surface, 2 × π × radius × height, and two circles, each π × radius².", { "2 × π × \($0[0]) × \($0[1]) + 2 × π × \($0[0])²" }, { .multiply([n(2), .pi, $0[0], $0[1]]) + .multiply([n(2), .pi, sq($0[0])]) }),
                r("h", ["V", "r"], "The volume is π × radius² × height, so divide it by π × radius².", { "\($0[0]) ÷ (π × \($0[1])²)" }, { $0[0] / (.pi * sq($0[1])) }),
                r("h", ["V", "B"], "The volume is the area of the end times the height, so divide it by that area.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
                r("r", ["V", "h"], "The volume is π × radius² × height. So divide it by π and by the height, then take the square root.", { "√(\($0[0]) ÷ (π × \($0[1])))" }, { root($0[0] / (.pi * $0[1])) }),
                r("h", ["K", "r"], "The curved surface is 2 × π × radius × height, so divide it by 2 × π × radius.", { "\($0[0]) ÷ (2 × π × \($0[1]))" }, { $0[0] / .multiply([n(2), .pi, $0[1]]) }),
                r("r", ["K", "h"], "The curved surface is 2 × π × radius × height, so divide it by 2 × π × height.", { "\($0[0]) ÷ (2 × π × \($0[1]))" }, { $0[0] / .multiply([n(2), .pi, $0[1]]) }),
                r("h", ["S", "r"], "The surface area is 2 × π × radius × (height + radius). So divide it by 2 × π × radius, then take off the radius.", { "\($0[0]) ÷ (2 × π × \($0[1])) − \($0[1])" }, { $0[0] / .multiply([n(2), .pi, $0[1]]) - $0[1] }),
              ] + circular),
        Shape(name: "cone", words: "cone", extra: "solid|circular|base|circle",
              quantities: [curved, q("S", 2, "(?:total )?surface area", "total surface area"), circleBase, q("V", 3, "volume|capacity", "volume"), around, diameter, radius,
                           q("l", 1, #"(?:slant|slanted|sloping) (?:height|length|side|edge)"#, "slant height"), q("h", 1, #"(?:perpendicular |vertical )?height"#, "height")],
              rules: round + [
                r("l", ["r", "h"], "The slant height is the longest side of a right-angled triangle with the radius and the height: Pythagoras' theorem.", { "√(\($0[0])² + \($0[1])²)" }, { root(sq($0[0]) + sq($0[1])) }),
                r("h", ["l", "r"], "The radius, the height and the slant height make a right-angled triangle: Pythagoras' theorem.", { "√(\($0[0])² − \($0[1])²)" }, { root(sq($0[0]) - sq($0[1])) }),
                r("r", ["l", "h"], "The radius, the height and the slant height make a right-angled triangle: Pythagoras' theorem.", { "√(\($0[0])² − \($0[1])²)" }, { root(sq($0[0]) - sq($0[1])) }),
                r("V", ["r", "h"], "A third of the area of the base, π × radius², times the height.", { "1∕3 × π × \($0[0])² × \($0[1])" }, { .multiply([.fraction(1, 3), .pi, sq($0[0]), $0[1]]) }),
                r("V", ["B", "h"], "A third of the area of the base times the height.", { "1∕3 × \($0[0]) × \($0[1])" }, { .multiply([.fraction(1, 3), $0[0], $0[1]]) }),
                r("K", ["r", "l"], "The curved surface area is π × radius × slant height.", { "π × \($0[0]) × \($0[1])" }, { .multiply([.pi, $0[0], $0[1]]) }),
                r("S", ["r", "l"], "The curved surface, π × radius × slant height, and the circle at the base, π × radius².", { "π × \($0[0]) × \($0[1]) + π × \($0[0])²" }, { .multiply([.pi, $0[0], $0[1]]) + .pi * sq($0[0]) }),
                r("h", ["V", "r"], "The volume is a third of π × radius² × height. So multiply it by 3, then divide by π × radius².", { "3 × \($0[0]) ÷ (π × \($0[1])²)" }, { n(3) * $0[0] / (.pi * sq($0[1])) }),
                r("r", ["V", "h"], "The volume is a third of π × radius² × height. So multiply it by 3, divide by π × height and take the square root.", { "√(3 × \($0[0]) ÷ (π × \($0[1])))" }, { root(n(3) * $0[0] / (.pi * $0[1])) }),
                r("l", ["K", "r"], "The curved surface is π × radius × slant height, so divide it by π × radius.", { "\($0[0]) ÷ (π × \($0[1]))" }, { $0[0] / (.pi * $0[1]) }),
                r("r", ["K", "l"], "The curved surface is π × radius × slant height, so divide it by π × slant height.", { "\($0[0]) ÷ (π × \($0[1]))" }, { $0[0] / (.pi * $0[1]) }),
                r("l", ["S", "r"], "The surface area is π × radius × (slant height + radius). So divide it by π × radius, then take off the radius.", { "\($0[0]) ÷ (π × \($0[1])) − \($0[1])" }, { $0[0] / (.pi * $0[1]) - $0[1] }),
              ] + circular),
        // ("Surface area" alone leaves open whether the flat face counts, so only "total" is taken.)
        Shape(name: "hemisphere", words: "hemisphere", extra: "solid",
              quantities: [curved, q("S", 2, "total surface area", "total surface area"), q("V", 3, "volume|capacity", "volume"), diameter, radius],
              rules: round + [
                r("V", ["r"], "Half of a sphere, and a sphere is 4/3 × π × radius³.", { "2∕3 × π × \($0[0])³" }, { .multiply([.fraction(2, 3), .pi, .power($0[0], n(3))]) }),
                r("K", ["r"], "Half of a sphere's surface, which is 4 × π × radius².", { "2 × π × \($0[0])²" }, { .multiply([n(2), .pi, sq($0[0])]) }),
                r("S", ["r"], "The curved surface, 2 × π × radius², and the flat circle, π × radius².", { "2 × π × \($0[0])² + π × \($0[0])²" }, { .multiply([n(2), .pi, sq($0[0])]) + .pi * sq($0[0]) }),
                r("r", ["V"], "The volume is 2/3 × π × radius³. Divide it by π and by two thirds, then take the cube root.", { "∛(3 × \($0[0]) ÷ (2 × π))" }, { cubeRoot(n(3) * $0[0] / (n(2) * .pi)) }),
                r("r", ["K"], "The curved surface is 2 × π × radius².", { "√(\($0[0]) ÷ (2 × π))" }, { root($0[0] / (n(2) * .pi)) }),
                r("r", ["S"], "The curved surface, 2 × π × radius², and the flat circle, π × radius², come to 3 × π × radius².", { "√(\($0[0]) ÷ (3 × π))" }, { root($0[0] / (n(3) * .pi)) }),
              ]),
        Shape(name: "sphere", words: "sphere", extra: "solid",
              quantities: [q("S", 2, "(?:total )?surface area", "surface area"), q("V", 3, "volume|capacity", "volume"), q("C", 1, "circumference", "circumference"), diameter, radius],
              rules: round + [
                r("V", ["r"], "The volume of a sphere is 4/3 × π × radius³.", { "4∕3 × π × \($0[0])³" }, { .multiply([.fraction(4, 3), .pi, .power($0[0], n(3))]) }),
                r("S", ["r"], "The surface area of a sphere is 4 × π × radius².", { "4 × π × \($0[0])²" }, { .multiply([n(4), .pi, sq($0[0])]) }),
                r("r", ["V"], "The volume is 4/3 × π × radius³. Divide it by π and by four thirds, then take the cube root.", { "∛(3 × \($0[0]) ÷ (4 × π))" }, { cubeRoot(n(3) * $0[0] / (n(4) * .pi)) }),
                r("r", ["S"], "The surface area is 4 × π × radius². So divide it by 4π and take the square root.", { "√(\($0[0]) ÷ (4 × π))" }, { root($0[0] / (n(4) * .pi)) }),
              ] + circular.prefix(2)),
        Shape(name: "cube", words: "cube", extra: "solid|each",
              quantities: [q("S", 2, "(?:total )?surface area", "surface area"), q("F", 2, #"area of (?:each|one|a|every) (?:square )?face"#, "area of a face"), q("V", 3, "volume|capacity", "volume"),
                           q("E", 1, #"(?:total |sum of the )?lengths? of all (?:of )?(?:its |the )?(?:12 |twelve )?edges"#, "total length of the edges"),
                           q("D", 1, #"(?:length of (?:its |the |a )?)?(?:(?:longest|space|body) )?diagonal(?! of (?:a|one|each|its) face)"#, "longest diagonal"),
                           q("a", 1, #"(?:length of (?:each|one|an|a|every|its|the) )?(?:side|edge)s?(?: lengths?)?(?: of length)?|(?<!the )length|width|height"#, "side")],
              rules: [
                r("V", ["a"], "Side × side × side.", { "\($0[0])³" }, { .power($0[0], n(3)) }),
                r("S", ["a"], "Six square faces, each side × side.", { "6 × \($0[0])²" }, { n(6) * sq($0[0]) }),
                r("F", ["a"], "Each face is a square: side × side.", { "\($0[0])²" }, { sq($0[0]) }),
                r("a", ["V"], "The volume is side × side × side, so take the cube root.", { "∛\($0[0])" }, { cubeRoot($0[0]) }),
                r("a", ["S"], "Six square faces: divide by 6 for the area of one, then take the square root.", { "√(\($0[0]) ÷ 6)" }, { root($0[0] / n(6)) }),
                r("a", ["F"], "Each face is a square, so take the square root.", { "√\($0[0])" }, { root($0[0]) }),
                r("E", ["a"], "A cube has 12 edges.", { "12 × \($0[0])" }, { n(12) * $0[0] }),
                r("a", ["E"], "A cube has 12 edges.", { "\($0[0]) ÷ 12" }, { $0[0] / n(12) }),
                r("D", ["a"], "Pythagoras' theorem in three directions: the squares of the three sides, added, then the square root.", { "√(\($0[0])² + \($0[0])² + \($0[0])²)" }, { root(n(3) * sq($0[0])) }),
              ]),
        // (Where the base's side is told, it's the cuboid's length and its width.)
        Shape(name: "cuboid with a square base", words: #"cuboid (?:with|has|that has|which has|whose) (?:a |its )?(?:square base|base is a square|square cross[- ]section)|square[- ]based (?:cuboid|prism)"#, extra: "solid|closed|base",
              quantities: [q("S", 2, "(?:total )?surface area", "surface area"), q("V", 3, "volume|capacity", "volume"), q("s", 1, #"base (?:side|edge|length)s?(?: lengths?)?|(?:side length|length of (?:each|one|a|the) side|length of (?:each|one|a|the) edge|sides?|edges?)(?: of (?:its |the )?(?:square )?(?:base|cross[- ]section))"#, "side of the base"),
                           q("h", 1, #"(?:vertical |perpendicular )?height|length(?! of)"#, "height")],
              rules: [
                r("V", ["s", "h"], "The area of the square base times the height.", { "\($0[0])² × \($0[1])" }, { sq($0[0]) * $0[1] }),
                r("h", ["V", "s"], "The volume is the area of the base times the height, so divide it by that area.", { "\($0[0]) ÷ \($0[1])²" }, { $0[0] / sq($0[1]) }),
                r("s", ["V", "h"], "Divide the volume by the height for the area of the base, and take the square root.", { "√(\($0[0]) ÷ \($0[1]))" }, { root($0[0] / $0[1]) }),
                r("S", ["s", "h"], "Two squares, and four rectangles round the sides.", { "2 × \($0[0])² + 4 × \($0[0]) × \($0[1])" }, { n(2) * sq($0[0]) + n(4) * $0[0] * $0[1] }),
              ]),
        Shape(name: "cuboid", words: #"cuboid|rectangular (?:prism|box|block)"#, extra: "solid|closed|rectangular|base",
              quantities: [q("S", 2, "(?:total )?surface area", "surface area"), q("B", 2, #"area of (?:its|the) (?:rectangular )?(?:base|cross[- ]section)|base area|cross[- ]sectional area"#, "area of the base"), q("V", 3, "volume|capacity", "volume"),
                           q("D", 1, #"(?:length of (?:its |the |a )?)?(?:(?:longest|space|body) )?diagonal"#, "longest diagonal"),
                           q("E", 1, #"(?:total |sum of the )?lengths? of (?:all (?:of )?)?(?:its |the )?(?:12 |twelve )?edges"#, "total length of the edges"),
                           q("h", 1, #"(?:vertical |perpendicular )?height|depth"#, "height"), q("w", 1, "width|breadth", "width"), q("l", 1, "length", "length")],
              rules: [
                r("V", ["l", "w", "h"], "Length × width × height.", { "\($0[0]) × \($0[1]) × \($0[2])" }, { .multiply($0) }),
                r("E", ["l", "w", "h"], "There are four edges of each length.", { "4 × (\($0[0]) + \($0[1]) + \($0[2]))" }, { n(4) * .add([$0[0], $0[1], $0[2]]) }),
                r("V", ["B", "h"], "The area of the base times the height.", { "\($0[0]) × \($0[1])" }, { $0[0] * $0[1] }),
                r("B", ["l", "w"], "Length × width.", { "\($0[0]) × \($0[1])" }, { $0[0] * $0[1] }),
                r("S", ["l", "w", "h"], "Three pairs of faces that match: add up one of each and double it.", { "2 × (\($0[0]) × \($0[1]) + \($0[0]) × \($0[2]) + \($0[1]) × \($0[2]))" }, { n(2) * .add([$0[0] * $0[1], $0[0] * $0[2], $0[1] * $0[2]]) }),
                r("D", ["l", "w", "h"], "Pythagoras' theorem in three directions: the squares of the three lengths, added, then the square root.", { "√(\($0[0])² + \($0[1])² + \($0[2])²)" }, { root(.add($0.map(sq))) }),
                r("h", ["V", "B"], "The volume is the area of the base times the height, so divide it by that area.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
                r("B", ["V", "h"], "The volume is the area of the base times the height, so divide it by the height.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
                r("h", ["V", "l", "w"], "The volume is length × width × height, so divide it by the other two.", { "\($0[0]) ÷ (\($0[1]) × \($0[2]))" }, { $0[0] / ($0[1] * $0[2]) }),
                r("w", ["V", "l", "h"], "The volume is length × width × height, so divide it by the other two.", { "\($0[0]) ÷ (\($0[1]) × \($0[2]))" }, { $0[0] / ($0[1] * $0[2]) }),
                r("l", ["V", "w", "h"], "The volume is length × width × height, so divide it by the other two.", { "\($0[0]) ÷ (\($0[1]) × \($0[2]))" }, { $0[0] / ($0[1] * $0[2]) }),
                r("h", ["S", "l", "w"], "Half the surface area is one of each face. Take off the face whose sides are both known, then divide by those two sides added.", { "(\($0[0]) ÷ 2 − \($0[1]) × \($0[2])) ÷ (\($0[1]) + \($0[2]))" }, { ($0[0] / n(2) - $0[1] * $0[2]) / ($0[1] + $0[2]) }),
                r("w", ["S", "l", "h"], "Half the surface area is one of each face. Take off the face whose sides are both known, then divide by those two sides added.", { "(\($0[0]) ÷ 2 − \($0[1]) × \($0[2])) ÷ (\($0[1]) + \($0[2]))" }, { ($0[0] / n(2) - $0[1] * $0[2]) / ($0[1] + $0[2]) }),
                r("l", ["S", "w", "h"], "Half the surface area is one of each face. Take off the face whose sides are both known, then divide by those two sides added.", { "(\($0[0]) ÷ 2 − \($0[1]) × \($0[2])) ÷ (\($0[1]) + \($0[2]))" }, { ($0[0] / n(2) - $0[1] * $0[2]) / ($0[1] + $0[2]) }),
              ]),
        Shape(name: "square-based pyramid", words: #"square[- ]based pyramid|pyramid"#, extra: "square|base|solid|based|horizontal",
              quantities: [q("S", 2, "(?:total )?surface area", "total surface area"), q("B", 2, #"base area|area of (?:its|the) (?:square |rectangular )?base"#, "area of the base"), q("V", 3, "volume", "volume"),
                           q("s", 1, #"slant height"#, "slant height"), q("h", 1, #"(?:perpendicular |vertical )?height"#, "height"),
                           q("a", 1, #"(?:length of (?:each|one|the|a) )?(?:side|edge)s?(?: length)?s? of (?:its|the) (?:square )?base|base (?:has )?(?:side|edge)s?(?: lengths?)?(?: of length)?|base length|side length|sides?(?: of length)?|base"#, "side of the base")],
              rules: [
                r("B", ["a"], "The base is a square: side × side.", { "\($0[0])²" }, { sq($0[0]) }),
                r("V", ["B", "h"], "A third of the area of the base times the height.", { "1∕3 × \($0[0]) × \($0[1])" }, { .multiply([.fraction(1, 3), $0[0], $0[1]]) }),
                r("h", ["V", "B"], "The volume is a third of the area of the base times the height. So multiply it by 3, then divide by that area.", { "3 × \($0[0]) ÷ \($0[1])" }, { n(3) * $0[0] / $0[1] }),
                r("B", ["V", "h"], "The volume is a third of the area of the base times the height. So multiply it by 3, then divide by the height.", { "3 × \($0[0]) ÷ \($0[1])" }, { n(3) * $0[0] / $0[1] }),
                r("a", ["B"], "The base is a square, so take the square root.", { "√\($0[0])" }, { root($0[0]) }),
                r("s", ["h", "a"], "The height of each sloping face: a right-angled triangle with the height of the pyramid and half the side of the base.", { "√(\($0[0])² + (\($0[1]) ÷ 2)²)" }, { root(sq($0[0]) + sq($0[1] / n(2))) }),
                r("h", ["s", "a"], "A right-angled triangle with the slant height and half the side of the base.", { "√(\($0[0])² − (\($0[1]) ÷ 2)²)" }, { root(sq($0[0]) - sq($0[1] / n(2))) }),
                r("S", ["a", "s"], "The square base and four triangles, each half of side × slant height.", { "\($0[0])² + 4 × ½ × \($0[0]) × \($0[1])" }, { sq($0[0]) + .multiply([n(2), $0[0], $0[1]]) }),
              ]),
        Shape(name: "prism", words: #"triangular prism|(?:right )?prism"#, extra: "solid|triangular|triangle|right-angled|cross-section|cross|section|uniform|constant|hexagonal|pentagonal|octagonal|hexagon|pentagon|octagon|trapezium|parallelogram",
              quantities: [q("B", 2, #"(?:area of (?:its |the |a )?)?(?:triangular )?cross[- ]section(?:al)?(?: area| of area| has area| has an area| with area| with an area)?|area of (?:its|the) (?:triangular )?(?:end|face|base|triangle)|base area"#, "area of the cross-section"),
                           q("V", 3, "volume", "volume"), q("b", 1, "base(?: length)?", "base of the triangle"), q("h", 1, #"(?:perpendicular |vertical )?height"#, "height of the triangle"), q("L", 1, "length|depth", "length")],
              rules: [
                r("B", ["b", "h"], "The cross-section is a triangle: half its base times its height.", { "½ × \($0[0]) × \($0[1])" }, { .multiply([.half, $0[0], $0[1]]) }),
                r("V", ["B", "L"], "The area of the cross-section times the length.", { "\($0[0]) × \($0[1])" }, { $0[0] * $0[1] }),
                r("L", ["V", "B"], "The volume is the area of the cross-section times the length, so divide it by that area.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
                r("B", ["V", "L"], "The volume is the area of the cross-section times the length, so divide it by the length.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
              ]),
        Shape(name: "rectangle", words: "rectangle", extra: "",
              quantities: [q("P", 1, "perimeter", "perimeter"), q("A", 2, "area", "area"), q("D", 1, #"(?:length of (?:its |the |a |each |one )?)?diagonal"#, "diagonal"), q("w", 1, #"width|breadth|height"#, "width"), q("l", 1, "length", "length")],
              rules: [
                r("A", ["l", "w"], "Length × width.", { "\($0[0]) × \($0[1])" }, { $0[0] * $0[1] }),
                r("P", ["l", "w"], "Two lengths and two widths.", { "2 × (\($0[0]) + \($0[1]))" }, { n(2) * ($0[0] + $0[1]) }),
                r("D", ["l", "w"], "The length, the width and the diagonal make a right-angled triangle, so use Pythagoras' theorem.", { "√(\($0[0])² + \($0[1])²)" }, { root(sq($0[0]) + sq($0[1])) }),
                r("l", ["A", "w"], "The area is length × width, so divide it by the width.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
                r("w", ["A", "l"], "The area is length × width, so divide it by the length.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
                r("l", ["P", "w"], "Half the perimeter is one length and one width.", { "\($0[0]) ÷ 2 − \($0[1])" }, { $0[0] / n(2) - $0[1] }),
                r("w", ["P", "l"], "Half the perimeter is one length and one width.", { "\($0[0]) ÷ 2 − \($0[1])" }, { $0[0] / n(2) - $0[1] }),
                r("l", ["D", "w"], "The length, the width and the diagonal make a right-angled triangle, so use Pythagoras' theorem.", { "√(\($0[0])² − \($0[1])²)" }, { root(sq($0[0]) - sq($0[1])) }),
                r("w", ["D", "l"], "The length, the width and the diagonal make a right-angled triangle, so use Pythagoras' theorem.", { "√(\($0[0])² − \($0[1])²)" }, { root(sq($0[0]) - sq($0[1])) }),
              ]),
        Shape(name: "square", words: "square", extra: "each",
              quantities: [q("P", 1, "perimeter", "perimeter"), q("A", 2, "area", "area"), q("D", 1, #"(?:length of (?:its |the |a |each |one )?)?diagonals?"#, "diagonal"),
                           q("a", 1, #"(?:length of (?:each|one|a|every|its|the) )?sides?(?: lengths?)?(?: of length)?|length|width"#, "side")],
              rules: [
                r("A", ["a"], "Side × side.", { "\($0[0])²" }, { sq($0[0]) }),
                r("P", ["a"], "Four equal sides.", { "4 × \($0[0])" }, { n(4) * $0[0] }),
                r("D", ["a"], "Two sides and the diagonal make a right-angled triangle, so use Pythagoras' theorem.", { "√(\($0[0])² + \($0[0])²)" }, { root(n(2) * sq($0[0])) }),
                r("a", ["A"], "The area is side × side, so take the square root.", { "√\($0[0])" }, { root($0[0]) }),
                r("a", ["P"], "Four equal sides, so divide by 4.", { "\($0[0]) ÷ 4" }, { $0[0] / n(4) }),
                r("a", ["D"], "Two sides and the diagonal make a right-angled triangle: side² + side² = diagonal². So halve the square of the diagonal and take the square root.", { "√(\($0[0])² ÷ 2)" }, { root(sq($0[0]) / n(2)) }),
              ]),
        Shape(name: "trapezium", words: "trapezium", extra: "isosceles",
              quantities: [q("A", 2, "area", "area"), q("h", 1, #"(?:perpendicular |vertical )?height|(?:perpendicular )?distance between (?:the (?:two )?parallel sides|them)"#, "height"), q("a", 1, "(?!)", "first parallel side"), q("b", 1, #"(?:length of (?:the )?)?other parallel side"#, "other parallel side")],
              rules: [
                r("A", ["a", "b", "h"], "Half the sum of the parallel sides, times the height.", { "½ × (\($0[0]) + \($0[1])) × \($0[2])" }, { .multiply([.half, $0[0] + $0[1], $0[2]]) }),
                r("h", ["A", "a", "b"], "The area is half the sum of the parallel sides times the height. So double it, then divide by that sum.", { "2 × \($0[0]) ÷ (\($0[1]) + \($0[2]))" }, { n(2) * $0[0] / ($0[1] + $0[2]) }),
                r("b", ["A", "a", "h"], "The area is half the sum of the parallel sides times the height. So double it, divide by the height, and take off the side that's known.", { "2 × \($0[0]) ÷ \($0[2]) − \($0[1])" }, { n(2) * $0[0] / $0[2] - $0[1] }),
              ]),
        Shape(name: "parallelogram", words: "parallelogram", extra: "",
              quantities: [q("A", 2, "area", "area"), q("h", 1, #"(?:perpendicular |vertical )?height"#, "height"), q("b", 1, "base(?: length)?", "base")],
              rules: [
                r("A", ["b", "h"], "Base × perpendicular height.", { "\($0[0]) × \($0[1])" }, { $0[0] * $0[1] }),
                r("h", ["A", "b"], "The area is base × height, so divide it by the base.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
                r("b", ["A", "h"], "The area is base × height, so divide it by the height.", { "\($0[0]) ÷ \($0[1])" }, { $0[0] / $0[1] }),
              ]),
        Shape(name: "rhombus", words: "rhombus", extra: "",
              quantities: [q("A", 2, "area", "area"), q("a", 1, "(?!)", "one diagonal"), q("b", 1, #"(?:length of (?:the )?)?other diagonal"#, "other diagonal"), q("s", 1, #"(?:side length|length of (?:each|one|a) side|sides?)(?: of length)?"#, "length of each side"), q("P", 1, "perimeter", "perimeter")],
              rules: [
                r("A", ["a", "b"], "The diagonals cross at right angles, so the area is half of one times the other.", { "½ × \($0[0]) × \($0[1])" }, { .multiply([.half, $0[0], $0[1]]) }),
                r("b", ["A", "a"], "The area is half of one diagonal times the other. So double it, then divide by the one that's known.", { "2 × \($0[0]) ÷ \($0[1])" }, { n(2) * $0[0] / $0[1] }),
                r("s", ["a", "b"], "The diagonals cut each other in half at right angles, so half of each and a side make a right-angled triangle.", { "√((\($0[0]) ÷ 2)² + (\($0[1]) ÷ 2)²)" }, { root(sq($0[0] / n(2)) + sq($0[1] / n(2))) }),
                r("s", ["P"], "All four sides are the same length.", { "\($0[0]) ÷ 4" }, { $0[0] / n(4) }),
                r("P", ["s"], "All four sides are the same length.", { "4 × \($0[0])" }, { n(4) * $0[0] }),
              ]),
        Shape(name: "kite", words: "kite", extra: "",
              quantities: [q("A", 2, "area", "area"), q("a", 1, "(?!)", "one diagonal"), q("b", 1, #"(?:length of (?:the )?)?other diagonal"#, "other diagonal")],
              rules: [
                r("A", ["a", "b"], "The diagonals cross at right angles, so the area is half of one times the other.", { "½ × \($0[0]) × \($0[1])" }, { .multiply([.half, $0[0], $0[1]]) }),
                r("b", ["A", "a"], "The area is half of one diagonal times the other. So double it, then divide by the one that's known.", { "2 × \($0[0]) ÷ \($0[1])" }, { n(2) * $0[0] / $0[1] }),
              ]),
        Shape(name: "triangle", words: "triangle", extra: "right-angled",
              quantities: [q("A", 2, "area", "area"), q("h", 1, #"(?:perpendicular |vertical )?height"#, "height"), q("b", 1, "base(?: length)?", "base")],
              rules: [
                r("A", ["b", "h"], "Half the base times the height.", { "½ × \($0[0]) × \($0[1])" }, { .multiply([.half, $0[0], $0[1]]) }),
                r("h", ["A", "b"], "The area is half the base times the height. So double it, then divide by the base.", { "2 × \($0[0]) ÷ \($0[1])" }, { n(2) * $0[0] / $0[1] }),
                r("b", ["A", "h"], "The area is half the base times the height. So double it, then divide by the height.", { "2 × \($0[0]) ÷ \($0[1])" }, { n(2) * $0[0] / $0[1] }),
              ]),
    ]

    /// Every shape's name, in the singular: more than one of something is another question.
    static let names = #"semi-?circle|quarter[- ]circle|quadrant|circle|sector|cylinder|cone|hemisphere|sphere|cube|cuboid|pyramid|prism|rectangle|square|trapezium|parallelogram|rhombus|kite|triangle"#

    // MARK: Things that are a shape

    /// "A circular pond", "a water tank in the shape of a cuboid", "a wheel": the thing's own name changed for its shape's.
    static func renamed(_ words: inout GeometryWords) {
        let shapes = [("semi-?circular", "semicircle"), ("circular", "circle"), ("cylindrical", "cylinder"), ("hemispherical", "hemisphere"), ("spherical", "sphere"), ("conical", "cone"), ("cubic(?:al)?", "cube"),
                      ("rectangular", "rectangle"), ("square", "square"), ("triangular", "triangle")]
        // (Not a part of something else: "a circular base", "a square-based pyramid".)
        let part = #"base|based|ends?|faces?|cross|top|bottom|lid|hole|path|prism|pyramid|box|block|track|arc|ring|border|cone|cylinder|cross-section|garden with|and|shape|root|number|of|is|has|with|cut|inside|in|are|was|side|area|cm|m|mm|km"#
        var names: [(thing: String, shape: String)] = []
        for (word, shape) in shapes {
            guard let found = words.groups(#"\b\#(word) (?!(?:\#(part))\b)([a-z]{3,}(?: (?:table ?top|top|bed|field|pool|tank|tin|pond|face))?)(?= (?:has|is|with|of|measures|measuring|which|that|whose|holds)\b|[.,;?]| \|| \d)"#), !names.contains(where: { $0.thing == found[1] }) else { continue }
            words.change(#"\b\#(word) \#(found[1])\b"#, to: shape)
            names.append((found[1], shape))
        }
        // "A pond is in the shape of a circle", "A water tank is a cuboid".
        let sort = "\(Self.names)|square[- ]based pyramid|triangular prism|rectangular prism"
        // "A field in the shape of a trapezium with parallel sides…"
        if let found = words.groups(#"\b(?:an?|the) (?!(?:\#(Self.names)|base|section|end|face|side|top)\b)([a-z]{3,}) (?:is )?(?:in the shape of|shaped like) an? (\#(sort)) (?=with\b|whose\b|of\b|\d)"#) {
            words.change(NSRegularExpression.escapedPattern(for: found[0]), to: "a \(found[2]) ")
            words.change("\\b\(found[1])\\b", to: found[2])
            names.append((found[1], found[2]))
        }
        if let found = words.groups(#"(?:^|[.?!,;|] ?)(?:an?|the|this|here is an?) ((?:[a-z]+ ){0,2}?)([a-z]{3,}),? (?:which )?(?:is|has|made) (?:made )?(?:in )?(?:(?:the|a) (?:shape|form) of |shaped like |modelled as |modelled by )?an? (?:solid |closed |right )?(\#(sort))\b(?! (?:base|cross|based|end))"#),
           found[2].range(of: "^(?:\(Self.names)|base|section|end|face|side|top|area|angle|radius|diameter|height|length|width|volume|perimeter|triangle|polygon|there|diagram)$", options: [.regularExpression, .caseInsensitive]) == nil,
           found[1].range(of: #"\b(?:of|is|has|cross|not|one|each|area|two|small|large|smaller|larger|big|bigger|other|second|first)\b"#, options: [.regularExpression, .caseInsensitive]) == nil {
            let front = NSRegularExpression.escapedPattern(for: found[1])
            let sentence = NSRegularExpression.escapedPattern(for: found[0].trimmingCharacters(in: CharacterSet(charactersIn: " .,;|?!")))
            words.change(sentence, to: "a \(found[3])")
            words.change("\\b(?:\(front))?\(found[2])\\b", to: found[3])
            names.append((found[2], found[3]))
        }
        if names.isEmpty {
            for (thing, shape) in [("wheel|coin|pizza|dinner plate|plate|disc|roundabout|clock face|cd", "circle"), ("football|tennis ball|cricket ball|golf ball|bowling ball|ball bearing|ball|marble|globe", "sphere")] {
                if words.has("\\b(?:\(thing))\\b"), !words.has("\\b(?:\(Self.names))\\b") { words.change("\\b(?:\(thing))\\b", to: shape); break }
            }
        }
        // Something flat given its width and its height or length is a rectangle.
        if names.isEmpty, !words.has("\\b(?:\(Self.names)|triangle|diagonal line)\\b"), let found = words.groups(#"\b((?:(?:television|tv|computer|phone|cinema|laptop) )?screen|field|garden|carpet|lawn|sheet of paper|piece of paper|page|poster|door|window|flag|football pitch|pitch|court|car park|wall|board|picture|painting|photo(?:graph)?|floor|patio|gate|noticeboard|playground|park|room)\b[^.?|]*?\#(GeometryWords.quantity) (?:wide|high|long|tall|by)\b,?(?: and)? (?:is )?\#(GeometryWords.quantity)(?: (?:wide|high|long|tall)\b)?"#) {
            words.change(#"(?<=\d) ?(mm|cm|m|km) (?:high|tall)\b"#, to: words.has(#"\d ?(?:mm|cm|m|km) long\b"#) ? " $1 wide" : " $1 long")
            names.append((found[1], "rectangle"))
        }
        // "A cuboid with a square base of side 5 cm": its length and its width.
        if words.has(#"\bcuboid\b"#) {
            words.change(#"\b(?:has |with )?(?:a )?square base(?: (?:of|with))?(?: (?:a|each))?(?: (?:side|sides|side length|side lengths))(?: of)?(?: length)? \#(GeometryWords.quantity)"#, to: "with length $1$2 $3$4 and width $1$2 $3$4")
        }
        // "A cuboid tank", "a cylinder tin": the shape is all that matters. The longest rod that fits in a box is its diagonal.
        words.change(#"\b(cuboid|cylinder|cube|cone|sphere|hemisphere) (?:water |storage |metal |glass )?(?:tank|box|container|block|pool|tin|can|jar|vase|bowl|glass|mug|bucket|tub|carton|shape)\b"#, to: "$1")
        words.change(#"\b(?:length of )?(?:the )?longest (?:straight )?(?:thin )?(?:rod|pencil|pole|stick|straw|pen|ruler|needle|line)(?: (?:that|which))? (?:will |can |could |would )?(?:just )?(?:fits?|be (?:placed|put))(?: exactly| completely| entirely)? (?:inside|in|into)\b"#, to: "length of the longest diagonal of")
        // "How many litres does a tank of radius 50 cm and height 1.2 m hold?": what it's like, then the question.
        if let found = words.groups(#"\bhow (many (?:litres|ml)|much)( (?:of )?[a-z]+)? (does|can|will|would|could) (an?|the|this) ((?:[a-z]+ ){0,2}?(?:\#(Self.names)))\b((?:[^?.|]|\.(?=\d))*?\d(?:[^?.|]|\.(?=\d))*?) (hold|contain)\b"#) {
            words.change(NSRegularExpression.escapedPattern(for: found[0]), to: "\(found[4]) \(found[5])\(found[6]). how \(found[1])\(found[2]) \(found[3]) it \(found[7])")
        }
        // A tank or a box given three measurements is a cuboid.
        if names.isEmpty, !words.has("\\b(?:\(Self.names))\\b"), let found = words.groups(#"\b(tank|box|container|carton|crate|room|brick|swimming pool|pool|freezer|trough|block of wood|block|skip|fish ?tank)\b[^.?|]*?\#(GeometryWords.quantity) ?(?:\bby\b|×|x) ?\#(GeometryWords.quantity) ?(?:\bby\b|×|x) ?\d"#) {
            names.append((found[1], "cuboid"))
        }
        if names.isEmpty, !words.has("\\b(?:\(Self.names))\\b"), let found = words.groups(#"\b(tank|box|container|carton|crate|room|swimming pool|pool|freezer|trough|skip|fish ?tank)\b[^.?|]*?\d ?(?:mm|cm|m) (?:long|wide|high|deep|tall)\b[^.?|]*?\d ?(?:mm|cm|m) (?:long|wide|high|deep|tall)\b[^.?|]*?\d ?(?:mm|cm|m) (?:long|wide|high|deep|tall)\b"#) { names.append((found[1], "cuboid")) }
        for (thing, shape) in names {
            words.change("\\b\(NSRegularExpression.escapedPattern(for: thing))\\b", to: shape)
            // (A fish tank is "the tank" from then on.)
            if let last = thing.split(separator: " ").last, last != thing { words.change("\\bthe \(NSRegularExpression.escapedPattern(for: String(last)))\\b", to: "the \(shape)") }
        }
        words.change(#"\bcircle (?:top|surface|lid)\b"#, to: "circle")
        // "The arc AB of a circle with centre O and radius 12 cm has length 8π cm": a sector, and its arc.
        words.change(#"\b(?:the |an )?(?:minor )?arc(?: (?-i:[A-Z]{2}))? of (?:a|the) circle((?:,| with| of| centre| and)[^.?|]*?\d[^.?|]*?) (?:has|is) (?:a |of )?length (?:of )?(?=\d)"#, to: "a sector$1 has arc length ")
    }

    // MARK: Reading the question

    static func problem(_ given: GeometryWords) -> Problem? {
        guard let (words, shape, facts, asked) = understood(given) else { return nil }
        // (The rest of the turn, where the angle given is the smaller sector's.)
        guard shape.name == "sector", given.has(#"\bmajor (?:sector|arc)\b"#), let angle = facts.first(where: { $0.quantity.key == "t" })?.measure.value, let other = GeometryValue(.integer(360) - angle.exact), other.isNeat, given.has(#"(?<![\d.])\#(other.inSum) ?°"#) else { return worked(words, shape, facts, asked) }
        var problem = worked(words, shape, facts, asked)
        problem?.lead.insert(Step("Find the angle of the major sector", "The two sectors make a full turn between them: 360°.", [MathLine(.symbol("360 − \(other.inSum)"), angle.written, suffix: "°")]), at: 0)
        return problem
    }

    /// A shape's size on its own, for a question that goes on to use it.
    struct Size {
        var value: GeometryValue
        var unit: GeometryUnit?
        var steps: [Step]
    }

    static func size(_ question: String) -> Size? {
        guard let given = GeometryWords(question), given.offered.isEmpty, !given.form.isRounded, given.form.pi == nil, let (_, shape, facts, asked) = understood(given), asked.count == 1, let found = found(shape, facts, asked, wanted: nil), let value = found.known[asked[0].key] else { return nil }
        // (There's more than one shape about: whose area it is.)
        let steps = found.steps.map { $0.title == "Find the \(asked[0].label)" ? $0.hinted("Find the \(asked[0].label) of the \(shape.name)") : $0 }
        return Size(value: value, unit: found.base.flatMap { asked[0].power == 0 ? nil : GeometryUnit($0, power: asked[0].power) }, steps: steps)
    }

    private typealias Understood = (words: GeometryWords, shape: Shape, facts: [(quantity: Quantity, measure: GeometryWords.Measure)], asked: [Quantity])

    private static func understood(_ given: GeometryWords) -> Understood? {
        var words = given
        renamed(&words)
        // "The volume of water needed to fill it": all it holds.
        words.change(#"\bvolume of (?:the )?(?:water|liquid|oil|sand|soil|concrete)(?: (?:that is|that's|which is))? (?:needed|required)(?: to (?:completely )?fill (?:it|the [a-z]+)(?: completely)?)?(?= ?[.,?|]| in\b|$)"#, to: "volume")
        words.change(#"\bexact value of (?:the )?(?=(?:total |curved )*(?:surface )?(?:area|volume|perimeter|circumference)\b)"#, to: "exact ")
        words.change(#"\b(\#(Self.names)) (?:of|made of|made from|made out of) (?:metal|card|cardboard|paper|wood|glass|plastic|land|fabric|material|cloth|grass|steel|tin|foil|carpet|turf|stone|wire)\b"#, to: "$1")
        words.change(#"\b(?:some |the )?(?:water|liquid|oil) is (?:then )?poured (?:in|into (?:it|the [a-z]+))(?: until it is| up)? to (?:an? )?depth of\b"#, to: "with depth")
        // Water in it goes as high as its depth, whatever the tank's own height.
        if words.has(#"\bdepth\b|\bdeep\b"#), words.has(#"\b(?:water|liquid|oil)\b"#), !words.has(#"\b(?:poured|rises?|added|increase|decrease|flows?|rate|leaks?)\b"#) {
            words.change(#"\b(?:is |are |and )?(?:partly |partially )?(?:filled|contains water|holds water|containing water)(?: with (?:some )?(?:water|liquid|oil))? to (?:an? )?(?:depth|height) of\b"#, to: "with height")
            words.change(#"\bwater is poured (?:in|into (?:it|the tank|the container))(?: until it is| up)? to (?:an? )?depth of\b"#, to: "with depth")
            // (The tank's own height isn't how high the water is.)
            if words.has(#"\bwith (?:height|depth) ?\d"#), words.has(#"\bheight\b(?: of| is)? ?\d.*\bwith (?:height|depth) \d"#) { words.change(#"(?:,? ?(?:and )?(?:a )?height(?: of| is)? \#(GeometryWords.quantity))(?=.*\bwith (?:height|depth) \d)"#, to: "") }
            if words.has(#"\bwith (?:height|depth) ?\d"#) { words.change(#",? ?(?:and )?\b\#(GeometryWords.quantity) (?:high|tall|deep)\b(?=.*\bwith (?:height|depth) \d)"#, to: "") }
            words.change(#"\bwith depth(?= \d)"#, to: "with height")
            if let found = words.take(#"\bhow many (litres|ml) (?:of )?(?:water|liquid|oil)? ?(?:is|are) (?:there )?(?:in|inside) (?:it|the [a-z]+)(?: now)?"#) {
                guard words.form.unit == nil else { return nil }
                words.form.unit = GeometryUnit(found[1])
                words = words.adding(" work out the volume")
            }
            words.change(#"\bvolume of (?:the )?(?:water|liquid|oil)(?: (?:in|inside) (?:the |it\b)(?: ?[a-z]+)?)?"#, to: "volume")
        }
        // Which shape it is about: one only, but that a sector is of a circle, and a prism may have a triangle for its end.
        guard let shape = all.first(where: { words.has("\\b(?:\($0.words))\\b") }) else { return nil }
        // A circle that touches all the sides of a square is as wide as the square.
        if shape.name == "circle", words.has(#"\bsquare\b"#) {
            let touching = #"\b(?:drawn |fits? |fitted |placed |cut )?(?:exactly |just )?(?:inside|in|from) (?:a|the) square(?: with| of)*(?: a)? (?:side|sides|side length|side lengths)(?: of)?(?: length)? "# + GeometryWords.quantity + #"(?: so that|,? (?:and|which))? ?(?:it |the circle )?(?:just )?(?:touches|touching) (?:all )?(?:four |the |of |its |4 )*(?:sides|edges)(?: of the square)?"#
            guard let found = words.groups(touching) else { return nil }
            words.change(touching, to: "with diameter \(found[1])\(found[2]) \(found[3])\(found[4])")
        }
        // The major sector has the rest of the turn, where the angle given is the smaller one.
        if shape.name == "sector", words.has(#"\bmajor (?:sector|arc)\b"#), !words.has(#"\bminor\b"#), let found = words.groups(#"(\d+(?:\.\d+)?) ?°"#), let angle = GeometryExact.parse(found[1]) {
            if angle.double < 180 { words.change(#"(?<![\d.])\#(NSRegularExpression.escapedPattern(for: found[1])) ?°"#, to: "\(Format.text((GeometryExact(360) - angle).expr))°") }
            words.change(#"\bmajor (?=sector|arc)"#, to: "")
        }
        // "A minor sector has angle 100°. Work out the area of the major sector": the rest of the same circle.
        else if shape.name == "sector", words.has(#"\b\#(GeometryWords.verb) (?:the )?[a-z ]*\bmajor (?:sector|arc)\b"#), let found = words.groups(#"\bminor (?:sector|arc)\b[^.?]*?\bangle (?:of )?(\d+(?:\.\d+)?) ?°"#), let angle = GeometryExact.parse(found[1]), angle.double < 180, !words.has(#"\b(?:difference|and the major|each|both)\b"#) {
            words.change(#"(?<![\d.])\#(NSRegularExpression.escapedPattern(for: found[1])) ?°"#, to: "\(Format.text((GeometryExact(360) - angle).expr))°")
            words.change(#"\b(?:major|minor) (?=sector|arc)"#, to: "")
        }
        // "…a square base of side x cm… Work out x": the letter is that size's name.
        if let ask = words.groups(#"\b(\#(GeometryWords.verb)) (?:the )?(?:value of )?(?-i:([a-z]))(?![A-Za-z'])(?! ?[-+=\d])"#) {
            for quantity in shape.quantities where quantity.power > 0 {
                let told = #"\b((?:with |has |and |of |a |the |its |is )*)(?:\#(quantity.names)\#(quantity.key == "s" ? "|sides?" : ""))(?![a-z])(?: is| of| =| equal to)? ?(?-i:\#(ask[2]))(?: ?(?:mm|cm|m|km))?(?:\^\d)?(?![A-Za-z\d])(?! ?[-+*/])"#
                guard words.has(told) else { continue }
                words.change(told, to: " ")
                guard !words.has(#"\d(?-i:\#(ask[2]))(?![a-z])"#) else { return nil }
                words.change(NSRegularExpression.escapedPattern(for: ask[0]), to: "\(ask[1]) the \(quantity.label)")
                break
            }
        }
        // (A triangle whose sides or angles are given is worked out as a triangle.)
        if shape.name == "triangle", !words.has(#"\b(?:base|height)\b"#) { return nil }
        // "ABCD is a rectangle. AB = 7 cm and AD = 24 cm": its corners go round it in order, so AB is its length and AD its width.
        if ["rectangle", "square"].contains(shape.name), let named = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{4})) is an? (?=rectangle|square)"#) ?? words.take(#"(?<=rectangle |square )(?-i:([A-Z]{4}))(?![A-Za-z])"#), Set(named[1]).count == 4 {
            let at = Array(named[1]).map(String.init)
            func both(_ a: Int, _ b: Int) -> String { "\(at[a])\(at[b])|\(at[b])\(at[a])" }
            words.change("(?<![A-Za-z])(?:the )?(?:diagonal )?(?-i:\(both(0, 2))|\(both(1, 3)))(?![A-Za-z])", to: "diagonal")
            words.change("(?<![A-Za-z])(?:side )?(?-i:\(both(0, 1))|\(both(2, 3)))(?![A-Za-z])", to: shape.name == "square" ? "side" : "length")
            words.change("(?<![A-Za-z])(?:side )?(?-i:\(both(1, 2))|\(both(3, 0)))(?![A-Za-z])", to: shape.name == "square" ? "side" : "width")
            words.change(#"\blength (?:of )?(?:the )?(?=length|width|diagonal|side)"#, to: "")
        }
        // "ABCD is a trapezium with AB parallel to DC. AB = 7 cm, DC = 13 cm": its parallel sides.
        if shape.name == "trapezium", words.take(#"(?<![A-Za-z])(?-i:[A-Z]{4}) is a (?=trapezium)|(?<=trapezium )(?-i:[A-Z]{4})(?![A-Za-z])"#) != nil, let sides = words.take(#"\b(?:with |in which |where |and )*(?-i:([A-Z])([A-Z])) (?:is )?parallel to (?-i:([A-Z])([A-Z]))(?![A-Za-z])"#) {
            func size(_ a: String, _ b: String) -> String? { words.take(#"(?<![A-Za-z])(?:side )?(?-i:\#(a)\#(b)|\#(b)\#(a)) ?(?:=|is) ?\#(GeometryWords.quantity)"#).map { "\($0[1])\($0[2]) \($0[3])\($0[4])" } }
            guard let one = size(sides[1], sides[2]), let two = size(sides[3], sides[4]) else { return nil }
            words = words.adding(". parallel sides \(one) and \(two)")
        }
        // (A parallelogram's sloping side has nothing to do with its area once the height is told.)
        if shape.name == "parallelogram", words.has(#"\bheight\b"#), words.has(#"\b\#(GeometryWords.verb) (?:the |its )?(?:exact )?area\b"#) {
            _ = words.take(#",? ?\b(?:and |with |has |the |its |a )*(?:slant|slanted|slanting|sloping) (?:side|edge|height)s?(?: lengths?)?(?: of| is| are| =)* ?\#(GeometryWords.quantity)"#)
        }
        if ["rectangle", "square", "triangle"].contains(shape.name), words.has(#"(?-i:\b[A-Z]{2,4}\b)|\bangle\b"#) { return nil }
        return read(words, shape)
    }

    static let joining = #"(?: ?(?:,|=|:|\bis\b|\bare\b|\bof\b|\bequals?\b|\bequal to\b|\bmeasures\b|\bmeasuring\b|\bmeasure\b|\blengths?\b|\ba\b|\ban\b|\bexactly\b))* ?"#

    /// The measurements given and the ones asked for, crossed out of the question.
    private static func read(_ start: GeometryWords, _ shape: Shape) -> Understood? {
        var words = start
        let own = shape.words, verb = GeometryWords.verb, number = GeometryWords.quantity
        // (A sector is described by the circle it's part of: "the radius of the circle".)
        // (Its radius is the circle's too, but its area isn't the circle's area.)
        let isPart = ["sector", "semicircle", "quarter circle"].contains(shape.name)
        func ofIt(_ quantity: Quantity) -> String {
            let whole = isPart && ["r", "d", "t"].contains(quantity.key) ? own + "|circle" : own
            return #"(?: (?:of|for) (?:the |a |an |its |this )?(?:whole |solid |given |closed )?(?:\#(whole)))?"# + (isPart && !["r", "d", "t", "B", "C"].contains(quantity.key) ? #"(?! of (?:the |a |an |its |this )?(?:whole |full )?circle)"# : "")
        }
        // Names that say nothing: "a circle, centre O", "OAB is a sector", "cylinder C".
        if ["circle", "sector", "semicircle", "quarter circle"].contains(shape.name) {
            _ = words.take(#"\b(?-i:[A-Z]{3}|[A-Z]) is an? (?:minor )?(?=\#(own)\b)"#)
            _ = words.takeAll(#"(?:,? (?:with|and))?,? (?:the )?centre (?:is |at |point )?(?-i:[A-Z])\b(?: and)?,?|(?-i:\bO\b) is the centre(?: of the circle)?"#)
        }
        // What's asked for, the longer names first so that "surface area" isn't read as "area".
        var asked: [Quantity] = []
        for quantity in shape.quantities {
            while words.take(#"\b\#(verb) (?:for )?(?:the |its |an? )?(?:(?:exact |total )?value of (?:the |its )?|exact |total |length of (?:the |its |one |a )?|size of (?:the |its |one )?)*(?:\#(quantity.names))(?![a-z])\#(ofIt(quantity))"#) != nil { asked.append(quantity) }
        }
        let tall = [("h", "high|tall|deep"), ("l", "long"), ("L", "long"), ("w", "wide")]
        for (key, word) in tall {
            guard let quantity = shape.quantities.first(where: { $0.key == key }) else { continue }
            if words.take(#"\bhow (?:\#(word)) is (?:the |it\b|this )?(?:\#(own))?"#) != nil { asked.append(quantity) }
        }
        // "Work out the area and the perimeter of …"
        for quantity in shape.quantities where !asked.isEmpty {
            if words.take(#"(?<=\|) ?,? and (?:also )?(?:the |its )?(?:exact |total )?(?:\#(quantity.names))(?![a-z])(?! ?(?:is|=|of) ?\d| \d)\#(ofIt(quantity))"#) != nil { asked.append(quantity) }
        }
        // How much it holds: its volume in litres.
        if let volume = shape.quantities.first(where: { $0.key == "V" }) {
            if let found = words.take(#"\bhow (?:many (litres|ml)|much) (?:of )?(?:water|liquid|oil|milk|juice|petrol|sand|soup|paint)? ?(?:(?:does|can|will|would|could) (?:the |it\b|this )?(?:\#(own))? ?(?:hold|contain)|(?:the |it\b|this )?(?:\#(own))? ?(?:(?:can|will|could) hold|holds))(?: in total)?(?: when (?:it is |it's )?(?:completely )?full| in total)?"#) {
                asked.append(volume)
                if words.form.unit == nil { words.form.unit = GeometryUnit(found[1].isEmpty ? "litres" : found[1]) }
            } else if asked.contains(where: { $0.key == "V" }), start.said(#"\bcapacity\b"#), !words.has(#"\bcapacity\b"#), words.form.unit == nil {
                words.form.unit = GeometryUnit("litres")
            }
        }
        guard (1...2).contains(asked.count), Set(asked.map(\.key)).count == asked.count else { return nil }
        // What's given.
        var facts: [(quantity: Quantity, measure: GeometryWords.Measure)] = []
        func add(_ key: String, _ measure: GeometryWords.Measure?) -> Bool {
            guard let measure, let quantity = shape.quantities.first(where: { $0.key == key }), !facts.contains(where: { $0.quantity.key == key }), measure.value.size > 0 else { return false }
            if quantity.power == 0 { guard measure.isAngle || measure.unit == nil, measure.value.size < 360 else { return false } }
            else { guard !measure.isAngle, measure.unit == nil || measure.unit?.power == quantity.power else { return false } }
            facts.append((quantity, measure))
            return true
        }
        // "3 cm by 4 cm by 6 cm", with the unit perhaps only on the last.
        let lead = #"(?:(?:with |and |of |has |by )*(?:the )?(?:dimensions|measurements|sides|edges|measuring|measures|size)(?: of(?: lengths?)?| are| is|:)* ?)?"#
        if ["cuboid", "rectangle", "square-based pyramid"].contains(shape.name) {
            let by = #" ?(?:\bby\b|×|x|\*) ?"#
            if shape.name == "cuboid", let found = words.take(lead + number + by + number + by + number) ?? words.take(#"(?:with |of |has |its )*(?:dimensions|sides|edges|side lengths|edge lengths|measurements)(?: of)?(?: lengths?)?(?: are|:)? ?"# + number + ",? " + number + ",? and " + number)
                ?? words.take(#"(?:the |its |with )*length, (?:the )?width,? and (?:the )?height(?: of (?:the|a) cuboid)?(?: are| of|:)? ?"# + number + ",? " + number + ",? and " + number) {
                guard let last = GeometryWords.measure(found[9...12]), var a = GeometryWords.measure(found[1...4]), var b = GeometryWords.measure(found[5...8]) else { return nil }
                if a.unit == nil, b.unit == nil { a.unit = last.unit; b.unit = last.unit }
                guard add("l", a), add("w", b), add("h", last) else { return nil }
            } else if let found = words.take(lead + number + by + number) {
                guard let last = GeometryWords.measure(found[5...8]), var a = GeometryWords.measure(found[1...4]) else { return nil }
                if a.unit == nil { a.unit = last.unit }
                if shape.name == "square-based pyramid" {
                    // (A rectangular base: its area is all that's needed.)
                    guard a.unit == last.unit, let area = GeometryValue(a.value.exact * last.value.exact), add("B", .init(value: area, unit: last.unit?.raised(2), isAngle: false)) else { return nil }
                } else {
                    guard add("l", a), add("w", last) else { return nil }
                }
            }
        }
        if shape.name == "trapezium", let found = words.take(#"(?:the )?(?:two )?parallel sides(?: that are| which are| are| have lengths?| of lengths?| of|:)* ?"# + number + " and " + number) {
            guard var a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]) else { return nil }
            if a.unit == nil { a.unit = b.unit }
            guard add("a", a), add("b", b) else { return nil }
        }
        if shape.name == "trapezium", let found = words.take(#"\bone (?:of (?:the|its) )?parallel sides?(?: is| has length| of length| =)* ?"# + number) { guard add("a", GeometryWords.measure(found[1...4])) else { return nil } }
        if ["rhombus", "kite"].contains(shape.name), let found = words.take(#"(?:the )?(?:two )?diagonals(?: of (?:the |a |this )?(?:rhombus|kite))?(?: that are| which are| are| have lengths?| of lengths?| of|:)* ?"# + number + " and " + number) {
            guard var a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]) else { return nil }
            if a.unit == nil { a.unit = b.unit }
            guard add("a", a), add("b", b) else { return nil }
        }
        if ["rhombus", "kite"].contains(shape.name), let found = words.take(#"\bone (?:of (?:the|its) )?diagonals?(?: is| has length| of length| =)* ?"# + number) { guard add("a", GeometryWords.measure(found[1...4])) else { return nil } }
        // "The radius and height are 5 cm and 8 cm": two names, then two sizes in the same order.
        for first in shape.quantities where first.power > 0 {
            for second in shape.quantities where second.key != first.key && second.power == first.power {
                if words.has(#"(?:\#(first.names)) and (?:the |its )?(?:\#(second.names))\b"#),
                   let found = words.take(#"\b(?:\#(first.names)) and (?:the |its )?(?:\#(second.names))\#(ofIt(second))(?: are| of| =|:)+ ?"# + number + " and " + number + #"(?: respectively)?"#) {
                    guard var a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]) else { return nil }
                    if a.unit == nil { a.unit = b.unit }
                    guard add(first.key, a), add(second.key, b) else { return nil }
                }
            }
        }
        for quantity in shape.quantities {
            // "radius 5 cm", "the radius of the circle is 5 cm", "radius, r, = 5 cm"; then "a 5 cm radius".
            if let found = words.take(#"(?<![a-z])(?<!slant )(?:\#(quantity.names))(?![a-z])\#(ofIt(quantity))(?:,? (?-i:[a-zA-Z])(?= ?=),?)?\#(joining)"# + number) {
                guard add(quantity.key, GeometryWords.measure(found[1...4])) else { return nil }
            }
        }
        for (key, word) in tall where shape.quantities.contains(where: { $0.key == key }) {
            if let found = words.take(number + #" (?:\#(word))\b"#) { guard add(key, GeometryWords.measure(found[1...4])) else { return nil } }
        }
        for quantity in shape.quantities where words.has(#"\d"#) {
            if let found = words.take(number + #" (?:\#(quantity.names))(?![a-z])"#) { guard add(quantity.key, GeometryWords.measure(found[1...4])) else { return nil } }
        }
        // (A prism with some other end than a triangle: only by that end's area.)
        if shape.name == "prism", facts.contains(where: { $0.quantity.key == "b" || $0.quantity.key == "h" }) || asked.contains(where: { $0.key == "b" || $0.key == "h" }), words.has(#"\b(?:hexagon|pentagon|octagon|trapezium|parallelogram)"#) { return nil }
        guard !facts.isEmpty, words.isUsedUp("\(own)|\(shape.extra)|shape|object") else { return nil }
        return (words, shape, facts, asked)
    }

    // MARK: Working it out

    /// Everything that can be worked out on the way to what's asked for, with the steps it took.
    private static func found(_ shape: Shape, _ facts: [(quantity: Quantity, measure: GeometryWords.Measure)], _ asked: [Quantity], wanted unit: GeometryUnit?) -> (known: [String: GeometryValue], base: String?, steps: [Step])? {
        guard !asked.contains(where: { target in facts.contains { $0.quantity.key == target.key } }) else { return nil }
        // Everything in one unit.
        guard let (start, base, change) = GeometryUnits.together(facts.map { ($0.quantity.key, $0.measure) }, wanted: unit) else { return nil }
        var known = start
        var steps: [Step] = change.map { [$0] } ?? []
        // A formula at a time, until what's asked for is found.
        let inputs = Set(known.keys)
        var made: [String: Rule] = [:], order: [String] = []
        let wanted = asked.map(\.key)
        for _ in 0..<5 where !wanted.allSatisfy({ known[$0] != nil }) {
            for (out, rule, value) in shape.rules.compactMap({ rule -> (String, Rule, GeometryValue)? in
                guard known[rule.out] == nil, rule.needs.allSatisfy({ known[$0] != nil }), let value = GeometryValue(rule.make(rule.needs.compactMap { known[$0]?.exact })), value.size > 0 else { return nil }
                return (rule.out, rule, value)
            }) where known[out] == nil {
                known[out] = value
                made[out] = rule
                order.append(out)
            }
        }
        guard wanted.allSatisfy({ known[$0] != nil }) else { return nil }
        // Only the ones it took, and every measurement given has to be one of them, or agree with them.
        var used = Set<String>()
        func collect(_ key: String) { if used.insert(key).inserted { made[key]?.needs.forEach(collect) } }
        wanted.forEach(collect)
        for key in inputs.subtracting(used) {
            guard let value = known[key]?.size, let check = shape.rules.first(where: { rule in rule.out == key && rule.needs.allSatisfy { known[$0] != nil } && !rule.needs.contains(key) }),
                  let same = GeometryValue(check.make(check.needs.compactMap { known[$0]?.exact }))?.size, abs(same - value) < 0.005 * value else { return nil }
        }
        // (An angle of a sector is less than a whole turn.)
        if let angle = known["t"]?.size, angle >= 360 { return nil }
        func label(_ key: String) -> String { shape.quantities.first { $0.key == key }?.label ?? key }
        for key in order where used.contains(key) {
            guard let rule = made[key], let value = known[key] else { continue }
            let sum = rule.sum(rule.needs.map { known[$0]?.inSum ?? "" })
            let text = value.isNeat ? value.written : Expr.symbol(GeometryValue.short(value.size))
            let step = Step("Find the \(label(key))", rule.why, [MathLine(parts: [.symbol(label(key)), .symbol(sum), text], suffix: shape.quantities.first { $0.key == key }?.power == 0 ? "°" : nil)])
            // (On the way to the area of a segment, "the area" could be either.)
            steps.append(label(key) == "area" && !wanted.contains(key) ? step.hinted("Find the area of the \(shape.name)") : step)
        }
        return (known, base, steps)
    }

    static func worked(_ words: GeometryWords, _ shape: Shape, _ facts: [(quantity: Quantity, measure: GeometryWords.Measure)], _ asked: [Quantity]) -> Problem? {
        let form = words.form
        guard let (known, base, before) = found(shape, facts, asked, wanted: form.unit) else { return nil }
        var steps = before
        var lines: [MathLine] = [], approximation: String?
        for target in asked {
            guard var value = known[target.key] else { return nil }
            var unit = base.flatMap { target.power == 0 ? nil : GeometryUnit($0, power: target.power) }
            if target.power > 0, let wanted = form.unit, asked.count == 1 {
                // (An answer in litres is a volume; one in cm² is an area.)
                guard let from = unit, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
                if let step = new.step { steps.append(step) }
                value = new.value
                unit = wanted
            }
            if var pi = form.pi {
                pi = Simplify.run(pi)
                guard let size = GeometryUnits.replacing(value.exact, pi: pi).evaluate(), let new = GeometryValue(decimal: size) else { return nil }
                if value.hasPi { steps.append(Step("Use the value given for π", "", [MathLine(.symbol("π"), pi)])) }
                value = new
            }
            // (An area or a length with no π in it can't be given "in terms of π".)
            guard words.offers(value.size), let written = form.write(value, unit: unit, suffix: target.power == 0 ? "°" : nil) else { return nil }
            if let step = written.step { steps.append(step) }
            lines.append(written.line)
            approximation = written.approximation
        }
        let question = "\(asked.map(\.label).joined(separator: " and ")) of the \(shape.name)"
        if lines.count == 1 { return Geometry.told(question, lines, approximation: approximation, steps) }
        let both = zip(asked, lines).map { "\($0.label) = \($1.text)" }.joined(separator: ", ").replacingOccurrences(of: "/", with: "∕")
        return Geometry.told(question, [MathLine(.symbol(both))], steps)
    }
}

/// Turning one unit of length, area or volume into another.
enum GeometryUnits {
    /// The measurements given, put into one unit of length, with the step that does it where one was needed.
    static func together(_ facts: [(key: String, measure: GeometryWords.Measure)], wanted: GeometryUnit?) -> (known: [String: GeometryValue], unit: String?, step: Step?)? {
        guard let base = common(facts.compactMap(\.measure.unit), wanted: wanted) else { return nil }
        var known: [String: GeometryValue] = [:], changed: [MathLine] = []
        for (key, measure) in facts {
            known[key] = measure.value
            guard let unit = measure.unit, let base, let factor = factor(from: unit, to: base), factor != .one else { continue }
            guard let new = GeometryValue(measure.value.exact * factor), let to = GeometryUnit(base, power: unit.power) else { return nil }
            changed.append(MathLine(MathLine(measure.value.written, suffix: unit.text).asSymbol, new.written, suffix: to.text))
            known[key] = new
        }
        return (known, base, changed.isEmpty ? nil : Step("Put everything in \(base ?? "")", "Lengths have to be in the same unit before they're used together.", changed))
    }

    /// An answer turned into the unit it's asked for in.
    static func changed(_ value: GeometryValue, from: GeometryUnit, to wanted: GeometryUnit) -> (value: GeometryValue, step: Step?)? {
        guard let factor = factor(from: from, to: wanted) else { return nil }
        if factor == .one { return (value, nil) }
        guard let new = GeometryValue(value.exact * factor) else { return nil }
        return (new, step(from: from, to: wanted, value, new))
    }

    /// The unit of length to work in: the one every measurement is in already, or else the one the answer is wanted in
    /// if it's among them, or the smallest. An empty name where no unit is given at all, and nil where they don't go together.
    static func common(_ units: [GeometryUnit], wanted: GeometryUnit?) -> String?? {
        guard !units.isEmpty else { return wanted == nil ? .some(nil) : .none }
        if units.contains(where: { $0.tens == nil }) {
            guard Set(units.map(\.name)).count == 1, wanted == nil || wanted?.name == units[0].name else { return .none }
            return units[0].name
        }
        guard wanted?.tens != nil || wanted == nil else { return .none }
        let names = Set(units.filter { !$0.isCapacity }.map(\.name))
        if names.count == 1, let only = names.first { return only }
        if names.isEmpty { return "cm" }
        if let wanted, names.contains(wanted.name) { return wanted.name }
        guard let least = names.min(by: { (GeometryUnit.lengths[$0] ?? 0) < (GeometryUnit.lengths[$1] ?? 0) }) else { return .none }
        return least
    }

    static func ten(_ power: Int) -> Expr {
        guard abs(power) <= 18, let value = Rational(10).power(power) else { return .number(.real(pow(10, Double(power)))) }
        return .number(.exact(value))
    }

    static func factor(from unit: GeometryUnit, to other: GeometryUnit) -> Expr? {
        if unit == other { return .one }
        guard unit.power == other.power, let a = unit.tens, let b = other.tens else { return nil }
        return ten(a - b)
    }

    static func factor(from unit: GeometryUnit, to name: String) -> Expr? {
        GeometryUnit(name, power: unit.power).flatMap { factor(from: unit, to: $0) }
    }

    static func step(from unit: GeometryUnit, to other: GeometryUnit, _ value: GeometryValue, _ new: GeometryValue) -> Step {
        let (big, small) = (unit.tens ?? 0) > (other.tens ?? 0) ? (unit, other) : (other, unit)
        let name = big.name == "litres" ? "litre" : big.text, isSmaller = big == unit
        let size = Format.text(ten((big.tens ?? 0) - (small.tens ?? 0)))
        let isLength = unit.power == 1 || unit.isCapacity || other.isCapacity
        // ("1 m is 100 cm, so 1 m² is 100 × 100 cm².")
        let side = Format.text(ten(((big.tens ?? 0) - (small.tens ?? 0)) / max(unit.power, 1)))
        let why = isLength ? "1 \(name) is \(size) \(small.text), so \(isSmaller ? "multiply" : "divide") by \(size)."
            : "1 \(big.name) is \(side) \(small.name), so 1 \(big.text) is \(Array(repeating: side, count: unit.power).joined(separator: " × ")) \(small.text). \(isSmaller ? "Multiply" : "Divide") by that."
        let line = MathLine(MathLine(value.isNeat ? value.written : .number(.real(value.size)), suffix: unit.text).asSymbol, new.isNeat ? new.written : .number(.real(new.size)), suffix: other.text)
        // ("1 km = 100000 cm" is all there is to say of 1 km.)
        let rule = MathLine(.symbol("1 \(name)"), ten((big.tens ?? 0) - (small.tens ?? 0)), suffix: small.text)
        return Step("Change \(unit.text) to \(other.text)", why, value.size == 1 && big == unit ? [rule] : (isLength ? [line] : [rule, line]))
    }

    /// The same sum with a number in place of π.
    static func replacing(_ expr: Expr, pi: Expr) -> Expr {
        switch expr {
        case .constant(.pi): pi
        case .add(let parts): .add(parts.map { replacing($0, pi: pi) })
        case .multiply(let parts): .multiply(parts.map { replacing($0, pi: pi) })
        case .power(let base, let exponent): .power(replacing(base, pi: pi), replacing(exponent, pi: pi))
        case .function(let function, let inside): .function(function, replacing(inside, pi: pi))
        default: expr
        }
    }
}

extension MathLine {
    /// The line as one piece of text, to go in another.
    var asSymbol: Expr { .symbol(text.replacingOccurrences(of: "/", with: "∕")) }
}
