import Foundation

/// Miles beside kilometres in one question: "5 miles = 8 kilometres. A car travels 130 km in 1 hour 15 minutes. Work out its average speed
/// in miles per hour." Every distance and speed is put in the units of the answer first, so that the rest is one kind of unit.
enum MilesAndMetres {
    enum Result { case alike, unclear, changed(String, Step) }

    static func evened(_ input: String) -> Result {
        let small = input.lowercased()
        guard small.contains("mile") || small.contains("mph"), small.contains("km") || small.contains("kilomet") || small.contains("m/s") || small.contains("met") || small.range(of: #"\d ?m\b"#, options: .regularExpression) != nil else { return .alike }
        // The fact it gives, "5 miles = 8 km", or else the usual one.
        var text = input, miles = 5.0, kilometres = 8.0, isTold = false
        let number = #"(\d+(?:\.\d+)?)"#, mile = "miles?", km = "(?:km|kilomet(?:re|er)s?)", same = #"(?:=|≈|is|are|is (?:about|approximately|roughly|equal to|the same as|approximately equal to)|equals)"#
        let lead = #"(?:\b(?:use|using|take|assume|given|you may use|use the fact|given the fact)(?: that)?:? ?)?\(?"#
        for (pattern, isMileFirst) in [("(?i)\(lead)(?<![\\d.])\(number) ?\(mile) ?\(same) ?\(number) ?\(km)\\b\\)?[.,]?", true), ("(?i)\(lead)(?<![\\d.])\(number) ?\(km) ?\(same) ?\(number) ?\(mile)\\b\\)?[.,]?", false)] {
            guard let found = ScienceReading.matches(pattern, text).first, let a = Double(found[1]), let b = Double(found[2]), a > 0, b > 0 else { continue }
            (miles, kilometres) = isMileFirst ? (a, b) : (b, a)
            // (Only near enough to be a fact about miles, and not a journey told.)
            guard abs(kilometres / miles - 1.609) < 0.05 else { return .unclear }
            text = text.replacingOccurrences(of: found[0], with: " ").replacingOccurrences(of: #"(?m)^[ ,.]+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
            if let first = text.first, first.isLowercase { text = first.uppercased() + text.dropFirst() }
            isTold = true
            break
        }
        guard let reading = ScienceReading.read(text) else { return .alike }
        func isMile(_ measure: Measure?) -> Bool { measure?.base["mile"] != nil }
        func isMetric(_ measure: Measure?) -> Bool { measure.map { ["length", "speed"].contains(ScienceReading.kind(of: $0)) && !isMile($0) } ?? false }
        let hasMiles = reading.amounts.contains { isMile($0.measure) }, hasMetres = reading.amounts.contains { isMetric($0.measure) }
        let toMiles: Bool
        if let wanted = reading.wanted, isMile(wanted) || isMetric(wanted) { toMiles = isMile(wanted) } else if hasMiles, hasMetres { toMiles = reading.amounts.contains { $0.kind == "speed" && isMile($0.measure) } } else { return isTold ? .unclear : .alike }
        guard toMiles ? hasMetres : hasMiles else { return isTold ? .changed(text, Step("Keep to one unit", "Everything is already in \(toMiles ? "miles" : "kilometres").")) : .alike }
        // A length of anything else (its area, its density) can't be changed this way.
        guard !reading.amounts.contains(where: { amount in amount.measure.map { ($0.base["m"] != nil && !isMetric($0)) } ?? false }) else { return .unclear }
        let fact = isTold ? "\(Science.shown(miles)) mile\(miles == 1 ? " is" : "s are") \(Science.shown(kilometres)) km" : "5 miles are about 8 km"
        var characters = Array(reading.text), lines: [MathLine] = []
        for amount in reading.amounts.reversed() where toMiles ? isMetric(amount.measure) : isMile(amount.measure) {
            guard let measure = amount.measure else { continue }
            // By way of kilometres, or kilometres an hour.
            let perHour = Measure([.init(symbol: "km", power: 1), .init(symbol: "h", power: -1)]), isSpeed = amount.kind == "speed", under = measure.parts.first { $0.power < 0 }
            guard under == nil || under!.power == -1 else { return .unclear }
            let from = !toMiles ? amount.value : isSpeed ? amount.size(in: perHour) : amount.size(in: Measure("km"))
            let unit = toMiles ? (isSpeed ? "mph" : "miles") : under.map { "km/" + $0.symbol } ?? "km"
            let size = ScienceReading.tidy(toMiles ? from * miles / kilometres : from * kilometres / miles)
            let sum = toMiles ? "\(Science.shown(from)) ÷ \(Science.shown(kilometres))" + (miles == 1 ? "" : " × \(Science.shown(miles))") : "\(Science.shown(from))" + (miles == 1 ? "" : " ÷ \(Science.shown(miles))") + " × \(Science.shown(kilometres))"
            lines.insert(MathLine(.symbol(sum), Science.plain(size), suffix: unit), at: 0)
            characters.replaceSubrange(amount.place, with: Array(plain(size) + " " + unit))
        }
        var changed = String(characters)
        // The form and the unit asked for were read apart from the words.
        if !reading.form.isEmpty { changed += (changed.hasSuffix(".") || changed.hasSuffix("?") ? "" : ".") + " Give your answer" + reading.form.replacingOccurrences(of: #"\b(?:give|write|express|round) (?:your |the )?(?:final )?(?:answer )?"#, with: "", options: .regularExpression) + "." }
        return .changed(changed, Step("Use \(toMiles ? "miles" : "kilometres") for everything", "\(fact), so \(toMiles ? "divide by \(Science.shown(kilometres))" + (miles == 1 ? "" : " and multiply by \(Science.shown(miles))") : (miles == 1 ? "" : "divide by \(Science.shown(miles)) and ") + "multiply by \(Science.shown(kilometres))").", lines))
    }

    private static func plain(_ value: Double) -> String {
        var text = String(format: "%.8f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}
