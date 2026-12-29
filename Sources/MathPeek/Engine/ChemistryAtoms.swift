import Foundation

/// What an atom is made of, from its atomic and mass numbers, and a molecular formula from the empirical one.
/// Like the rest of chemistry, every number told has to be used.
enum ChemistryAtoms {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 900 else { return nil }
        let small = input.lowercased()
        if small.contains("neutron") || small.contains("proton") || small.contains("electron") { return nucleus(input) }
        if small.contains("molecular formula"), small.contains("empirical formula") { return molecular(input) }
        return nil
    }

    // MARK: Protons, neutrons and electrons

    /// "An atom has atomic number 17 and mass number 35. How many neutrons does it have?"
    private static func nucleus(_ input: String) -> Problem? {
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9"]
        let text = String(input.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: #"(?i)\[ ?\d ?marks? ?\]|\(\d\)(?= |$)|^\s*(?:\(?[a-h]\)|\d{1,2}[.)])(?= )"#, with: " ", options: .regularExpression).map { raised[$0] ?? $0 })
        // Ions have lost or gained electrons, several atoms have several times as many, and isotopes are compared.
        guard !ScienceReading.has(#"\bions?\b|\bisotopes\b|\bmolecules?\b|\b\d+ atoms\b|\b(?:two|three|four|both|each|another|different) \w+|\bdecay|\bemit|\bbeta\b|\balpha\b|\bfission\b|\bpercent|%|[A-Z][a-z]?\d?[+⁺⁻]|\bcharge\b|\bexplain\b|\bdescribe\b|\bcompare\b|\bmore\b|\bfewer\b|\bshells?\b|\bstructure\b|\btotal\b"#, text) else { return nil }
        let asks = ScienceReading.matches(#"\b(?:how many|(?:calculate|work out|find|determine|state|give|write down|what is|what's|deduce) (?:the |its )?(?:number of|(?=mass number|atomic number|proton number))) ?(neutrons|protons|electrons|mass number|atomic number|proton number)\b([^.?]*)"#, text)
        guard asks.count == 1, !ScienceReading.has(#"\b(?:and|or) (?:the )?(?:number of )?(?:neutrons|protons|electrons|mass number)\b"#, asks[0][2]) else { return nil }
        let ask = asks[0][1].lowercased()
        var rest = text.replacingOccurrences(of: asks[0][0].components(separatedBy: asks[0][2]).first ?? asks[0][0], with: " ", options: .caseInsensitive)
        /// One number told by one of these ways of saying it, taken out of the words.
        func take(_ patterns: [String]) -> (value: Int?, isTold: Bool, isClear: Bool) {
            var found: [Int] = []
            for pattern in patterns {
                for match in ScienceReading.matches(pattern, rest) {
                    guard let value = match.dropFirst().first(where: { !$0.isEmpty }).flatMap({ Int($0) }) else { return (nil, true, false) }
                    found.append(value)
                    rest = rest.replacingOccurrences(of: match[0], with: " ")
                }
            }
            return (found.first, !found.isEmpty, Set(found).count <= 1)
        }
        let whole = take([#"\bmass number (?:of (?:the |an? |this )?[a-z]+ )?(?:is |of |= ?|: ?)?(\d{1,3})(?!\d|\.\d)"#, #"\b[A-Za-z]{3,}-(\d{1,3})(?!\d|\.\d)"#, #"(?<![\d.])(\d{1,3})(?-i:[A-Z][a-z]?)\b"#]), protons = take([#"\b(?:atomic|proton) number (?:of (?:the |an? |this )?[a-z]+ )?(?:is |of |= ?|: ?)?(\d{1,3})(?!\d|\.\d)"#, #"(?<![\d.])(\d{1,3}) protons\b"#])
        let neutrons = take([#"(?<![\d.])(\d{1,3}) neutrons\b"#]), electrons = take([#"(?<![\d.])(\d{1,3}) electrons\b"#])
        guard whole.isClear, protons.isClear, neutrons.isClear, electrons.isClear, !rest.contains(where: \.isNumber) else { return nil }
        func made(_ name: String, _ sum: String, _ value: Int, _ title: String, _ why: String) -> Problem? {
            guard value >= 0, let expr = Parser.expression(sum) else { return nil }
            var problem = Problem(kind: .worded(question: name, answers: [MathLine(.integer(value))]), text: "", usesDecimals: false)
            problem.lead = [Step(title, why, sum == String(value) ? [] : [MathLine(expr, .integer(value))])]
            return problem
        }
        // In an atom there are as many electrons as protons.
        if let e = electrons.value, let p = protons.value, e != p { return nil }
        let p = protons.value ?? electrons.value
        switch ask {
        case "neutrons":
            guard neutrons.value == nil, let m = whole.value, let p, m >= p, p > 0 else { return nil }
            return made("Number of neutrons", "\(m)-\(p)", m - p, "Take the protons from the mass number", "The mass number counts the protons and neutrons together, and the atomic number is the number of protons\(protons.value == nil ? ", the same as the electrons in an atom" : "").")
        case "protons", "atomic number", "proton number":
            if whole.isTold, neutrons.isTold, p == nil, let m = whole.value, let n = neutrons.value, m > n { return made(ask == "protons" ? "Number of protons" : "Atomic number", "\(m)-\(n)", m - n, "Take the neutrons from the mass number", "The mass number counts the protons and neutrons together.") }
            guard let p, !protons.isTold || ask == "protons" else { return nil }
            return made(ask == "protons" ? "Number of protons" : "Atomic number", "\(p)", p, "The atomic number is the number of protons", electrons.isTold ? "An atom has as many protons as electrons." : "So it's the number given.")
        case "electrons":
            if let p = protons.value, !electrons.isTold { return made("Number of electrons", "\(p)", p, "An atom has as many electrons as protons", "Its charges balance, so the number of electrons is the atomic number.") }
            guard p == nil, let m = whole.value, let n = neutrons.value, m > n else { return nil }
            return made("Number of electrons", "\(m)-\(n)", m - n, "Find the protons", "The mass number less the neutrons is the number of protons, and an atom has as many electrons.")
        case "mass number":
            guard whole.value == nil, let p, let n = neutrons.value else { return nil }
            return made("Mass number", "\(p)+\(n)", p + n, "Add the protons and neutrons", "The mass number counts them both.")
        default: return nil
        }
    }

    // MARK: Molecular formulas

    /// "A compound has empirical formula CH₂ and relative formula mass 56. Work out its molecular formula."
    private static func molecular(_ input: String) -> Problem? {
        var text = input.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "ᵣ", with: "r").replacingOccurrences(of: "M_r", with: "Mr").replacingOccurrences(of: "A_r", with: "Ar")
        guard ScienceReading.has(#"\b(?:work out|calculate|find|determine|deduce|what is|give) (?:the |its )?molecular formula\b"#, text), !ScienceReading.has(#"%|\bpercent|\bcontains?\b|\bexplain\b"#, text) else { return nil }
        func take(_ pattern: String) -> [String]? {
            let found = ScienceReading.matches(pattern, text)
            guard found.count == 1 else { return nil }
            text = text.replacingOccurrences(of: found[0][0], with: " ")
            return found[0]
        }
        guard let simple = take(#"\bempirical formula (?:of (?:a |the )?(?:compound|hydrocarbon|substance|molecule) )?(?:is |of |= ?)?((?-i:(?:[A-Z][a-z]?[₀-₉0-9]*){1,5}))(?![a-z])"#)?[1],
              let mass = take(#"\b(?:relative (?:formula|molecular) mass(?: ?\(Mr\))?|Mr|molar mass)(?: of (?:the |this )?(?:compound|hydrocarbon|substance|molecule))?(?: is| of| =)? ?(\d{1,4}(?:\.\d+)?)(?: ?g/mol)?(?![\d.]*\d)"#).flatMap({ Double($0[1]) }),
              let count = Chemistry.count(simple) else { return nil }
        var atoms: [String: Double] = [:]
        for found in ScienceReading.matches(#"(?<![A-Za-z])((?-i:[A-Z][a-z]?)) ?[=:] ?(\d{1,3}(?:\.\d+)?)(?![\d.]*\d)"#, text) { atoms[found[1]] = Double(found[2]); text = text.replacingOccurrences(of: found[0], with: " ") }
        text = text.replacingOccurrences(of: #"\[ ?\d ?marks? ?\]|\(\d\)|^\s*\d{1,2}[.)]?\s"#, with: " ", options: .regularExpression)
        guard !text.contains(where: \.isNumber) else { return nil }
        var one = 0.0
        for (element, number) in count { guard let atom = atoms[element] ?? (atoms.isEmpty ? Chemistry.table[element] : nil) else { return nil }; one += atom * Double(number) }
        let times = mass / one
        // Only a whole number of the empirical formula makes a molecule.
        guard times > 0.5, times < 40, abs(times - times.rounded()) < 0.005 else { return nil }
        let k = Int(times.rounded())
        let order = ScienceReading.matches(#"(?-i:([A-Z][a-z]?))"#, simple).map { $0[1] }
        guard Set(order).count == order.count, order.count == count.count else { return nil }
        let below = Array("₀₁₂₃₄₅₆₇₈₉")
        let formula = order.map { element in let n = (count[element] ?? 1) * k; return element + (n == 1 ? "" : String(String(n).compactMap { $0.wholeNumberValue.map { below[$0] } })) }.joined()
        var problem = Problem(kind: .worded(question: "Molecular formula", answers: [MathLine(.symbol(formula))]), text: "", usesDecimals: true)
        problem.lead = [Step("Find the mass of the empirical formula", "Add up the atomic masses in it: it comes to \(Science.shown(ScienceReading.tidy(one))).").hinted(nil, "Add up the atomic masses of all the atoms in it."),
                        Step("See how many times it goes in", k == 1 ? "It's the same as the relative formula mass, so the two formulas are the same." : "Multiply every number in the empirical formula by \(k).", [MathLine(.symbol("\(Science.shown(mass)) ÷ \(Science.shown(ScienceReading.tidy(one)))"), .integer(k))])
                            .hinted(nil, "Divide the relative formula mass by the mass of the empirical formula. Multiply every number in the formula by that.")]
        return problem
    }
}
