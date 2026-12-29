import Foundation

/// Chemistry's sums in words: relative formula masses, percentages by mass, moles, concentrations, titrations,
/// yields, atom economy, Rf values, rates, gas volumes, isotopes and reacting masses. As with the physics, every
/// number told has to be used, and which substance each belongs to has to be plain from the words or the equation.
enum Chemistry {
    private typealias Working = Science.Working
    private typealias Amount = ScienceReading.Amount

    static func problem(_ input: String) -> Problem? {
        guard input.count <= 900, input.range(of: #"(?i)\bmol|\bM[rᵣ]\b|\brelative\b|\byield\b|\batom economy\b|\bR ?[fF]\b|\brate\b|\bconcentration\b|\bisotope|\bpercentage\b|\bavogadro|\bgas\b|\bdm|\batoms?\b|\bdissolv|\bg of\b|\bbonds?\b|\bA[rᵣ]\b|→|⇌|->"#, options: .regularExpression) != nil else { return nil }
        let facts = Facts(input)
        let kinds: [(Facts) -> Problem?] = [isotopes, unknown, formulaMass, percentageByMass, bonds, bondsCounted, economy, empirical, elementMass, molar, amounts]
        for kind in kinds { if let problem = kind(facts) { return problem } }
        return nil
    }

    // MARK: What the question gives

    /// The facts chemistry questions put in brackets and equations, taken out of the words.
    private final class Facts {
        var atoms: [String: Double] = [:]
        /// Formula masses told, by formula. One told without a formula is under "".
        var masses: [String: Double] = [:]
        var avogadro: Double?
        /// The volume of a mole of gas, in dm³.
        var molarVolume: Double?
        var equation: (left: [(count: Int, formula: String)], right: [(count: Int, formula: String)])?
        /// The words with those gone.
        var text = ""
        var small: String { text.lowercased() }
        var original = ""
        /// Whether the relative atomic masses were told or come from the periodic table.
        var hasOwnAtoms = false

        init(_ input: String) {
            var text = input
            for (from, to) in [("−", "-"), ("–", "-"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("’", "'"), ("⟶", "→"), ("->", "→"), ("⇒", "→"), ("ᵣ", "r"), ("M_r", "Mr"), ("A_r", "Ar"), ("Mᵣ", "Mr"), ("·", "·")] { text = text.replacingOccurrences(of: from, with: to) }
            text = text.replacingOccurrences(of: #"(?<=[A-Za-z)])_\{?(\d+)\}?"#, with: "$1", options: .regularExpression)
            original = text
            // The equation.
            let side = #"(?:\d* ?(?:[A-Z][a-z]?[₀-₉0-9]*|\((?:[A-Z][a-z]?[₀-₉0-9]*)+\)[₀-₉0-9]*)+(?: ?\((?:s|l|g|aq)\))?(?: ?\+ ?)?)+"#
            // ("H = 1 N = 14" is a list of masses: one with an equals sign has something added in it.)
            if let range = text.range(of: "\(side) ?(?:→|⇌|(?<=[A-Za-z₀-₉0-9)]) = (?=\\d* ?[A-Z])) ?\(side)", options: .regularExpression), text[range].contains(where: { "→⇌+".contains($0) }) {
                let halves = text[range].replacingOccurrences(of: "⇌", with: "→").replacingOccurrences(of: " = ", with: "→").components(separatedBy: "→")
                func species(_ half: String) -> [(Int, String)]? {
                    var found: [(Int, String)] = []
                    for piece in half.replacingOccurrences(of: #" ?\((?:s|l|g|aq)\)"#, with: "", options: .regularExpression).components(separatedBy: "+") {
                        let piece = piece.trimmingCharacters(in: .whitespaces)
                        guard let parts = ScienceReading.matches(#"^(\d*) ?((?:[A-Z(]).*)$"#, piece).first, Chemistry.count(parts[2]) != nil else { return nil }
                        found.append((Int(parts[1]) ?? 1, Chemistry.neat(parts[2])))
                    }
                    return found.isEmpty ? nil : found
                }
                if halves.count == 2, let left = species(halves[0]), let right = species(halves[1]) {
                    equation = (left.map { (count: $0.0, formula: $0.1) }, right.map { (count: $0.0, formula: $0.1) })
                    text.replaceSubrange(range, with: " ")
                }
            }
            func take(_ pattern: String, _ use: ([String]) -> Bool) {
                guard let regex = Patterns.expression(pattern: pattern) else { return }
                for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                    guard let whole = Range(match.range, in: text) else { continue }
                    let groups = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
                    if use(groups) { text.replaceSubrange(whole, with: " ") }
                }
            }
            func number(_ text: String) -> Double? { Quantities.amount(text)?.value }
            take(#"(?i)(?:\bthe )?\bavogadro(?:'s)? (?:constant|number)(?: ?\(?N?_?A?\)?)?(?: ?=| is| of|:)? ?(6\.0\d* ?[×x] ?10(?:\^\{?\d\d\}?|²³))(?: ?(?:per mole?|mol(?:es)?(?:⁻¹|\^-1|\^\{-1\}|-1)|/ ?mol(?:e)?))?"#) { found in avogadro = number(found[1].replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")); return avogadro != nil }
            take(#"(?i)(?:\b(?:the )?(?:volume of )?(?:one|1|a) mol(?:e)? of (?:any |a |the )?gas(?:es)? (?:occupies|has a volume of|takes up|is|=|at (?:rtp|room temperature and pressure) (?:is|=|occupies|has a volume of))|\b(?:the )?(?:molar (?:gas )?volume|volume of (?:one|1|a) mole of (?:any )?gas)(?: of (?:a |any )?gas)?(?: at (?:rtp|room temperature and pressure))?(?: is| =)?) ?(2[24](?:\.\d)?(?: ?000)?) ?(dm³|dm\^?3|cm³|cm\^?3|litres)(?:/mol| per mole| mol⁻¹)?(?: at (?:rtp|r\.t\.p\.?|room temperature and pressure(?: ?\(rtp\))?))?"#) { found in
                guard let size = Double(found[1].replacingOccurrences(of: " ", with: "")) else { return false }
                molarVolume = found[2].lowercased().hasPrefix("cm") ? size / 1000 : size
                return true
            }
            // (At room temperature and pressure it's 24 dm³ for every gas.)
            if molarVolume == nil, text.range(of: #"(?i)\brtp\b|\br\.t\.p|\broom temperature and pressure\b"#, options: .regularExpression) != nil { molarVolume = 24 }
            // Formula masses: "Mr of CO₂ = 44", "Mr: CaCO₃ = 100, CaO = 56", "(Mr = 44)", "relative formula mass of NaOH is 40".
            let formula = #"((?:[A-Z][a-z]?[₀-₉0-9]*|\((?:[A-Z][a-z]?[₀-₉0-9]*)+\)[₀-₉0-9]*)+(?:·\d?H[₂2]O)?)"#
            let massWords = #"(?:[Tt]he )?(?:Mr|[Rr]elative (?:formula|molecular) mass(?:es)?(?: ?\(Mr\))?|[Ff]ormula mass|[Mm]olar mass)(?: values?)?"#
            take("\(massWords)[: ]* ?(?:of )?(?:[a-z]+ ){0,3}\\(?\(formula)\\)? ?(?:=|:|is) ?(\\d+(?:\\.\\d+)?)(?: ?g(?:/mol| mol⁻¹))?(?![\\d.]*\\d| ?[×+])") { found in
                guard Chemistry.count(found[1]) != nil, let size = Double(found[2]) else { return false }
                masses[Chemistry.neat(found[1])] = size
                return true
            }
            take("\\(?(?<![A-Za-z])\(massWords)(?: of (?:[a-z]+ ?){1,3})? ?(?:=|is|:) ?(\\d+(?:\\.\\d+)?)(?: ?g/mol)?(?![\\d.]*\\d| ?[×+])\\)?") { found in
                guard masses[""] == nil, let size = Double(found[1]) else { return false }
                masses[""] = size
                return true
            }
            // What's left of "X = number": an element's atomic mass, or another formula's mass.
            take("(?<![A-Za-z(])\(formula) ?(?:=|:) ?(\\d+(?:\\.\\d+)?)(?![\\d.]*\\d| ?[×+%])") { found in
                guard let count = Chemistry.count(found[1]), let size = Double(found[2]) else { return false }
                if count.count == 1, count.values.first == 1, let element = count.keys.first { atoms[element] = size } else { masses[Chemistry.neat(found[1])] = size }
                return true
            }
            take("\\(\(formula) ?(?:=|:) ?(\\d+(?:\\.\\d+)?)(?![\\d.]*\\d| ?[×+%])") { found in
                guard let count = Chemistry.count(found[1]), let size = Double(found[2]) else { return false }
                if count.count == 1, count.values.first == 1, let element = count.keys.first { atoms[element] = size } else { masses[Chemistry.neat(found[1])] = size }
                return true
            }
            hasOwnAtoms = !atoms.isEmpty
            text = text.replacingOccurrences(of: #"\(?\b(?:[Rr]elative atomic mass(?:es)?(?: ?\(Ar\))?|Ar(?: values?)?|Mr(?: values?)?|[Rr]elative formula mass(?:es)?(?: ?\(Mr\))?)(?: of(?: the elements)?)?[: ,;)]*(?=\s*(?:$|\n|[.)]))"#, with: " ", options: .regularExpression)
            text = text.replacingOccurrences(of: #"\([\s,;:]*(?:and)?[\s,;:]*\)|(?<=\s)[,;](?=\s|$)|[(](?=\s*$)"#, with: " ", options: .regularExpression)
            self.text = text
        }

        /// The formula mass of a substance: told, or added up from its atoms.
        func mass(of formula: String) -> (value: Double, working: String?)? {
            if let told = masses[formula] { return (told, nil) }
            guard let count = Chemistry.count(formula) else { return nil }
            var total = 0.0, parts: [String] = []
            for (element, number) in count.sorted(by: { $0.key < $1.key }) {
                guard let atom = atoms[element] ?? (hasOwnAtoms ? nil : Chemistry.table[element]) else { return nil }
                total += atom * Double(number)
                parts.append(number == 1 ? Science.shown(atom) : "(\(number) × \(Science.shown(atom)))")
            }
            return (ScienceReading.tidy(total), parts.joined(separator: " + "))
        }
    }

    // MARK: Formulas

    /// The relative atomic masses a GCSE periodic table gives.
    static let table: [String: Double] = ["H": 1, "He": 4, "Li": 7, "Be": 9, "B": 11, "C": 12, "N": 14, "O": 16, "F": 19, "Ne": 20, "Na": 23, "Mg": 24, "Al": 27, "Si": 28, "P": 31, "S": 32, "Cl": 35.5, "Ar": 40, "K": 39, "Ca": 40,
                                                      "Ti": 48, "Cr": 52, "Mn": 55, "Fe": 56, "Co": 59, "Ni": 59, "Cu": 63.5, "Zn": 65, "Br": 80, "Ag": 108, "I": 127, "Ba": 137, "Au": 197, "Pb": 207]
    private static let elements: [String: String] = ["hydrogen": "H", "helium": "He", "lithium": "Li", "carbon": "C", "nitrogen": "N", "oxygen": "O", "fluorine": "F", "sodium": "Na", "magnesium": "Mg", "aluminium": "Al", "silicon": "Si", "phosphorus": "P", "sulfur": "S", "sulphur": "S",
                                                     "chlorine": "Cl", "potassium": "K", "calcium": "Ca", "titanium": "Ti", "chromium": "Cr", "manganese": "Mn", "iron": "Fe", "cobalt": "Co", "nickel": "Ni", "copper": "Cu", "zinc": "Zn", "bromine": "Br", "silver": "Ag", "iodine": "I", "barium": "Ba", "gold": "Au", "lead": "Pb", "tin": "Sn"]
    private static let compounds: [String: String] = [
        "water": "H2O", "steam": "H2O", "carbon dioxide": "CO2", "carbon monoxide": "CO", "methane": "CH4", "ethane": "C2H6", "propane": "C3H8", "butane": "C4H10", "ethene": "C2H4", "ethanol": "C2H5OH", "glucose": "C6H12O6", "ammonia": "NH3", "hydrogen chloride": "HCl", "hydrochloric acid": "HCl",
        "sulfuric acid": "H2SO4", "sulphuric acid": "H2SO4", "nitric acid": "HNO3", "ethanoic acid": "CH3COOH", "sodium hydroxide": "NaOH", "potassium hydroxide": "KOH", "calcium hydroxide": "Ca(OH)2", "magnesium hydroxide": "Mg(OH)2", "sodium chloride": "NaCl", "potassium chloride": "KCl",
        "calcium carbonate": "CaCO3", "sodium carbonate": "Na2CO3", "magnesium carbonate": "MgCO3", "copper carbonate": "CuCO3", "zinc carbonate": "ZnCO3", "calcium oxide": "CaO", "magnesium oxide": "MgO", "copper oxide": "CuO", "zinc oxide": "ZnO", "aluminium oxide": "Al2O3", "iron oxide": "Fe2O3", "iron(iii) oxide": "Fe2O3",
        "copper(ii) oxide": "CuO", "calcium chloride": "CaCl2", "magnesium chloride": "MgCl2", "zinc chloride": "ZnCl2", "aluminium chloride": "AlCl3", "copper sulfate": "CuSO4", "magnesium sulfate": "MgSO4", "zinc sulfate": "ZnSO4", "sodium sulfate": "Na2SO4", "ammonium nitrate": "NH4NO3", "ammonium sulfate": "(NH4)2SO4",
        "sulfur dioxide": "SO2", "sulfur trioxide": "SO3", "nitrogen dioxide": "NO2", "hydrogen": "H2", "oxygen": "O2", "nitrogen": "N2", "chlorine": "Cl2", "bromine": "Br2", "iodine": "I2", "fluorine": "F2",
    ]

    /// CaCO3, with its numbers on the line.
    fileprivate static func neat(_ formula: String) -> String {
        let small: [Character: Character] = ["₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7", "₈": "8", "₉": "9"]
        return String(formula.map { small[$0] ?? $0 }).trimmingCharacters(in: .whitespaces)
    }

    /// CaCO₃, with them small again.
    private static func pretty(_ formula: String) -> String {
        let small: [Character: Character] = ["0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉"]
        return String(formula.map { small[$0] ?? $0 })
    }

    private static let symbols: Set<String> = Set(table.keys).union(["Sc", "V", "Ga", "Ge", "As", "Se", "Kr", "Rb", "Sr", "Y", "Zr", "Nb", "Mo", "Ru", "Rh", "Pd", "Cd", "In", "Sn", "Sb", "Te", "Xe", "Cs", "W", "Pt", "Hg", "Bi", "U", "Ra", "Rn", "La", "Ce"])

    /// How many of each atom a formula has. Nil if it isn't one.
    static func count(_ formula: String) -> [String: Int]? {
        let text = Array(neat(formula))
        guard !text.isEmpty else { return nil }
        var index = 0
        func number() -> Int { var digits = ""; while index < text.count, text[index].isASCII, text[index].isNumber { digits.append(text[index]); index += 1 }; return Int(digits) ?? 1 }
        func group(_ isInside: Bool) -> [String: Int]? {
            var total: [String: Int] = [:]
            while index < text.count {
                if text[index] == "(" {
                    index += 1
                    guard let inside = group(true) else { return nil }
                    let times = number()
                    for (element, count) in inside { total[element, default: 0] += count * times }
                } else if text[index] == ")" {
                    guard isInside else { return nil }
                    index += 1
                    return total
                } else if "·.".contains(text[index]) {
                    // Water of crystallisation: ·5H₂O.
                    index += 1
                    let times = number()
                    guard let rest = group(isInside) else { return nil }
                    for (element, count) in rest { total[element, default: 0] += count * times }
                    return total
                } else {
                    guard text[index].isUppercase else { return nil }
                    var symbol = String(text[index])
                    index += 1
                    if index < text.count, text[index].isLowercase { symbol.append(text[index]); index += 1 }
                    guard symbols.contains(symbol) else { return nil }
                    total[symbol, default: 0] += number()
                }
            }
            return isInside ? nil : total
        }
        guard let result = group(false), !result.isEmpty else { return nil }
        return result
    }

    /// The formulas written in some words: "H₂SO₄" in "sulfuric acid, H₂SO₄".
    private static func formulas(in text: String) -> [String] {
        guard let regex = Patterns.expression(pattern: #"(?<![A-Za-z₀-₉0-9])(?:[A-Z][a-z]?[₀-₉0-9]*|\((?:[A-Z][a-z]?[₀-₉0-9]*)+\)[₀-₉0-9]*)+(?:[·.]\d?H[₂2]O)?(?![a-z])"#) else { return [] }
        var found: [String] = []
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let formula = neat(String(text[range]))
            // (A lone capital, or a word like "In" or "No", isn't a substance.)
            guard let count = count(formula), count.values.reduce(0, +) > 1 || formula.count == 2 && !["In", "As", "He", "No", "At", "Be", "I"].contains(formula) else { continue }
            if ["Rf", "Mr", "Ar", "OCR", "HCF"].contains(formula) { continue }
            if !found.contains(formula) { found.append(formula) }
        }
        return found
    }

    /// The substance some words are about, as a formula: by formula, or by its name.
    private static func substance(_ words: String, _ facts: Facts) -> String? {
        let written = formulas(in: words)
        if written.count == 1 { return written[0] }
        guard written.isEmpty else { return nil }
        let small = words.lowercased()
        let known = facts.equation.map { Set(($0.left + $0.right).map(\.formula)) }
        // Longest names first. An element is the one in the equation: Mg, but O₂.
        for (name, formula) in compounds.sorted(by: { $0.key.count > $1.key.count }) where ScienceReading.has("\\b\(NSRegularExpression.escapedPattern(for: name))\\b", small) {
            if let known, known.contains(formula) { return formula }
            if let element = elements[name] { if known?.contains(element) == true { return element }; continue }
            if known == nil { return formula }
        }
        for (name, symbol) in elements where ScienceReading.has("\\b\(name)\\b", small) && !ScienceReading.has("\\b\(name) (?:\\w+ide|\\w+ate|hydroxide)\\b", small) {
            if let known { if known.contains(symbol) { return symbol }; if known.contains(symbol + "2") { return symbol + "2" }; continue }
            return ["H", "O", "N", "Cl", "F", "Br", "I"].contains(symbol) ? nil : symbol
        }
        return nil
    }

    // MARK: Finishing

    private static func answer(_ working: Working, _ name: String, _ facts: Facts, wanted: Measure? = nil, form: String? = nil) -> Problem? {
        Science.finished(working, name: name, form: form ?? facts.small, wanted: wanted, small: facts.small)
    }

    private static func stops(_ facts: Facts) -> Bool {
        ScienceReading.has(#"\bshow that\b|\bprove\b|\bexplain\b|\bdescribe\b|\bsuggest\b|\bbalance\b|(?<![a-z0-9%), ] )\bwhich\b|\bwhich (?!is|was|are|were|has|had|contain|react|give|make|made)|\bgraph\b|\blimiting\b|\bexcess\b(?! )|\bimpur|\bpurity\b|\bempirical\b"#, facts.original.lowercased())
    }

    /// The words after "Calculate", if there's one such ask.
    private static func ask(_ text: String) -> String? {
        let asks = ScienceReading.matches(#"\b(?:calculate|work out|find|determine|what is|what's|what (?=mass|volume|percentage)|how (?=many|much))\s*([^?\n]*?)(?=\.(?:\s|$)|[?\n]|$)"#, text)
        return asks.count == 1 ? asks[0][1] : nil
    }

    // MARK: Relative masses

    /// "Calculate the relative formula mass of CaCO₃. Ar: Ca = 40, C = 12, O = 16"
    private static func formulaMass(_ facts: Facts) -> Problem? {
        guard !stops(facts), let ask = ask(facts.original), ScienceReading.has(#"^(?:the )?(?:value of (?:the )?)?(?:relative (?:formula|molecular) mass|formula mass|Mr\b|molar mass)"#, ask) else { return nil }
        // "Two molecules of water" are more than its formula mass.
        guard !ScienceReading.has(#"\b(?:two|three|four|five|six|\d+) (?:molecules?|moles?|atoms?|formula units?|units?)\b|\btotal\b"#, ask) else { return nil }
        let inAsk = formulas(in: ask.replacingOccurrences(of: "Mr", with: "")), all = formulas(in: facts.text.replacingOccurrences(of: "Mr", with: ""))
        guard let formula = inAsk.count == 1 ? inAsk[0] : inAsk.isEmpty && all.count == 1 ? all[0] : substance(ask, facts), facts.masses.isEmpty, let found = facts.mass(of: formula), let sum = found.working, let count = count(formula) else { return nil }
        // Any other number left in the words means there's more to it.
        guard facts.text.replacingOccurrences(of: #"[·.]\d+(?=H[₂2]O)|[A-Z)][a-z]?[₀-₉0-9]+"#, with: "", options: .regularExpression).filter(\.isNumber).isEmpty || ScienceReading.read(facts.text)?.amounts.isEmpty != false else { return nil }
        let atoms = count.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: ", ")
        let working = Working(formula: "Mr = the atomic masses added together", why: "\(pretty(formula)) has \(atoms). Use", sum: sum.replacingOccurrences(of: "×", with: "*"), unit: nil, isSettled: true, title: "Add up the atomic masses",
                              how: "Count the atoms of each element in \(pretty(formula)), multiply by each one's atomic mass, then add them all up.")
        return answer(working, "Mr of \(pretty(formula))", facts)
    }

    /// "The Mr of X₂O₃ is 160. Calculate the relative atomic mass of X."
    private static func unknown(_ facts: Facts) -> Problem? {
        guard !stops(facts), facts.equation == nil, let found = ScienceReading.matches(#"\b(?:relative atomic mass|Ar|A_r|atomic mass)(?: \(Ar\))? of (?:the )?(?:element |metal )?([A-Z])\b"#, facts.original).last, !["H", "C", "N", "O", "F", "P", "S", "K", "I", "B"].contains(found[1]), let ask = ask(facts.original), ask.contains(found[1]) else { return nil }
        let all = Set(formulas(in: facts.original)).filter { count($0)?[found[1]] != nil && (count($0)?.count ?? 0) > 1 }
        guard all.count == 1, let formula = all.first, let inside = count(formula), let whole = facts.masses[formula] ?? (facts.masses.count == 1 ? facts.masses[""] : nil), let number = inside[found[1]] else { return nil }
        var parts: [String] = [], words: [String] = []
        for (element, count) in inside.sorted(by: { $0.key < $1.key }) where element != found[1] {
            guard let atom = facts.atoms[element] ?? (facts.hasOwnAtoms ? nil : table[element]) else { return nil }
            parts.append(count == 1 ? Science.typed(atom) : "\(count)*\(Science.typed(atom))"); words.append("\(count) \(element)")
        }
        let rest = parts.count == 1 && !parts[0].contains("*") ? parts[0] : parts.joined(separator: "-")
        guard let left = Parser.expression("\(Science.typed(whole))-\(rest)"), let size = left.evaluate(), size > 0 else { return nil }
        guard ScienceReading.read(facts.text)?.amounts.isEmpty != false else { return nil }
        let step = Step("Take away the other atoms", "\(pretty(formula)) has \(words.joined(separator: " and ")) as well as \(number) \(found[1]).", [MathLine(left, Science.plain(ScienceReading.tidy(size)))])
        if number == 1 { return answer(Working(formula: "Ar of \(found[1]) = Mr − the other atoms", why: "\(pretty(formula)) has \(words.joined(separator: " and ")) as well as one \(found[1]). Use", sum: "\(Science.typed(whole))-\(rest)", unit: nil, isSettled: true), "Relative atomic mass", facts) }
        return answer(Working(formula: "Ar of \(found[1]) = what's left ÷ \(number)", why: "That's \(number) atoms of \(found[1]). Use", sum: "\(Science.typed(ScienceReading.tidy(size)))/\(number)", unit: nil, before: [step], isSettled: true), "Relative atomic mass", facts)
    }

    /// "Calculate the percentage by mass of nitrogen in NH₄NO₃."
    private static func percentageByMass(_ facts: Facts) -> Problem? {
        guard !stops(facts), let found = ScienceReading.matches(#"\bpercentage(?: \(?%\)?)? (?:by mass |composition by mass |mass )?of ([a-z]+|[A-Z][a-z]?)(?: by mass)? (?:in|present in) ([^.?\n]+)"#, facts.text).first,
              let element = elements[found[1].lowercased()] ?? (count(found[1])?.count == 1 && found[1].count <= 2 ? found[1] : nil) else { return nil }
        let inside = found[2]
        guard let formula = formulas(in: inside).first ?? substance(inside, facts) ?? { let all = formulas(in: facts.text); return all.count == 1 ? all[0] : nil }(),
              let number = count(formula)?[element], let whole = facts.mass(of: formula), let atom = facts.atoms[element] ?? (facts.hasOwnAtoms ? nil : table[element]) else { return nil }
        guard ScienceReading.read(facts.text)?.amounts.isEmpty != false else { return nil }
        var before: [Step] = []
        if let sum = whole.working, let expr = Parser.expression(sum.replacingOccurrences(of: "×", with: "*")) { before.append(Step("Find the relative formula mass", "Add the atomic masses of everything in \(pretty(formula)).", [MathLine(expr, Science.plain(whole.value))])) }
        let working = Working(formula: "percentage by mass = mass of \(element) ÷ Mr × 100%", why: "\(pretty(formula)) has \(number) \(element) atom\(number == 1 ? "" : "s"). Use", sum: (number == 1 ? Science.typed(atom) : "\(number)*\(Science.typed(atom))") + "/\(Science.typed(whole.value))*100", unit: nil, before: before, isSettled: true, sign: "%")
        return answer(working, "Percentage by mass of \(element)", facts)
    }

    /// "Chlorine is 75% ³⁵Cl and 25% ³⁷Cl", "20% boron-10 and 80% boron-11".
    private static func isotopes(_ facts: Facts) -> Problem? {
        guard let ask = ask(facts.original), ScienceReading.has(#"^(?:the )?(?:value of (?:the )?)?(?:relative atomic mass|Ar\b)"#, ask) else { return nil }
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9"]
        let text = facts.original.replacingOccurrences(of: #"\^\{?(\d+)\}?(?=\d*[A-Z])"#, with: "$1", options: .regularExpression)
        let plain = String(text.map { raised[$0] ?? $0 })
        let isotope = #"(?:[A-Za-z]+-(\d{1,3})|(?<![\d.])(\d{1,3}) ?[A-Z][a-z]?\b)"#
        let share = #"(?<![\d.])(\d{1,2}(?:\.\d+)?) ?%"#
        var pairs: [(mass: Double, share: Double)] = []
        for found in ScienceReading.matches("\(share)(?: of)?(?: (?:the|its|is|are|atoms|exists|as|abundant))*(?: of)? \(isotope)", plain) { if let a = Double(found[1]), let m = Double(found[2].isEmpty ? found[3] : found[2]) { pairs.append((m, a)) } }
        if pairs.isEmpty { for found in ScienceReading.matches("\(isotope)[^%\\d]{0,40}?\(share)", plain) { if let m = Double(found[1].isEmpty ? found[2] : found[1]), let a = Double(found[3]) { pairs.append((m, a)) } } }
        // "75% of chlorine atoms have a mass number of 35"
        if pairs.isEmpty { for found in ScienceReading.matches("\(share)[^%.;]{0,60}?\\bmass(?: number)?(?: of)? (\\d{1,3})(?![\\d.]*\\d)", plain) { if let a = Double(found[1]), let m = Double(found[2]) { pairs.append((m, a)) } } }
        // Every isotope is there when they make 100% between them, and nothing else has a percentage.
        guard (2...5).contains(pairs.count), abs(pairs.map(\.share).reduce(0, +) - 100) < 0.11, plain.filter({ $0 == "%" }).count == pairs.count, Set(pairs.map(\.mass)).count == pairs.count else { return nil }
        let sum = "(" + pairs.map { "\(Science.typed($0.mass))*\(Science.typed($0.share))" }.joined(separator: "+") + ")/100"
        return answer(Working(formula: "Ar = (mass number × percentage, for each isotope, added together) ÷ 100", why: "Use", sum: sum, unit: nil, isSettled: true), "Relative atomic mass", facts, form: facts.original.lowercased())
    }

    /// (Which way it comes out is what's being asked.)
    private static let energyChange = "Use energy change = energy to break bonds − energy given out making bonds. Keep the sign."

    /// Energy taken in to break bonds, less the energy given out making them.
    private static func bonds(_ facts: Facts) -> Problem? {
        guard let ask = ask(facts.text), ScienceReading.has(#"^(?:the )?(?:overall |total )?energy change\b"#, ask), !stops(facts) else { return nil }
        func energy(_ words: String) -> Double? {
            let found = ScienceReading.matches("\\b(?:\(words))\\b([^.\\n]*?) ?(\\d+(?:\\.\\d+)?) ?kJ(?:/mol| mol⁻¹)?(?=[.\\s,;)]|$)", facts.text)
            guard found.count == 1 else { return nil }
            // One number by itself, or what a sum comes to.
            guard found[0][1].filter(\.isNumber).isEmpty || found[0][1].trimmingCharacters(in: .whitespaces).hasSuffix("=") else { return nil }
            return Double(found[0][2])
        }
        guard let broken = energy(#"bonds? broken|break(?:ing)?(?: the| all the)? bonds|broken"#), let made = energy(#"bonds? (?:made|formed)|(?:making|forming)(?: the| all the)? bonds|made|formed"#),
              ScienceReading.matches(#"\d ?kJ"#, facts.text).count == 2 else { return nil }
        let working = Working(formula: "energy change = energy to break bonds − energy given out making bonds", why: broken < made ? "More is given out than taken in, so it comes out negative: the reaction is exothermic. Use" : "More is taken in than given out: the reaction is endothermic. Use", sum: "\(Science.typed(broken))-\(Science.typed(made))", unit: facts.text.contains("mol") ? Science.Question.measure("kJ/mol") : Measure("kJ"), isSettled: true, how: energyChange)
        return answer(working, "Energy change", facts)
    }

    /// "Calculate the atom economy for making calcium oxide."
    private static func economy(_ facts: Facts) -> Problem? {
        guard let ask = ask(facts.text), ScienceReading.has(#"\batom economy\b"#, ask), let equation = facts.equation, !stops(facts), ScienceReading.read(facts.text)?.amounts.isEmpty != false else { return nil }
        let words = ScienceReading.matches(#"atom economy(.*)$"#, ask).first?[1] ?? ""
        var product = substance(words, facts)
        // The product named outside the question itself, as the one that's wanted.
        if product == nil || !equation.right.contains(where: { $0.formula == product }) {
            guard let named = ScienceReading.matches(#"\b(?:desired|useful|wanted) product is ([^.\n]+)"#, facts.text).first else { return nil }
            product = substance(named[1], facts)
        }
        guard let product, let made = equation.right.first(where: { $0.formula == product }), let mass = facts.mass(of: product) else { return nil }
        var total = 0.0, parts: [String] = []
        for each in equation.left {
            guard let size = facts.mass(of: each.formula) else { return nil }
            total += size.value * Double(each.count)
            parts.append(each.count == 1 ? Science.shown(size.value) : "\(each.count) × \(Science.shown(size.value))")
        }
        let top = made.count == 1 ? Science.typed(mass.value) : "\(made.count)*\(Science.typed(mass.value))"
        let working = Working(formula: "atom economy = Mr of the wanted product ÷ total Mr of the reactants × 100%", why: "Use", sum: "\(top)/\(Science.typed(ScienceReading.tidy(total)))*100", unit: nil,
                              before: equation.left.count == 1 && equation.left[0].count == 1 ? [] : [Step("Add up the reactants", "Add the Mr of everything on the left: " + equation.left.map { "\($0.count == 1 ? "" : "\($0.count) ")\(pretty($0.formula))" }.joined(separator: " and ") + ".", [MathLine(.symbol(parts.joined(separator: " + ")), Science.plain(total))])], isSettled: true, sign: "%")
        return answer(working, "Atom economy", facts)
    }

    /// The bonds in the small molecules whose shape every course uses.
    private static let bondsIn: [String: [String: Int]] = ["H2": ["H-H": 1], "Cl2": ["Cl-Cl": 1], "Br2": ["Br-Br": 1], "F2": ["F-F": 1], "I2": ["I-I": 1], "O2": ["O-O": 1], "N2": ["N-N": 1], "HCl": ["Cl-H": 1], "HBr": ["Br-H": 1], "HF": ["F-H": 1], "HI": ["H-I": 1],
                                                           "H2O": ["H-O": 2], "NH3": ["H-N": 3], "CH4": ["C-H": 4], "CO2": ["C-O": 2], "CCl4": ["C-Cl": 4]]

    /// "H₂ + Cl₂ → 2HCl. Bond energies: H–H = 436, Cl–Cl = 242, H–Cl = 431": the bonds counted from the equation.
    private static func bondsCounted(_ facts: Facts) -> Problem? {
        guard let equation = facts.equation, facts.original.range(of: #"(?i)\bbond"#, options: .regularExpression) != nil, let ask = ask(facts.original), ScienceReading.has(#"^(?:the )?(?:overall |total )?energy change\b"#, ask), !stops(facts) else { return nil }
        var told: [String: Double] = [:]
        guard let regex = Patterns.expression(pattern: #"(?<![A-Za-z])([A-Z][a-z]?) ?[-=≡] ?([A-Z][a-z]?)(?![A-Za-z₀-₉]) ?(?:bond(?: energy)?)? ?(?:=|:|is)? ?(\d{2,4}(?:\.\d+)?)(?![\d.]*\d)"#) else { return nil }
        let text = facts.original
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            let group = (1...3).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
            let name = [group[0], group[1]].sorted().joined(separator: "-")
            guard told[name] == nil, let size = Double(group[2]) else { return nil }
            told[name] = size
        }
        var used = Set<String>()
        func side(_ species: [(count: Int, formula: String)]) -> (sum: String, text: String)? {
            var parts: [String] = []
            for each in species {
                guard let bonds = bondsIn[each.formula] else { return nil }
                for (bond, number) in bonds.sorted(by: { $0.key < $1.key }) {
                    guard let size = told[bond] else { return nil }
                    used.insert(bond)
                    parts.append(number * each.count == 1 ? Science.typed(size) : "\(number * each.count)*\(Science.typed(size))")
                }
            }
            return (parts.joined(separator: "+"), parts.joined(separator: " + ").replacingOccurrences(of: "*", with: " × "))
        }
        guard told.count >= 2, let left = side(equation.left), let right = side(equation.right), used == Set(told.keys), let broken = Parser.expression(left.sum)?.evaluate(), let made = Parser.expression(right.sum)?.evaluate() else { return nil }
        let working = Working(formula: "energy change = energy to break bonds − energy given out making bonds", why: broken < made ? "More is given out than taken in, so it comes out negative: the reaction is exothermic. Use" : "More is taken in than given out: the reaction is endothermic. Use",
                              sum: "\(Science.typed(broken))-\(Science.typed(made))", unit: Science.Question.measure("kJ/mol"),
                              before: [Step("Find the energy to break the bonds", "Count the bonds on the left of the equation, and add up their energies.", [MathLine(.symbol(left.text), Science.plain(broken), suffix: "kJ/mol")]),
                                       Step("Find the energy given out making bonds", "Count the bonds on the right of the equation, and add up their energies.", [MathLine(.symbol(right.text), Science.plain(made), suffix: "kJ/mol")])], isSettled: true, how: energyChange)
        return answer(working, "Energy change", facts)
    }

    /// "A compound contains 2.4 g of carbon and 0.8 g of hydrogen. Work out its empirical formula."
    private static func empirical(_ facts: Facts) -> Problem? {
        let small = facts.original.lowercased()
        guard ScienceReading.has(#"\bempirical formula\b"#, small), !ScienceReading.has(#"\bmolecular formula\b|\bexplain\b|\bshow that\b|\bhydrated\b|\bwater\b|\bcrucible\b"#, small) else { return nil }
        let text = facts.text.replacingOccurrences(of: #"[A-Z][a-z]?[₀-₉]+"#, with: "", options: .regularExpression)
        var amounts: [(element: String, size: Double)] = [], sign = ""
        for found in ScienceReading.matches(#"(?<![\d.])(\d+(?:\.\d+)?) ?(g|%) (?:by mass )?(?:is |of |by mass of )?([a-z]+)\b(?! \w+(?:ide|ate)\b)"#, text) {
            guard let element = elements[found[3].lowercased()], let size = Double(found[1]), size > 0, !amounts.contains(where: { $0.element == element }), sign.isEmpty || sign == found[2] else { return nil }
            amounts.append((element, size)); sign = found[2]
        }
        // Every number has to be one of them, and percentages have to make up the whole.
        guard (2...4).contains(amounts.count), ScienceReading.matches(#"\d+(?:\.\d+)?"#, text).count == amounts.count, sign != "%" || abs(amounts.map(\.size).reduce(0, +) - 100) < 0.6 else { return nil }
        var moles: [Double] = [], lines: [String] = []
        for each in amounts {
            guard let atom = facts.atoms[each.element] ?? (facts.hasOwnAtoms ? nil : table[each.element]) else { return nil }
            moles.append(each.size / atom)
            lines.append("\(each.element): \(Science.shown(each.size)) ÷ \(Science.shown(atom)) = \(Science.shown(Science.rounded(each.size / atom, 3) ?? 0)).")
        }
        guard let least = moles.min(), least > 0 else { return nil }
        let ratio = moles.map { $0 / least }
        guard let times = (1...4).first(where: { k in ratio.allSatisfy { abs($0 * Double(k) - ($0 * Double(k)).rounded()) < 0.04 * Double(min(k, 2)) } }) else { return nil }
        let counts = ratio.map { Int(($0 * Double(times)).rounded()) }
        guard counts.allSatisfy({ $0 <= 12 }) else { return nil }
        // Carbon then hydrogen first, oxygen and the halogens last, and the rest as they come.
        let first = ["C": 0, "H": 1], last = ["S": 7, "N": 6, "O": 8, "F": 9, "Cl": 9, "Br": 9, "I": 9], hasCarbon = amounts.contains { $0.element == "C" }
        let order = amounts.indices.sorted { a, b in
            func rank(_ place: Int) -> Int { let e = amounts[place].element; return e == "H" && !hasCarbon ? 2 : first[e] ?? last[e] ?? 3 }
            return rank(a) == rank(b) ? a < b : rank(a) < rank(b)
        }
        let formula = pretty(order.map { amounts[$0].element + (counts[$0] == 1 ? "" : String(counts[$0])) }.joined())
        var problem = Problem(kind: .worded(question: "Empirical formula", answers: [MathLine(.symbol(formula))]), text: "", usesDecimals: true)
        problem.lead = [Step("Find the moles of each", (sign == "%" ? "Take 100 g of it, so each percentage is a mass. " : "") + "Divide each mass by its relative atomic mass. " + lines.joined(separator: " ")).hinted(nil, (sign == "%" ? "Take 100 g of it, so each percentage is a mass. " : "") + "Divide each mass by its relative atomic mass."),
                        Step("Divide by the smallest", "The ratio is " + ratio.map { Science.shown(Science.rounded($0, 3) ?? 0) }.joined(separator: " : ") + (times == 1 ? "." : ", which is " + counts.map(String.init).joined(separator: " : ") + " in whole numbers."), [MathLine(.symbol(amounts.map(\.element).joined(separator: " : ")), .symbol(counts.map(String.init).joined(separator: " : ")))])
                            .hinted(nil, "Divide every number of moles by the smallest one. If one isn't whole, multiply them all until they are.")]
        return problem
    }

    /// "Calculate the mass of copper in 50 g of copper sulfate, CuSO₄."
    private static func elementMass(_ facts: Facts) -> Problem? {
        guard !stops(facts), facts.equation == nil, let ask = ask(facts.text), let found = ScienceReading.matches(#"^(?:the )?mass of ([a-z]+) (?:(?:contained|present|found) )?in (?:a )?(\d+(?:\.\d+)?) ?(g|kg|tonnes?|mg)(?: sample)? of ([^?\n]+)$"#, ask).first,
              let element = elements[found[1].lowercased()], let size = Double(found[2]), let unit = Measure.read(Array(found[3]), at: 0)?.measure,
              let formula = { let all = formulas(in: found[4]); return all.count == 1 ? all[0] : all.isEmpty ? substance(found[4], facts) : nil }(), let number = count(formula)?[element], (count(formula)?.count ?? 0) > 1,
              let whole = facts.mass(of: formula), let atom = facts.atoms[element] ?? (facts.hasOwnAtoms ? nil : table[element]), ScienceReading.read(facts.text)?.amounts.count == 1 else { return nil }
        var before: [Step] = []
        if let sum = whole.working, let expr = Parser.expression(sum.replacingOccurrences(of: "×", with: "*")) { before.append(Step("Find the relative formula mass", "Add the atomic masses of everything in \(pretty(formula)).", [MathLine(expr, Science.plain(whole.value))])) }
        let part = number == 1 ? Science.typed(atom) : "\(number)*\(Science.typed(atom))"
        return answer(Working(formula: "mass of \(element) = its share of the Mr × mass of \(pretty(formula))", why: "\(pretty(formula)) has \(number) \(element) atom\(number == 1 ? "" : "s"). Use", sum: "\(part)/\(Science.typed(whole.value))*\(Science.typed(size))", unit: unit, before: before), "Mass of \(found[1].lowercased())", facts)
    }

    // MARK: Moles, concentrations, yields and rates

    private static func amounts(_ facts: Facts) -> Problem? {
        guard !stops(facts), let reading = ScienceReading.read(facts.text), let target = reading.target ?? own(reading.ask) else { return nil }
        let question = Science.Question(reading, target.name, target.which)
        guard let working = yield(question) ?? chromatography(question) ?? titration(question, facts) ?? diluted(question) ?? reacting(question, facts) ?? rate(question) ?? moles(question, facts) ?? share(question) else { return nil }
        return Science.finished(working, name: name(target.name), form: reading.form, wanted: reading.wanted, small: reading.small)
    }

    private static func name(_ target: String) -> String { ["percentage": "Percentage yield", "Rf": "Rf value", "particles": "Number of particles"][target] ?? target }

    /// The asks only chemistry has.
    private static func own(_ ask: String) -> (name: String, which: String)? {
        if ScienceReading.has(#"^(?:the )?(?:percentage|%) yield\b"#, ask) { return ("yield", "") }
        if ScienceReading.has(#"^(?:the )?(?:(?:value of )?(?:the )?rf\b|r ?f value)"#, ask) { return ("Rf", "") }
        if ScienceReading.has(#"^(?:the )?percentage error\b"#, ask) { return ("error", "") }
        if ScienceReading.has(#"^(?:the )?percentage\b"#, ask) { return ("percentage", "") }
        if ScienceReading.has(#"^(?:the )?(?:actual|theoretical) (?:yield|mass)\b"#, ask) { return ("mass", "") }
        return nil
    }

    private static func yield(_ q: Science.Question) -> Working? {
        guard q.has(#"\byield\b|\btheoretical\b|\bmaximum\b"#), q.isPlain(but: #"\bpercentage\b|\btotal\b"#) else { return nil }
        let most = #"\btheoretical\b|\bmaximum\b|\bexpected\b|\bpredicted\b|\bpossible\b|\bshould (?:have )?(?:make|made|be|been)\b"#, got = #"\bactual\b|\bonly\b|\bobtained\b|\bis made\b|\bwas made\b|\bcollected\b|\bproduced\b|\bmade\b"#
        let masses = q.all("mass").isEmpty ? q.all("moles") : q.all("mass")
        if q.name == "yield" {
            guard q.amounts.count == 2, masses.count == 2, let unit = masses[0].measure else { return nil }
            let isMost = masses.map { ScienceReading.has(most, $0.before) || ScienceReading.has(#"^[^,]{0,40}\b(?:theoretical|maximum)\b"#, $0.after) }
            var place: Int?
            if isMost[0] != isMost[1] { place = isMost[0] ? 0 : 1 } else {
                let isGot = masses.map { ScienceReading.has(got, $0.before) }
                if isGot[0] != isGot[1] { place = isGot[0] ? 1 : 0 }
            }
            guard let place else { return nil }
            var changes: [String] = []
            let whole = q.size(masses[place], in: unit, &changes), part = q.size(masses[1 - place], in: unit, &changes)
            guard part <= whole else { return nil }
            return Working(formula: "percentage yield = actual mass ÷ theoretical mass × 100%", why: "Use", sum: "\(Science.typed(part))/\(Science.typed(whole))*100", unit: nil, changes: changes, isSettled: true, sign: "%")
        }
        // The mass made, from the percentage.
        guard q.name == "mass", q.amounts.count == 2, masses.count == 1, let percent = q.amounts.first(where: { $0.kind == "percent" }), percent.value > 0, percent.value <= 100, q.has(#"\bpercentage yield\b|\byield (?:is|was|of)\b|% yield\b"#), let unit = masses[0].measure else { return nil }
        let isMost = ScienceReading.has(most, masses[0].before) || ScienceReading.has(#"\b(?:theoretical|maximum)\b"#, masses[0].after)
        let wantsMost = ScienceReading.has(#"\btheoretical\b|\bmaximum\b"#, q.reading.ask)
        guard isMost != wantsMost else { return nil }
        return wantsMost ? Working(formula: "theoretical mass = actual mass × 100 ÷ percentage yield", why: "Use", sum: "\(Science.typed(masses[0].value))*100/\(Science.typed(percent.value))", unit: unit)
            : Working(formula: "actual mass = percentage yield ÷ 100 × theoretical mass", why: "Use", sum: "\(Science.typed(percent.value))/100*\(Science.typed(masses[0].value))", unit: unit)
    }

    private static func chromatography(_ q: Science.Question) -> Working? {
        guard q.has(#"\br ?f\b|\bsolvent\b|\bchromatogra"#), q.isPlain() else { return nil }
        let lengths = q.all("length")
        func isSolvent(_ a: Amount) -> Bool { ScienceReading.has(#"\bsolvent\b"#, a.before) || ScienceReading.has(#"^[^.,]{0,25}\bsolvent\b"#, a.after) && !ScienceReading.has(#"\b(?:spot|dye|ink|colour|substance|pigment|amino acid)\b"#, a.before) }
        if q.name == "Rf" {
            guard q.amounts.count == 2, lengths.count == 2, let unit = lengths[0].measure else { return nil }
            let which = lengths.map(isSolvent)
            guard which[0] != which[1] else { return nil }
            var changes: [String] = []
            let far = q.size(lengths[which[0] ? 0 : 1], in: unit, &changes), near = q.size(lengths[which[0] ? 1 : 0], in: unit, &changes)
            guard near <= far else { return nil }
            return Working(formula: "Rf = distance moved by the substance ÷ distance moved by the solvent", why: "Use", sum: "\(Science.typed(near))/\(Science.typed(far))", unit: nil, changes: changes, isSettled: true)
        }
        guard q.name == "distance", q.amounts.count == 2, lengths.count == 1, let ratio = q.one("number"), ratio.value > 0, ratio.value <= 1, ScienceReading.has(#"\br ?f\b"#, ratio.before), let unit = lengths[0].measure else { return nil }
        let wantsSolvent = ScienceReading.has(#"\bsolvent\b"#, q.reading.ask)
        guard isSolvent(lengths[0]) != wantsSolvent else { return nil }
        return wantsSolvent ? Working(formula: "distance moved by the solvent = distance moved by the substance ÷ Rf", why: "Use", sum: "\(Science.typed(lengths[0].value))/\(Science.typed(ratio.value))", unit: unit)
            : Working(formula: "distance moved by the substance = Rf × distance moved by the solvent", why: "Use", sum: "\(Science.typed(ratio.value))*\(Science.typed(lengths[0].value))", unit: unit)
    }

    /// How fast a reaction goes: what's made or used, over the time it takes.
    private static func rate(_ q: Science.Question) -> Working? {
        guard q.name == "rate", q.isPlain(but: #"\blost\b|\bloses\b"#), q.has(#"\breact|\bgas\b|\bdissolv|\bcollected\b|\bproduced\b|\bmade\b|\bgiven off\b"#) else { return nil }
        var made = q.amounts.filter { ["volume", "mass", "moles"].contains($0.kind) }, before: [Step] = []
        let times = q.all("time")
        // "18 cm³ at 20 s and 36 cm³ at 50 s": what's made between two times, over the time between them.
        if times.count == 2, made.count == 2, q.amounts.count == 4 {
            guard made[0].kind == made[1].kind, let unit = made[0].measure, made[1].measure == unit, let clock = times[0].measure, times[1].measure == clock, times[1].value > times[0].value, made[0].value != made[1].value,
                  Set(q.amounts[0...1].map(\.kind)).count == 2, q.amounts[0].kind == q.amounts[2].kind || q.amounts[0].kind == made[0].kind && q.amounts[3].kind == made[0].kind, ScienceReading.has(#"\b(?:between|from)\b"#, q.reading.ask) || times.allSatisfy({ ScienceReading.has(#"\b(?:at|after) (?:a time of )?$"#, $0.before) }) else { return nil }
            // (Each amount beside its own time.)
            guard q.amounts[0].kind == q.amounts[2].kind else { return nil }
            var top = unit, bottom = clock, changes: [String] = []
            if let wanted = q.reading.wanted {
                let over = wanted.parts.filter { $0.power > 0 }, under = wanted.parts.filter { $0.power < 0 }
                guard Measure(over).isLike(unit), Measure(under.map { .init(symbol: $0.symbol, power: -$0.power) }).isLike(clock) else { return nil }
                top = Measure(over); bottom = Measure(under.map { .init(symbol: $0.symbol, power: -$0.power) })
            }
            let a = q.size(made[0], in: top, &changes), b = q.size(made[1], in: top, &changes), s = q.size(times[0], in: bottom, &changes), t = q.size(times[1], in: bottom, &changes)
            return Working(formula: "mean rate = change in amount ÷ change in time", why: "Use", sum: "(\(Science.typed(max(a, b)))-\(Science.typed(min(a, b))))/(\(Science.typed(t))-\(Science.typed(s)))", unit: Measure(top.parts + bottom.parts.map { .init(symbol: $0.symbol, power: -$0.power) }), changes: changes)
        }
        guard let time = q.one("time"), made.count == q.amounts.count - 1, !made.isEmpty else { return nil }
        if made.count == 2 {
            guard made[0].kind == made[1].kind, let (first, last) = q.fromTo(made), let unit = first.measure, let other = last.measure, unit == other, first.value != last.value else { return nil }
            let change = ScienceReading.tidy(abs(first.value - last.value)), high = first.value > last.value ? first : last, low = first.value > last.value ? last : first
            before.append(Step("Find the change", "From \(first.shown) to \(last.shown).", [MathLine(.symbol("\(high.written) − \(low.written)"), Science.plain(change), suffix: unit.name)]))
            made = [Amount(value: change, written: Science.shown(change), measure: unit, kind: first.kind, before: "", after: "", place: 0..<0)]
        }
        guard made.count == 1, let own = made[0].measure, let clock = time.measure else { return nil }
        // In the units wanted, or the ones it's told in.
        var top = own, bottom = clock
        if let wanted = q.reading.wanted {
            let over = wanted.parts.filter { $0.power > 0 }, under = wanted.parts.filter { $0.power < 0 }
            guard over.count == 1, under.count == 1, Measure(over).isLike(own), Measure(under.map { .init(symbol: $0.symbol, power: -$0.power) }).isLike(clock) else { return nil }
            top = Measure(over); bottom = Measure(under.map { .init(symbol: $0.symbol, power: -$0.power) })
        }
        var changes: [String] = []
        return Working(formula: "mean rate = amount \(q.has(#"\breacts?\b|\bused\b|\bdissolv"#) ? "used up" : "made") ÷ time", why: "Use", sum: "\(Science.typed(q.size(made[0], in: top, &changes)))/\(Science.typed(q.size(time, in: bottom, &changes)))",
                       unit: Measure(top.parts + bottom.parts.map { .init(symbol: $0.symbol, power: -$0.power) }), changes: changes, before: before)
    }

    /// Mass, moles, particles, volumes of gas and solution: one amount turned into another.
    private static func moles(_ q: Science.Question, _ facts: Facts) -> Working? {
        guard let share = part(q, facts), var working = wholeMoles(q, facts, countsParts: !share.words.isEmpty) else { return nil }
        guard share.count > 1 else { return working }
        working.sum += "*\(share.count)"; working.formula += " × \(share.count)"
        working.before.append(Step(share.title, share.words).hinted(nil, share.how))
        return working
    }

    /// How many of what's asked for there are in one of the substance told: two hydrogen ions from each H₂SO₄, three atoms in each CO₂.
    /// Nil when it's something in it that can't be counted.
    private static func part(_ q: Science.Question, _ facts: Facts) -> (count: Int, words: String, title: String, how: String)? {
        let none = (count: 1, words: "", title: "", how: "")
        guard q.name == "moles" || q.name == "particles", let found = ScienceReading.matches(#"\b(?:moles?|number|amount|many)(?:,? in mol(?:es)?,?)?(?: of)?(?: the)? ((?:[A-Za-z]+(?:\([ivx]+\))? )?(?:[A-Z][A-Za-z₀-₉0-9]*[²³]?[⁺⁻+-] )?)\(?(ions?|atoms?|electrons?|protons?|neutrons?)\b"#, original(q.reading.ask, facts)).first else { return none }
        let kind = found[2].lowercased().hasSuffix("s") ? String(found[2].lowercased().dropLast()) : found[2].lowercased(), name = found[1].lowercased().trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #" ?\S*[⁺⁻+-]$"#, with: "", options: .regularExpression)
        guard kind == "ion" || kind == "atom", facts.equation == nil else { return nil }
        let all = Set(formulas(in: facts.original))
        guard all.count <= 1 else { return nil }
        // (An element by itself is its atoms: a mole of copper is a mole of copper atoms.)
        let formula = all.first ?? substance(facts.text, facts)
        if kind == "atom", let element = elements[name], formula == nil || formula == element { return none }
        guard let formula, let inside = count(formula) else { return kind == "atom" && name.isEmpty ? none : nil }
        let size = inside.values.reduce(0, +)
        if size == 1 { return kind == "atom" ? none : name.isEmpty || elements[name] == formula ? none : nil }
        let shown = pretty(formula)
        if kind == "atom" {
            let how = "The small number after a symbol says how many. No number means 1." + (formula.contains("(") ? " One after a bracket counts for all of the bracket." : "")
            if name.isEmpty || name == "all" { return (size, "Each \(shown) has \(size) atoms: \(inside.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: " and ")).", "Count the atoms in one \(shown)", how) }
            guard let element = elements[name], let number = inside[element] else { return nil }
            return (number, "Each \(shown) has \(number) \(name) atom\(number == 1 ? "" : "s") in it.", "Count the \(name) atoms in one \(shown)", how)
        }
        // What the compound splits into. Only strong acids give all their hydrogen.
        let acids = ["HCl": 1, "HNO3": 1, "H2SO4": 2, "HBr": 1, "HI": 1]
        let groups = ["hydroxide": "OH", "nitrate": "NO3", "sulfate": "SO4", "sulphate": "SO4", "carbonate": "CO3", "ammonium": "NH4"], simple = ["chloride": "Cl", "bromide": "Br", "iodide": "I", "fluoride": "F", "oxide": "O", "sulfide": "S"]
        var number: Int?
        if name == "hydrogen" { number = acids[formula] }
        else if let group = groups[name] {
            if let several = ScienceReading.matches("\\(\(group)\\)(\\d+)", formula).first { number = Int(several[1]) } else if formula.contains(group) { number = 1 }
        } else if let symbol = simple[name] ?? elements[name], !(["H", "C", "O", "N", "S"].contains(symbol) && simple[name] == nil), inside.keys.contains(where: { ["Li", "Na", "K", "Ca", "Mg", "Al", "Ba", "Fe", "Cu", "Zn", "Ag", "Pb"].contains($0) }) { number = inside[symbol] }
        guard let number else { return nil }
        return (number, "Each \(shown) gives \(number) \(name) ion\(number == 1 ? "" : "s").", "Count the \(name) ions from one \(shown)", "Look at the small number after the \(groups[name] != nil ? "bracket" : name == "hydrogen" ? "H" : simple[name] ?? elements[name] ?? name). No number means 1.")
    }

    private static func wholeMoles(_ q: Science.Question, _ facts: Facts, countsParts: Bool) -> Working? {
        guard q.isPlain(but: #"\bthen\b"#), facts.equation == nil || q.amounts.count <= 2 else { return nil }
        let gram = Measure("g"), litre = Measure("dm", 3), mole = Measure("mol"), perLitre = Science.Question.measure("mol/dm³")!, gramsPerLitre = Science.Question.measure("g/dm³")!
        var changes: [String] = [], before: [Step] = []
        // The formula mass of the one substance the question's about.
        func formulaMass() -> Double? {
            if let only = facts.masses[""], facts.masses.count == 1 { return only }
            if facts.masses.count == 1, let only = facts.masses.first {
                // It has to be the substance asked about, if that's told by formula.
                let named = formulas(in: facts.text)
                return named.isEmpty || named.contains(only.key) ? only.value : nil
            }
            guard facts.masses.isEmpty, let formula = substance(facts.text, facts), let found = facts.mass(of: formula), let sum = found.working else { return nil }
            // (An element's is on the periodic table. A compound's is only worked out when its atoms' are told, or it's written as a formula.)
            guard facts.hasOwnAtoms || formulas(in: facts.text) == [formula] else { return nil }
            if let expr = Parser.expression(sum.replacingOccurrences(of: "×", with: "*")), sum.contains("+") || sum.contains("×") { before.append(Step("Find the relative formula mass", "Add up the atomic masses of all the atoms in \(pretty(formula)).", [MathLine(expr, Science.plain(found.value))])) }
            return found.value
        }
        func made(_ formula: String, _ sum: String, _ unit: Measure?, _ why: String = "Use") -> Working { Working(formula: formula, why: why, sum: sum, unit: unit, changes: changes, before: before) }
        let mass = q.one("mass"), amount = q.one("moles"), strength = q.one("molarity"), volume = q.one("volume"), heavy = q.one("density"), count = q.amounts.count
        let isGas = facts.molarVolume != nil, particles = q.amounts.first { $0.kind == "number" && $0.value > 1e10 }
        func grams(_ a: Amount) -> String { Science.typed(q.size(a, in: gram, &changes)) }
        func litres(_ a: Amount) -> String { Science.typed(q.size(a, in: litre, &changes)) }
        func n(_ a: Amount) -> String { Science.typed(q.size(a, in: mole, &changes)) }
        // Atoms aren't molecules: 1 mol of CO₂ has 3 mol of atoms.
        let asksAtoms = ScienceReading.has(#"\batoms\b"#, q.reading.ask) || ScienceReading.has(#"\batoms\b"#, q.small)
        let isMadeOfAtoms = !formulas(in: facts.original).contains { (Chemistry.count($0)?.values.reduce(0, +) ?? 1) > 1 } && !ScienceReading.has(#"\bwater\b|\bdioxide\b|\bgas\b|\b(?:oxygen|hydrogen|nitrogen|chlorine|bromine|iodine|fluorine)\b|\b(?!calculate\b)\w+(?:ide|ate)\b|\bacid\b|\bmethane\b|\bammonia\b|\bglucose\b|\bethanol\b"#, q.small)
        switch q.name {
        case "moles":
            if count == 1, let mass, let mr = formulaMass() { return made("moles = mass ÷ Mr", "\(grams(mass))/\(Science.typed(mr))", mole) }
            if count == 2, let strength, let volume, !isGas { return made("moles = concentration × volume in dm³", "\(Science.typed(q.size(strength, in: perLitre, &changes)))*\(litres(volume))", mole) }
            if count == 1, let volume, let molar = facts.molarVolume { return made("moles = volume ÷ volume of one mole", "\(litres(volume))/\(Science.typed(molar))", mole) }
            if count == 1, let particles, let avogadro = facts.avogadro, !asksAtoms || isMadeOfAtoms { return made("moles = number of particles ÷ Avogadro constant", "\(Science.typed(particles.value))/\(Science.typed(avogadro))", mole) }
        case "mass", "amount":
            if count == 1, let amount, let mr = formulaMass() { return made("mass = moles × Mr", "\(n(amount))*\(Science.typed(mr))", gram) }
            if count == 2, let heavy, let volume, q.has(#"\bconcentration\b|\bsolution\b|/dm"#) { return made("mass = concentration × volume in dm³", "\(Science.typed(q.size(heavy, in: gramsPerLitre, &changes)))*\(litres(volume))", gram) }
            if count == 2, let strength, let volume, !isGas, let mr = formulaMass() { return made("mass = concentration × volume in dm³ × Mr", "\(Science.typed(q.size(strength, in: perLitre, &changes)))*\(litres(volume))*\(Science.typed(mr))", gram) }
            if count == 1, let volume, let molar = facts.molarVolume, let mr = formulaMass() { return made("mass = volume ÷ volume of one mole × Mr", "\(litres(volume))/\(Science.typed(molar))*\(Science.typed(mr))", gram) }
        case "concentration":
            let wanted = q.reading.wanted
            guard let volume, count == 2, !isGas else {
                // From one kind of concentration to the other.
                if count == 1, let strength, wanted?.isLike(gramsPerLitre) == true, let mr = formulaMass() { return made("concentration in g/dm³ = concentration in mol/dm³ × Mr", "\(Science.typed(q.size(strength, in: perLitre, &changes)))*\(Science.typed(mr))", gramsPerLitre) }
                if count == 1, let heavy, wanted?.isLike(perLitre) == true, let mr = formulaMass() { return made("concentration in mol/dm³ = concentration in g/dm³ ÷ Mr", "\(Science.typed(q.size(heavy, in: gramsPerLitre, &changes)))/\(Science.typed(mr))", perLitre) }
                return nil
            }
            if let mass {
                if wanted?.isLike(perLitre) == true { guard let mr = formulaMass() else { return nil }; return made("concentration = mass ÷ Mr ÷ volume in dm³", "\(grams(mass))/\(Science.typed(mr))/\(litres(volume))", perLitre) }
                return made("concentration = mass ÷ volume in dm³", "\(grams(mass))/\(litres(volume))", gramsPerLitre)
            }
            if let amount {
                if wanted?.isLike(gramsPerLitre) == true { guard let mr = formulaMass() else { return nil }; return made("concentration = moles × Mr ÷ volume in dm³", "\(n(amount))*\(Science.typed(mr))/\(litres(volume))", gramsPerLitre) }
                return made("concentration = moles ÷ volume in dm³", "\(n(amount))/\(litres(volume))", perLitre)
            }
        case "volume":
            if count == 1, let molar = facts.molarVolume {
                if let amount { return made("volume = moles × volume of one mole", "\(n(amount))*\(Science.typed(molar))", litre) }
                if let mass, let mr = formulaMass() { return made("volume = mass ÷ Mr × volume of one mole", "\(grams(mass))/\(Science.typed(mr))*\(Science.typed(molar))", litre) }
            }
            if count == 2, let amount, let strength { return made("volume = moles ÷ concentration", "\(n(amount))/\(Science.typed(q.size(strength, in: perLitre, &changes)))", litre) }
        case "particles":
            guard let avogadro = facts.avogadro, count == 1, countsParts || !ScienceReading.has(#"\batoms\b"#, q.reading.ask) || isMadeOfAtoms else { return nil }
            // (Electrons and ions aren't counted by the mole of their compound.)
            if !countsParts, ScienceReading.has(#"\bions\b|\belectrons\b"#, q.reading.ask), !formulas(in: facts.original).isEmpty { return nil }
            if let amount { return made("number of particles = moles × Avogadro constant", "\(n(amount))*\(Science.typed(avogadro))", nil) }
            if let mass, let mr = formulaMass() { return made("number of particles = mass ÷ Mr × Avogadro constant", "\(grams(mass))/\(Science.typed(mr))*\(Science.typed(avogadro))", nil) }
        default: break
        }
        return nil
    }

    /// "25.0 cm³ of 0.100 mol/dm³ NaOH reacts exactly with 20.0 cm³ of HCl."
    private static func titration(_ q: Science.Question, _ facts: Facts) -> Working? {
        guard let equation = facts.equation, q.isPlain(but: #"\bthen\b"#), q.all("volume").count == (q.name == "volume" ? 1 : 2), q.all("volume").count + q.all("molarity").count == q.amounts.count, q.amounts.count == 3, ["concentration", "volume"].contains(q.name) else { return nil }
        // The substance each amount is of: the first one named after it, before the next amount.
        func owner(_ a: Amount) -> String? { substance(piece(a, q, facts), facts) }
        guard let known = q.all("molarity").first else { return nil }
        var changes: [String] = [], firstChanges: [String] = []
        let litre = Measure("dm", 3), perLitre = Science.Question.measure("mol/dm³")!
        func ratio(_ from: String, _ to: String) -> (Int, Int)? {
            guard let a = equation.left.first(where: { $0.formula == from }), let b = equation.left.first(where: { $0.formula == to }), from != to else { return nil }
            return (a.count, b.count)
        }
        guard q.name == "concentration" else { return nil }
        // "25.0 cm³ of 0.100 mol/dm³ NaOH": the volume and the concentration joined are one solution's.
        let volumes = q.all("volume")
        guard let index = q.amounts.firstIndex(where: { $0.place == known.place }) else { return nil }
        var mine: Amount?
        if index > 0, q.amounts[index - 1].kind == "volume", ScienceReading.has(#"^\s*(?:of |of a )$"#, known.before) { mine = q.amounts[index - 1] }
        else if index + 1 < q.amounts.count, let name = owner(known), let match = volumes.first(where: { owner($0) == name }) { mine = match }
        else if let name = owner(known), let match = volumes.first(where: { owner($0) == name }) { mine = match }
        guard let mine, let other = volumes.first(where: { $0.place != mine.place }), let first = owner(known), let second = owner(other) ?? substance(q.reading.ask, facts), let (a, b) = ratio(first, second) else { return nil }
        // The one asked about is the other one.
        if let asked = substance(original(q.reading.ask, facts), facts), asked != second { return nil }
        let c = Science.typed(q.size(known, in: perLitre, &firstChanges)), v = Science.typed(q.size(mine, in: litre, &firstChanges)), w = Science.typed(q.size(other, in: litre, &changes))
        let moles = Step("Find the moles that reacted", "Moles = concentration × volume in dm³, for the \(pretty(first)).", [MathLine(.symbol("\(Science.shown(known.value)) × \(Science.shown(mine.size(in: litre)))"), Science.plain(known.value * mine.size(in: litre)), suffix: "mol")])
        let matched = Step("Use the equation", "\(a) \(pretty(first)) reacts with \(b) \(pretty(second))" + (a == b ? ", so there are as many moles of each." : ", so multiply the moles by \(b) and divide by \(a).")).hinted(nil, "Compare the big numbers in front of \(pretty(first)) and \(pretty(second)). No number means 1.")
        // (Each volume where it's needed, and whose it is.)
        func volumeStep(_ changes: [String], _ formula: String) -> [Step] { Science.unitSteps(changes).map { var step = $0; if changes.count == 1 { step.title = "Change the \(pretty(formula)) volume to dm³" }; return step } }
        return Working(formula: "concentration = moles ÷ volume in dm³", why: "Use", sum: "\(c)*\(v)" + (a == b ? "" : "*\(b)/\(a)") + "/\(w)", unit: perLitre, before: volumeStep(firstChanges, first) + [moles, matched] + volumeStep(changes, second))
    }

    /// The words in the original capitals, for finding formulas in: readings are kept in small letters.
    private static func original(_ words: String, _ facts: Facts) -> String {
        facts.text.range(of: words, options: .caseInsensitive).map { String(facts.text[$0]) } ?? words
    }

    private static func piece(_ a: Amount, _ q: Science.Question, _ facts: Facts) -> String { original(a.after, facts) }

    /// "50 cm³ of 2 mol/dm³ acid is diluted to 200 cm³": as many moles in more water.
    private static func diluted(_ q: Science.Question) -> Working? {
        guard q.name == "concentration", q.has(#"\bdilut|\bmade up to\b"#), !q.has(#"\badd(?:ed|ing|s)?\b|\beach\b|\bthen\b"#), q.amounts.count == 3, let strength = q.amounts.first(where: { ["molarity", "density"].contains($0.kind) }), let unit = strength.measure, q.all("volume").count == 2 else { return nil }
        let isEnd = q.all("volume").map { ScienceReading.has(#"\b(?:diluted|made up|up|volume)? ?(?:with (?:distilled |pure )?water )?to (?:a (?:total |final |new )?volume of |make )?$"#, $0.before) }
        guard isEnd == [false, true] else { return nil }
        var changes: [String] = []
        let litre = Measure("dm", 3), first = Science.typed(q.size(q.all("volume")[0], in: litre, &changes)), last = Science.typed(q.size(q.all("volume")[1], in: litre, &changes))
        return Working(formula: "new concentration = old concentration × old volume ÷ new volume", why: "Only water is added, so there's as much dissolved as before. Use", sum: "\(Science.typed(strength.value))*\(first)/\(last)", unit: unit, changes: changes)
    }

    /// "What mass of magnesium oxide is made when 6 g of magnesium burns?", with the equation.
    private static func reacting(_ q: Science.Question, _ facts: Facts) -> Working? {
        if let working = gases(q, facts) ?? limited(q, facts) { return working }
        guard q.name == "mass" || (q.name == "volume" && facts.molarVolume != nil), let equation = facts.equation, q.amounts.count == 1, let known = q.one("mass"), let unit = known.measure, q.isPlain(but: #"\bmaximum\b"#) else { return nil }
        let all = equation.left + equation.right
        let words = original(q.reading.ask, facts)
        // What's asked for comes before "when", "from" or "needed", and what's known after its own amount.
        let asked = ScienceReading.matches(#"(?:mass|volume) of ([^,.]*?)(?: (?:gas|at|is|are|that|which|can|would|will|could|needed|required|produced|made|formed|when|from|if|in|by)\b|$)"#, words).first?[1] ?? ""
        let told = original(known.after, facts).components(separatedBy: CharacterSet(charactersIn: ",.")).first ?? ""
        let near = ScienceReading.matches(#"^ ?(?:of )?(.*?)(?: (?:is|are|was|reacts?|burns?|completely|with|to excess|decomposes?|in|to|when|needed|and)\b|$)"#, told).first?[1] ?? ""
        guard let want = substance(asked, facts), let have = substance(near, facts), want != have, let a = all.first(where: { $0.formula == have }), let b = all.first(where: { $0.formula == want }), let ma = facts.mass(of: have), let mb = facts.mass(of: want) else { return nil }
        let areTold = ma.working == nil && mb.working == nil
        let before = (areTold ? [] : [Step("Find the relative masses", "\(pretty(have)): \(ma.working.map { $0 == Science.shown(ma.value) ? "" : $0 + " = " } ?? "")\(Science.shown(ma.value)). \(pretty(want)): \(mb.working.map { $0 == Science.shown(mb.value) ? "" : $0 + " = " } ?? "")\(Science.shown(mb.value)).").hinted(nil, "Add up the atomic masses of all the atoms in \(pretty(have)), and in \(pretty(want)).")]) +
                     [Step("Use the equation", "\(a.count) \(pretty(have)) to \(b.count) \(pretty(want))" + (a.count == b.count ? ", so there are as many moles of each." : ".")).hinted(nil, "Compare the big numbers in front of \(pretty(have)) and \(pretty(want)). No number means 1.")]
        if q.name == "volume" {
            guard let molar = facts.molarVolume, ["H2", "O2", "N2", "Cl2", "CO2", "CO", "CH4", "NH3", "HCl", "SO2", "NO2", "NO"].contains(want) else { return nil }
            var changes: [String] = []
            let grams = q.size(known, in: Measure("g"), &changes)
            return Working(formula: "volume = mass of \(pretty(have)) ÷ its Mr" + (a.count == b.count ? "" : " × \(b.count) ÷ \(a.count)") + " × volume of one mole", why: "One mole of any gas takes up \(Science.shown(molar)) dm³. Use", sum: "\(Science.typed(grams))/\(Science.typed(ma.value))" + (a.count == b.count ? "" : "*\(b.count)/\(a.count)") + "*\(Science.typed(molar))", unit: Measure("dm", 3), changes: changes, before: before)
        }
        return Working(formula: "mass = mass of \(pretty(have)) ÷ its Mr" + (a.count == b.count ? "" : " × \(b.count) ÷ \(a.count)") + " × Mr of \(pretty(want))", why: "Use", sum: "\(Science.typed(known.value))/\(Science.typed(ma.value))" + (a.count == b.count ? "" : "*\(b.count)/\(a.count)") + "*\(Science.typed(mb.value))", unit: unit, before: before)
    }

    /// "6.0 g of magnesium is heated in 3.2 g of oxygen": two amounts that react, and the one that runs out decides how much is made.
    private static func limited(_ q: Science.Question, _ facts: Facts) -> Working? {
        guard q.name == "mass", let equation = facts.equation, q.amounts.count == 2, q.all("mass").count == 2, let unit = q.amounts[0].measure, q.amounts[1].measure == unit, unit == Measure("g"), q.isPlain(but: #"\bmaximum\b"#) else { return nil }
        let asked = ScienceReading.matches(#"(?:mass|amount) of ([^,.]*?)(?: (?:gas|that|which|can|could|would|will|is|are|produced|made|formed|when|from|if|in|by)\b|$)"#, original(q.reading.ask, facts)).first?[1] ?? ""
        guard let want = substance(asked, facts), let product = equation.right.first(where: { $0.formula == want }), let made = facts.mass(of: want) else { return nil }
        var sides: [(formula: String, count: Int, mass: Double, mr: Double, moles: Double)] = []
        for amount in q.amounts {
            let near = ScienceReading.matches(#"^ ?(?:of )?(.*?)(?: (?:is|are|was|were|reacts?|burns?|completely|with|in|to|when|and|that)\b|$)"#, original(amount.after, facts).components(separatedBy: CharacterSet(charactersIn: ",.")).first ?? "").first?[1] ?? ""
            guard let formula = substance(near, facts), let side = equation.left.first(where: { $0.formula == formula }), let mr = facts.mass(of: formula) else { return nil }
            sides.append((formula, side.count, amount.value, mr.value, ScienceReading.tidy(amount.value / mr.value)))
        }
        guard sides[0].formula != sides[1].formula, equation.left.count == 2 else { return nil }
        let shares = sides.map { $0.moles / Double($0.count) }, least = shares[0] <= shares[1] ? 0 : 1, one = sides[least], other = sides[1 - least]
        let before = [Step("Find the moles of each", "Use moles = mass ÷ Mr. \(pretty(sides[0].formula)): \(Science.shown(sides[0].mass)) ÷ \(Science.shown(sides[0].mr)) = \(Science.shown(Science.rounded(sides[0].moles, 4) ?? sides[0].moles)) mol. \(pretty(sides[1].formula)): \(Science.shown(sides[1].mass)) ÷ \(Science.shown(sides[1].mr)) = \(Science.shown(Science.rounded(sides[1].moles, 4) ?? sides[1].moles)) mol.").hinted(nil, "Use moles = mass ÷ Mr for the \(pretty(sides[0].formula)), and again for the \(pretty(sides[1].formula))."),
                      Step(abs(shares[0] - shares[1]) < 1e-9 ? "Compare them with the equation" : "Find which one runs out", "\(one.count) \(pretty(one.formula)) reacts with \(other.count) \(pretty(other.formula)), " + (abs(shares[0] - shares[1]) < 1e-9 ? "so there's just enough of each." : "so the \(pretty(one.formula)) runs out first and some \(pretty(other.formula)) is left. The \(pretty(one.formula)) decides how much is made."))
                          .hinted(nil, "Divide each number of moles by its big number in the equation. " + (abs(shares[0] - shares[1]) < 1e-9 ? "Then compare the two results." : "The smaller result runs out first."))]
        return Working(formula: "mass = moles of \(pretty(one.formula))" + (one.count == product.count ? "" : " × \(product.count) ÷ \(one.count)") + " × Mr of \(pretty(want))", why: "Use", sum: "\(Science.typed(one.mass))/\(Science.typed(one.mr))" + (one.count == product.count ? "" : "*\(product.count)/\(one.count)") + "*\(Science.typed(made.value))", unit: unit, before: before)
    }

    /// The names of what's asked for and of what the one amount told is of.
    private static func pair(_ q: Science.Question, _ known: Amount, _ facts: Facts) -> (want: String, have: String)? {
        let asked = ScienceReading.matches(#"(?:mass|volume) of ([^,.]*?)(?: (?:gas|at|is|are|that|which|can|would|will|could|needed|required|produced|made|formed|when|from|if|in|by|to)\b|$)"#, original(q.reading.ask, facts)).first?[1] ?? ""
        let told = original(known.after, facts).components(separatedBy: CharacterSet(charactersIn: ",.")).first ?? ""
        let near = ScienceReading.matches(#"^ ?(?:of )?(.*?)(?: (?:gas|is|are|was|reacts?|burns?|completely|with|to excess|decomposes?|in|to|when|needed|and|at)\b|$)"#, told).first?[1] ?? ""
        guard let want = substance(asked, facts), let have = substance(near, facts), want != have else { return nil }
        return (want, have)
    }

    private static let gaseous: Set<String> = ["H2", "O2", "N2", "Cl2", "F2", "CO2", "CO", "CH4", "C2H4", "C2H6", "C3H8", "C3H6", "NH3", "HCl", "SO2", "SO3", "NO2", "NO", "H2S"]

    /// "N₂ + 3H₂ → 2NH₃. What volume of ammonia is made from 60 cm³ of hydrogen?": equal volumes of gases have as many molecules.
    private static func gases(_ q: Science.Question, _ facts: Facts) -> Working? {
        guard q.name == "volume", let equation = facts.equation, q.amounts.count == 1, let known = q.one("volume"), let unit = known.measure, q.isPlain(but: #"\bmaximum\b"#), let (want, have) = pair(q, known, facts), gaseous.contains(want), gaseous.contains(have) else { return nil }
        let all = equation.left + equation.right
        guard let a = all.first(where: { $0.formula == have }), let b = all.first(where: { $0.formula == want }) else { return nil }
        return Working(formula: "volume of \(pretty(want)) = volume of \(pretty(have))" + (a.count == b.count ? "" : " × \(b.count) ÷ \(a.count)"), why: "\(a.count) \(pretty(have)) goes with \(b.count) \(pretty(want)) in the equation, and the same number of moles of any gas takes up the same volume. Use", sum: a.count == b.count ? Science.typed(known.value) : "\(Science.typed(known.value))*\(b.count)/\(a.count)", unit: unit)
    }

    /// "0.5 mol of a compound has a mass of 9 g. Calculate its relative formula mass."
    private static func molar(_ facts: Facts) -> Problem? {
        guard !stops(facts), let ask = ask(facts.original), ScienceReading.has(#"^(?:the |its )?(?:value of (?:the )?)?(?:relative (?:formula|molecular) mass|formula mass|Mr\b|molar mass)"#, ask), !ScienceReading.has(#"\b(?:and|hence)\b"#, ask), facts.masses.isEmpty, facts.atoms.isEmpty, formulas(in: facts.text.replacingOccurrences(of: "Mr", with: "")).isEmpty else { return nil }
        // (The ask itself has no amount in it to read, so the amounts are read with one that has.)
        guard facts.equation == nil, let start = facts.original.range(of: ask, options: .caseInsensitive), let reading = ScienceReading.read(facts.original.replacingCharacters(in: start, with: "the mass")), reading.amounts.count == 2 else { return nil }
        let q = Science.Question(reading, "mass", "")
        guard let mass = q.one("mass"), let amount = q.one("moles"), q.isPlain() else { return nil }
        var changes: [String] = []
        let grams = Science.typed(q.size(mass, in: Measure("g"), &changes)), moles = Science.typed(q.size(amount, in: Measure("mol"), &changes))
        return answer(Working(formula: "Mr = mass ÷ moles", why: "The relative formula mass is the mass of one mole in grams. Use", sum: "\(grams)/\(moles)", unit: nil, changes: changes, isSettled: true), "Relative formula mass", facts, form: reading.form)
    }

    /// Part of a mass as a percentage of all of it, and how far out a measurement is.
    private static func share(_ q: Science.Question) -> Working? {
        guard q.amounts.count == 2, q.amounts[0].kind == q.amounts[1].kind else { return nil }
        var changes: [String] = []
        let first = q.amounts[0], second = q.amounts[1]
        func size(_ a: Amount) -> Double { first.measure.map { q.size(a, in: $0, &changes) } ?? a.value }
        if q.name == "error" {
            let real = #"\b(?:true|actual|accepted|correct|real|exact) (?:value|mass|length|answer|\w+)\b[^,;]*$"#
            let isReal = q.amounts.map { ScienceReading.has(real, $0.before) }
            guard isReal[0] != isReal[1], q.isPlain(but: #"\bpercentage\b"#) else { return nil }
            let whole = size(isReal[0] ? first : second), got = size(isReal[0] ? second : first)
            guard whole > 0 else { return nil }
            return Working(formula: "percentage error = difference ÷ true value × 100%", why: "Use", sum: "\(Science.typed(ScienceReading.tidy(abs(got - whole))))/\(Science.typed(whole))*100", unit: nil, changes: changes, before: [Step("Find the difference", "Between the measured value and the true one.", [MathLine(.symbol("\(Science.shown(max(got, whole))) − \(Science.shown(min(got, whole)))"), Science.plain(abs(got - whole)))])], isSettled: true, sign: "%")
        }
        // "8 g of a compound contains 3.2 g of copper. Work out the percentage of copper in the compound."
        guard q.name == "percentage", first.kind == "mass", ScienceReading.has(#"\bcontains? $|\bcontained $"#, second.before), q.isPlain(but: #"\bpercentage\b"#), size(second) < size(first),
              let part = ScienceReading.matches(#"^ of (\w+)"#, second.after).first?[1], ScienceReading.has("^(?:the )?percentage (?:by mass )?of \(part)\\b", q.reading.ask) else { return nil }
        return Working(formula: "percentage = part ÷ whole × 100%", why: "Use", sum: "\(Science.typed(size(second)))/\(Science.typed(size(first)))*100", unit: nil, changes: changes, isSettled: true, sign: "%")
    }
}
