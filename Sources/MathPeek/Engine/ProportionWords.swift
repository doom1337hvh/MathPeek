import Foundation

/// Proportion: recipes, costs, weights and distances that go up together; workers and days that
/// go opposite ways; exchange rates; map and model scales. Three amounts, two of a kind, and
/// words that say the two kinds do go together: nothing is scaled up on the numbers alone.
enum ProportionWords {
    typealias Unit = NumberWords.Unit
    typealias Amount = Telling.Amount

    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: Unit = .none) -> String { NumberWords.said(value, unit) }
    private static let ask = #"(?:\#(PercentWords.ask)|estimate|change|convert)"#

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard given.text.contains(where: \.isNumber), !given.text.contains("%") else { return nil }
        var question = given
        question.takeAccuracy()
        for kind in [scale, exchange, estimatedCost, wages, rates, workers, sameJob, together] { if let problem = kind(question) { return problem } }
        return nil
    }

    // MARK: Maps and models

    /// "A map has a scale of 1 : 25 000. Two towns are 8 cm apart on the map. Work out the real distance in kilometres."
    private static func scale(_ question: NumberQuestion) -> Problem? {
        guard has(#"\bscale\b|\bmap\b|\bscale (?:drawing|model)\b|\bmodel\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        // The scale: 1 to so many, both in one unit; or 1 cm for so many km.
        var times: Rational?, saidScale = ""
        if let found = rest.take(#"\b(?:(?:has|with|uses|to|using|of|is|on|at|drawn|built|made) )*(?:the |a )?scale(?: of (?:the |a |this )?(?:map|drawing|model|plan)(?: [a-z ]+?)?)?(?: is| of|:)? ?(?:1 ?: ?(\d+(?:\.\d+)?)|1 (cm|mm|centimetre|inch) ?(?:to|=|:|represents|is|for) ?(\d+(?:\.\d+)?) ?(\#(NumberQuestion.unitWord))\b)"#) ?? rest.take(#"\b1 ?: ?(\d{2,}) scale\b()()()"#) ?? rest.take(#"()()()()\b1 ?: ?(\d{3,})\b"#).map({ [$0[0], $0[5], "", "", ""] }) {
            if !found[1].isEmpty { times = Rational.parse(found[1]); saidScale = "1 : \(found[1])" }
            else if let n = Rational.parse(found[3]), let a = NumberQuestion.unit(found[2]), let b = NumberQuestion.unit(found[4]), a.kind == b.kind { times = (n * b.size).flatMap { $0 / a.size }; saidScale = "1 \(found[2]) to \(found[3]) \(found[4])" }
        } else if let found = rest.take(#"\b1 (cm|mm|centimetre)(?: on (?:the|a|this) (?:map|drawing|plan|scale drawing))? (?:represents|is|stands for|=|to|shows) (?:a (?:real )?(?:distance|length) of )?(\d+(?:\.\d+)?) ?(\#(NumberQuestion.unitWord))\b"#), let n = Rational.parse(found[2]), let a = NumberQuestion.unit(found[1]), let b = NumberQuestion.unit(found[3]), a.kind == b.kind {
            times = (n * b.size).flatMap { $0 / a.size }; saidScale = "1 \(found[1]) to \(found[2]) \(found[3])"
        }
        guard let times, times.double > 1, let amount = rest.takeAmount(), !rest.has(#"\d"#), case .measure(let own) = amount.unit, let from = NumberQuestion.unit(own), from.kind == "length" else { return nil }
        // "What distance does 7 cm on the map represent?": told and asked at once.
        rest.text = rest.text.replacingOccurrences(of: #"(?i)^(.*?)\b(what (?:real |actual )?distance(?: in [a-z]+)?|how far(?: in [a-z]+)?|how many (?:km|kilometres|metres|miles)) (?:does|do|is|would) §((?: [a-z]+){0,4} on the (?:map|plan|drawing))(?: (?:represent|show|stand for|mean))?( in real life)?[.?]?$"#, with: "$1 It is §$3. What is the real distance, $2?", options: .regularExpression)
        guard let asked = rest.take(#"\#(ask) [^.?§]*[.?]?$|\bhow (?:far|long|wide|tall|high|big|many) [^.?§]*[.?]?$"#)?[0], !has(#"\b(?:area|volume|ratio|scale|speed|bearing|perimeter)\b"#, asked) else { return nil }
        let small = #"\b(?:on (?:the|a|this|his|her) (?:map|drawing|plan|scale drawing|model)|(?:the|of the) (?:map|model|drawing|plan)(?:'s)?\b|map distance|model\b)"#, real = #"\b(?:real|actual|actually|in real life|full[- ]size[d]?|true)\b"#
        let asksSmall = has(small, asked) && !has(real, asked), asksReal = has(real, asked)
        let told = rest.text, toldSmall = has(small + #"[^.]*§|§[^.]*"# + small, told), toldReal = has(real + #"[^.]*§|§[^.]*"# + real, told)
        // The other of the two from the one that's told; neither said, there's no telling which way.
        let toMap: Bool
        if asksSmall, !toldSmall || toldReal { toMap = true } else if asksReal, !toldReal { toMap = false } else if toldSmall, !toldReal, !asksSmall { toMap = false } else { return nil }
        guard rest.isSpent(allowing: "apart|between|one|two|both|same"), let value = toMap ? amount.value / times : amount.value * times else { return nil }
        // The unit asked for, or the one it would be said in.
        var form = question.form, unit = form.unit ?? groups(#"\bin (\#(NumberQuestion.unitWord))\b"#, in: asked)?[1] ?? groups(#"\bhow many (\#(NumberQuestion.unitWord))\b"#, in: asked)?[1]
        form.unit = nil
        if unit == nil, let size = value * from.size { unit = toMap ? "cm" : size.double >= 1_000_000 ? "km" : size.double >= 1000 ? "m" : "cm" }
        guard let unit, let to = NumberQuestion.unit(unit), to.kind == "length", let all = value * from.size, let shown = all / to.size else { return nil }
        /// The scale used on one length, in one unit or the other.
        func scaled(_ one: Rational, _ made: Rational, _ unit: Unit) -> Step {
            Step(toMap ? "Divide by the scale" : "Multiply by the scale", "\(saidScale) means everything is \(said(times)) times as big in real life.", [line("\(said(one, unit)) \(toMap ? "÷" : "×") \(said(times))", said(made, unit))])
                .hinted(nil, "The real one is \(said(times)) times as big, so \(toMap ? "divide to go from the real one to the small one" : "multiply to go from the small one to the real one").")
        }
        var steps: [Step] = []
        // (To the map, the unit's changed first: 6 km is 600 000 cm, and dividing that by 50 000 is easy.)
        if to.size == from.size { steps = [scaled(amount.value, value, amount.unit)] }
        else if toMap, let first = (amount.value * from.size).flatMap({ $0 / to.size }) {
            steps = [Step("Change \(own) to \(unit)", NumberWords.unitWay(from: own, to: unit) ?? "", [line(said(amount.value, amount.unit), said(first, .measure(unit)))]), scaled(first, shown, .measure(unit))]
        } else { steps = [scaled(amount.value, value, amount.unit), Step("Change it to \(unit)", NumberWords.unitWay(from: own, to: unit) ?? "", [line(said(value, amount.unit), said(shown, .measure(unit)))])] }
        guard let answer = NumberWords.answer(.exact(shown), .measure(unit), form, steps: &steps) else { return nil }
        return NumberWords.told(toMap ? "the distance on the map" : "the real distance", answer, steps)
    }

    // MARK: Exchange rates

    private static let coin = #"(?:pounds?(?: sterling)?|euros?|dollars?|us dollars?|american dollars?|australian dollars?|canadian dollars?|yen|rupees?|swiss francs?|francs?|kroner|krone|kronor|krona|zlotys?|rand|lira|baht|pesos?|dirhams?|won|yuan)"#

    /// A currency by one name: £ and pounds, € and euros.
    private static func currency(_ sign: String, _ word: String) -> String? {
        if !sign.isEmpty { return ["£": "£", "€": "€", "$": "$"][sign] }
        let word = word.lowercased()
        if word.hasPrefix("pound") { return "£" }
        if word.hasPrefix("euro") { return "€" }
        if has("^(?:us |american )?dollars?$", word) { return "$" }
        return word.isEmpty ? nil : word.hasSuffix("s") && word != "swiss francs" ? String(word.dropLast()) : word.replacingOccurrences(of: "francs", with: "franc")
    }

    /// "The exchange rate is £1 = €1.15. Change £240 into euros."
    private static func exchange(_ question: NumberQuestion) -> Problem? {
        guard has(#"[£€$] ?1(?![\d.])|\b1 \#(coin)\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        guard let found = rest.take(#"(?:\bthe )?(?:(?:exchange )?rate (?:is|of|was|:) )?(?:([£€$]) ?1|\b1 (\#(coin)))(?![\d.]) ?(?:=|is worth|is equal to|equals|is|was worth|buys|to) ?(?:([£€$]) ?(\d+(?:\.\d+)?)|(\d+(?:\.\d+)?) (\#(coin)))(?! ?\#(coin))"#, leaving: "¶"),
              let one = currency(found[1], found[2]), let other = currency(found[3], found[6]), one != other, let rate = Rational.parse(found[4] + found[5]), rate.numerator > 0 else { return nil }
        guard let sum = rest.take(#"(?:([£€$]) ?(\d+(?:\.\d+)?)|\b(\d+(?:\.\d+)?) (\#(coin)))(?![\d%])"#, leaving: "§"), let own = currency(sum[1], sum[4]), own == one || own == other, let amount = Rational.parse(sum[2] + sum[3]), !rest.has(#"\d"#) else { return nil }
        let target = own == one ? other : one
        // Asked in the other one: said so, or nothing else said.
        guard let asked = rest.take(#"\#(ask) [^.?]*[.?]?$|\bhow (?:much|many) [^.?]*[.?]?$|^(?:change|convert|exchange|write|express) [^.?]*[.?]?$"#)?[0], rest.isSpent(allowing: "change[ds]?|change|exchange|given"), !has(#"\b(?:left|more|less|cheaper|difference|each|commission|save|than)\b"#, asked) else { return nil }
        let names = NumberQuestion.every(#"\b\#(coin)\b"#, in: asked + " " + rest.text + " " + (question.form.unit ?? "")).compactMap { currency("", $0[0]) }
        guard names.allSatisfy({ $0 == target || $0 == own }), names.contains(target) || has("[£€$]", asked) || names.isEmpty && has(#"\b(?:does|will|would|did) (?:he|she|they|[A-Z][a-z]+) (?:get|receive|have)\b"#, asked) else { return nil }
        guard let value = own == one ? amount * rate : amount / rate else { return nil }
        let unit: (String) -> Unit = { ["£", "€", "$"].contains($0) ? .coins($0) : .measure($0 == "franc" || $0 == "swiss franc" || $0 == "euro" || $0 == "rupee" || $0 == "zloty" || $0 == "dirham" || $0 == "peso" || $0.hasSuffix("dollar") ? $0 + "s" : $0) }
        var steps = [Step(own == one ? "Multiply by the rate" : "Divide by the rate", "Every \(said(Rational(1), unit(one))) is \(said(rate, unit(other))).", [line("\(said(amount, unit(own))) \(own == one ? "×" : "÷") \(said(rate))", said(value, unit(target)))])]
        var form = question.form
        form.unit = nil
        guard let answer = NumberWords.answer(.exact(value), unit(target), form, steps: &steps) else { return nil }
        return NumberWords.told("the amount in the other currency", answer, steps)
    }

    /// "Estimate the cost of 19 pens at 52p each."
    private static func estimatedCost(_ question: NumberQuestion) -> Problem? {
        guard has(#"\bestimate\b"#, question.text), !question.form.isRounded,
              let found = groups(#"^(?:estimate|work out an estimate (?:for|of)|find an estimate (?:for|of)) (?:the )?(?:total )?cost of (?:buying )?(\d+) ([a-z ]+?) (?:at|costing|that cost|which cost|if (?:each one|each|they) costs?) (£?)(\d+(?:\.\d+)?)(p?) ?each[.?]?$"#, in: question.text), let n = Double(found[1]), let price = Double(found[4]), n > 0, price > 0, found[3].isEmpty != found[5].isEmpty,
              let a = Rational.parse(RoundedNumber.text(n, figures: 1)), let b = Rational.parse(RoundedNumber.text(price, figures: 1)), let sum = a * b else { return nil }
        let isPence = !found[5].isEmpty, value = isPence ? sum / Rational(100) : sum
        guard let value else { return nil }
        let each = isPence ? said(b) + "p" : said(b, .money)
        var steps = [Step("Round each number to 1 significant figure", "Keep only the first figure that isn't 0, and look at the next one to see if it rounds up.", [MathLine(.symbol(found[1]), .symbol(said(a)), relation: "≈"), MathLine(.symbol(found[3] + found[4] + found[5]), .symbol(each), relation: "≈")]),
                     Step("Multiply", "", [line("\(said(a)) × \(each)", isPence ? "\(said(sum))p = \(said(value, .money))" : said(value, .money))]).hinted("Multiply the rounded numbers", "It's an estimate, so you use the easy numbers all the way.")]
        guard let answer = NumberWords.answer(.exact(value), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told("an estimate of the cost", answer, steps)
    }

    /// "Ben is paid £9.50 per hour. He works 38 hours. How much is he paid?", "He works 7 hours a day for 5 days."
    private static func wages(_ question: NumberQuestion) -> Problem? {
        var rest = Telling(question.text)
        guard let rate = rest.take(#"\b(?:is |was |gets? |are )?(?:paid|earns?|gets?|charges?|costs?)(?: [a-z]+){0,2}? (£\d+(?:\.\d+)?) (?:per|an?|for (?:each|every)|each|every) (hour|day|week|mile|km|kilometre|metre|litre|kg)\b(?: (?:he|she|they|it) (?:works?|drives?|travels?))?"#), let each = NumberWords.size(rate[1]) else { return nil }
        let unit = rate[2].lowercased()
        guard let long = rest.take(#"\b(?:for )?(\d+(?:\.\d+)?|\d+ \d/\d) ?\#(unit)s?\b(?: (?:per|an?|each|every) (day|week))?"#), let many = NumberWords.size(long[1]) else { return nil }
        var times = Rational(1), over = ""
        if !long[2].isEmpty {
            guard let days = rest.take(#"\b(?:for |on )?(\d+) \#(long[2].lowercased())s?\b(?: (?:a|per|each|every) week)?"#), let n = Rational.parse(days[1]) else { return nil }
            times = n; over = long[2].lowercased()
        }
        guard !rest.has(#"[\d%£]"#), let last = NumberQuestion.sentences(rest.text).last, has(#"^(?:\#(PercentWords.ask)|how much)\b"#, last), has(#"\b(?:paid|pay|earns?|get|wages?|charge|cost|money|total)\b"#, last), !has(#"\b(?:more|less|after|left|save|difference|each|per)\b"#, last) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: last, with: " ")
        guard rest.isSpent(), let all = many * times, let value = each * all else { return nil }
        var steps: [Step] = []
        if times != Rational(1) { steps.append(Step("Find how many \(unit)s altogether", "", [line("\(said(many)) × \(said(times)) \(over)s", "\(said(all)) \(unit)s")])) }
        steps.append(Step("Multiply by the rate", "It's \(said(each, .money)) for every \(unit).", [line("\(said(all)) × \(said(each, .money))", said(value, .money))]))
        guard let answer = NumberWords.answer(.exact(value), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told("how much altogether", answer, steps)
    }

    /// "A tap takes 8 minutes to fill a 120 litre tank. How long will it take to fill a 210 litre tank?": the one thing at the one rate, so twice as much takes twice as long.
    private static func sameJob(_ question: NumberQuestion) -> Problem? {
        let verb = #"(fill|print|type|make|pump|empty|download|travel|drive|walk|run|cycle|read|cut|paint|mow|copy|burn|produce)"#, size = #"(\d+(?:\.\d+)?) ?(\#(NumberQuestion.unitWord)|[a-z]+)"#
        guard let found = groups(#"^(?:it takes )?(?:an? |the |one |(?=[A-Z]))[a-z]+(?: [a-z]+)? (?:takes |took )?(\d+(?:\.\d+)?) (minutes?|seconds?|hours?) to \#(verb) (?:an? )?\#(size)( [a-z]+)?[.,] (?:at (?:this|the same) (?:rate|speed),? )?(?:how (?:long|many (minutes|seconds|hours))|\#(PercentWords.ask) (?:the time|how long)) (?:will |would |does |it )*(?:it |he |she |the [a-z]+ )?(?:takes? )?(?:the [a-z]+ |him |her |it )?to \#(verb) (?:an? )?\#(size)( [a-z]+)?[.?]?$"#, in: question.text),
              let time = Rational.parse(found[1]), let first = Rational.parse(found[4]), let second = Rational.parse(found[9]), first.numerator > 0, found[3].lowercased() == found[8].lowercased(), found[5].lowercased() == found[10].lowercased(), found[6].lowercased() == found[11].lowercased(),
              found[7].isEmpty || found[7].lowercased().hasPrefix(String(found[2].lowercased().prefix(4))), let scale = second / first, let value = time * scale else { return nil }
        let unit = Unit.measure(found[2].lowercased().hasSuffix("s") ? found[2].lowercased() : found[2].lowercased() + "s")
        var steps = [Step("Find how many times as big the job is", "Divide the new amount by the old one.", [line("\(said(second)) ÷ \(said(first))", said(scale))]), Step("It takes that many times as long", "", [line("\(said(time, unit)) × \(said(scale))", said(value, unit))]).hinted("Multiply the time by that", "Twice the job takes twice as long, so the time goes up in step.")]
        guard let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told("how long", answer, steps)
    }

    /// "5 machines make 300 parts in 4 hours. How many parts do 8 machines make in 6 hours?": what one makes in one hour, then up again.
    private static func rates(_ question: NumberQuestion) -> Problem? {
        let verb = #"(make|produce|print|pack|pick|build|paint|fill|assemble|wash|sew|lay|bake|eat|drink)"#, time = #"(minute|hour|day|week)s?"#
        guard let found = groups(#"^(\d+) ([a-z]+(?: [a-z]+)?) (?:can )?\#(verb) (\d+) ([a-z]+(?: [a-z]+)?) in (\d+) \#(time)[.,] (.+)$"#, in: question.text), let hands = Rational.parse(found[1]), let made = Rational.parse(found[4]), let hours = Rational.parse(found[6]), hands.numerator > 0, hours.numerator > 0, made.numerator > 0 else { return nil }
        let who = NSRegularExpression.escapedPattern(for: found[2]), one = who.hasSuffix("s") ? String(who.dropLast()) + "s?" : who, what = NSRegularExpression.escapedPattern(for: found[5]), did = found[3].lowercased(), unit = found[7].lowercased()
        // (All of them working the same way, which goes without saying or is said.)
        let last = found[8].replacingOccurrences(of: #"(?i)^(?:all )?(?:the|these) [a-z ]+? (?:all )?(?:work|make [a-z]+) at the same (?:rate|speed)\. |,? ?\b(?:working )?at (?:the same|this) (?:rate|speed)\b,?|^assuming [^,]*, "#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        func up(_ a: String, _ b: String) -> (Rational, Rational)? { Rational.parse(a).flatMap { x in Rational.parse(b).map { (x, $0) } } }
        guard let each = made / hands, let rate = each / hours, let value: Rational = {
            if let asked = groups(#"^how many (?:of the )?\#(what) (?:can|do|will|would|could|does) (?:be made by )?(\d+) (?:of these |of the )?\#(one) \#(did) in (\d+) \#(unit)s?\?$"#, in: last), let (n, t) = up(asked[1], asked[2]) { return (rate * n).flatMap { $0 * t } }
            return nil
        }() ?? {
            if let asked = groups(#"^how (?:long|many \#(unit)s) (?:would|will|does|do) (?:it take )?(\d+) (?:of these |of the )?\#(one) (?:take )?to \#(did) (\d+) \#(what)\?$"#, in: last), let (n, m) = up(asked[1], asked[2]) { return (rate * n).flatMap { m / $0 } }
            return nil
        }() ?? {
            if let asked = groups(#"^how many (?:of these )?\#(who) (?:are|would be|will be) needed to \#(did) (\d+) \#(what) in (\d+) \#(unit)s?\?$"#, in: last), let (m, t) = up(asked[1], asked[2]) { return (rate * t).flatMap { m / $0 } }
            return nil
        }() else { return nil }
        // The numbers that go with it, for the last line.
        let numbers = NumberQuestion.every(#"\d+"#, in: last).map { $0[0] }
        guard numbers.count == 2 else { return nil }
        let name = who.hasSuffix("s") ? String(who.dropLast()) : who
        var steps = [Step("Find what one \(name) does", "They share it equally, so divide by how many there are.", [line("\(said(made)) ÷ \(said(hands))", "\(said(each)) in \(said(hours)) \(unit)s")]), Step("Find what it does in 1 \(unit)", "Divide by how many \(unit)s that took.", [line("\(said(each)) ÷ \(said(hours))", said(rate))])]
        let isTime = has(#"^how (?:long|many \#(unit)s)\b"#, last), isHands = has(#"\bneeded\b"#, last)
        if !isTime, !isHands { steps.append(Step("Multiply up", "", [line("\(said(rate)) × \(numbers[0]) × \(numbers[1])", said(value))]).hinted("Multiply up to what's asked for", "You know what one \(name) does in 1 \(unit). Multiply by how many \(name)s, and by how many \(unit)s.")) }
        else { steps.append(Step("Divide what's wanted by that", isTime ? "First multiply it by how many \(name)s there are, to see what they all do in 1 \(unit)." : "First multiply it by how many \(unit)s there are, to see what one \(name) does in that time.", [line(isTime ? "\(numbers[1]) ÷ (\(said(rate)) × \(numbers[0]))" : "\(numbers[0]) ÷ (\(said(rate)) × \(numbers[1]))", said(value))])) }
        guard isTime || value.isInteger, let answer = NumberWords.answer(.exact(value), isTime ? .measure(unit + "s") : .none, question.form, steps: &steps) else { return nil }
        return NumberWords.told(isTime ? "how long" : "how many", answer, steps)
    }

    // MARK: More workers, fewer days

    private static let hands = #"(?:workers?|men|builders?|people|machines?|painters?|taps?|pumps?|pipes?|farmers?|gardeners?|diggers?|bricklayers?|cleaners?|decorators?|printers?|students|friends|volunteers|employees|robots?|combine harvesters?|lorries|tractors?|horses?|cows?|dogs?|cats?|chickens?|sheep|hens|animals|rabbits)"#

    private static let jobs = #"build|paint|dig|make|pick|clean|fill|empty|complete|finish|harvest|plough|lay|tile|decorate|print|produce|load|unload|assemble|repair|mend|plant|mow|deliver|pack|wash|plaster|erect|construct|sort|weed|cut|do|wrap|put up|tidy|dig|drain|stack|service|feed|eat"#

    /// "It takes 6 workers 10 days to build a wall. How long would it take 4 workers?"
    private static func workers(_ question: NumberQuestion) -> Problem? {
        guard has("\\b\(hands)\\b", question.text), has(#"\b(?:days?|hours?|minutes?|weeks?)\b"#, question.text), has(#"\btakes?\b|\btaken?\b|\btook\b|\bcan\b|\bfeed|\blast|\bneed|\bwould\b|\benough\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        // A job that can be shared out: not walking somewhere, which takes as long however many go.
        guard has(#"\bto (?:\#(jobs))\b|\bcan (?:\#(jobs))\b|\bcould (?:\#(jobs))\b|\b\#(hands) (?:\#(jobs))s?\b|\benough\b|\blast\b"#, question.text) else { return nil }
        let time = #"(\d+(?:\.\d+)?|\d+ \d+/\d+) (days?|hours?|minutes?|weeks?)"#, body = "(\(hands))"
        var men: Rational?, long: Rational?, who = "", unit = ""
        // The first of each told.
        if let found = rest.take(#"\b(?:it )?(?:takes?|took|would take) (\d+) (?:[a-z]+ )?\#(body)(?:,? working at the same rate,?)? \#(time) to [^.?]*?(?=[.?]|$)"#) ?? rest.take(#"\b(\d+) (?:[a-z]+ )?\#(body)(?: working together)? (?:(?:can|could|would|will|to) )?(?:takes?|took|need) \#(time) to [^.?]*?(?=[.?]|$)"#) ?? rest.take(#"\b(\d+) (?:[a-z]+ )?\#(body)(?: working together)? (?:can |could |will )?(?:\#(jobs))s? [^.?\d]*? in \#(time)(?=[.?]|$)"#)
            ?? rest.take(#"\benough (?:food|hay|water|feed|grain|corn) (?:to (?:feed|last) |for )(\d+) (?:[a-z]+ )?\#(body)(?: for)? \#(time)(?=[.?]|$)"#) {
            men = Rational.parse(found[1]); who = found[2].lowercased(); long = NumberWords.size(found[3]); unit = found[4].lowercased()
        }
        guard let men, let long, let job = men * long, men.numerator > 0 else { return nil }
        while rest.take(#"\b(?:assume|assuming) (?:that )?(?:they|all|the|each|every)[^.?]*(?:same rate|same speed|same amount)[^.?]*[.?]?|\b(?:all )?(?:the )?[a-z]+ (?:all )?work at the same (?:rate|speed)[.?]?|,? ?(?:all )?(?:working )?at the same rate"#) != nil {}
        let stem = who.hasSuffix("s") ? String(who.dropLast()) : who
        func isSame(_ word: String) -> Bool { word.lowercased().hasPrefix(stem) || word.lowercased().hasPrefix(String(stem.dropLast())) && word.count >= 3 && word.lowercased().first == stem.first }
        let one = unit.hasSuffix("s") ? String(unit.dropLast()) : unit
        // "How long would 4 taps take to fill the pool?" as "How long would it take 4 taps to fill the pool?"
        rest.text = rest.text.replacingOccurrences(of: #"(?i)\bhow (long|many (?:days|hours|minutes|weeks)) (would|will|does|do) (\d+ (?:of (?:these|the) )?(?:[a-z]+ )?\#(hands)) take\b"#, with: "how $1 $2 it take $3", options: .regularExpression)
        // How long for some other number of them; or how many for some other time.
        if let asked = rest.take(#"\b(?:how (?:long|many (days|hours|minutes|weeks))|work out how long|work out the (?:time|number of (days|hours|minutes|weeks))) [^.?\d]*?\b(\d+) (?:of (?:these|the) )?(?:[a-z]+ )?\#(body)\b[^.?\d]*[.?]?$"#), isSame(asked[4]), let other = Rational.parse(asked[3]), other.numerator > 0, rest.isSpent() {
            let said = asked[1] + asked[2]
            guard !has(#"\bmore\b|\bextra\b|\bless\b|\blonger\b"#, asked[0]), said.isEmpty || said.lowercased().hasPrefix(one), let value = job / other else { return nil }
            var steps = [Step("Find how long 1 would take", "Fewer of them take longer: 1 would take \(NumberWords.said(men)) times as long.", [line("\(NumberWords.said(men)) × \(NumberWords.said(long))", "\(NumberWords.said(job)) \(one)s")]), Step("Share it between \(NumberWords.said(other))", "It's the same job, so that many of them split the time.", [line("\(NumberWords.said(job)) ÷ \(NumberWords.said(other))", NumberWords.said(value))])]
            guard let answer = NumberWords.answer(.exact(value), .measure(value == Rational(1) ? one : one + "s"), question.form, steps: &steps) else { return nil }
            return NumberWords.told("how long", answer, steps)
        }
        if let asked = rest.take(#"\bhow many (?:more |extra )?(?:of (?:these|the) )?(?:[a-z]+ )?\#(body)\b[^.?\d]*?\b\#(time)\b[^.?\d]*[.?]?$"#), isSame(asked[1]), let other = NumberWords.size(asked[2]), asked[3].lowercased().hasPrefix(one), other.numerator > 0, rest.isSpent(), let value = job / other {
            let isMore = has(#"\bhow many (?:more|extra)\b"#, asked[0]), needed = Rational((value.numerator + value.denominator - 1) / value.denominator)
            guard let wanted = isMore ? needed - men : needed, wanted.numerator > 0 else { return nil }
            var steps = [Step("Find how long 1 would take", "Fewer of them take longer. Multiply the time by how many there are.", [line("\(NumberWords.said(men)) × \(NumberWords.said(long))", "\(NumberWords.said(job)) \(one)s")]), Step("Divide by the time there is", value.isInteger ? "That's how many are needed to get it done in time." : "It has to be a whole number, so round up.", [line("\(NumberWords.said(job)) ÷ \(NumberWords.said(other))", NumberWords.said(value))])]
            if isMore { steps.append(Step("Take off the ones there are", "Only the extra ones are asked for.", [line("\(NumberWords.said(needed)) − \(NumberWords.said(men))", NumberWords.said(wanted))])) }
            return NumberWords.told("how many are needed", NumberWords.said(wanted), steps)
        }
        return nil
    }

    // MARK: Two things that go up together

    /// What two amounts are of, for matching them: "people", "£", "length".
    private static func kind(_ amount: Amount) -> Set<String> {
        switch amount.unit {
        case .coins(let sign): return sign == "£" ? ["£"] : [sign]
        case .measure("p"): return ["£"]
        case .measure(let name): return [NumberQuestion.unit(name)?.kind ?? name]
        case .count, .none, .percent: return PercentWords.words(amount.noun)
        }
    }

    /// Words that say the one goes up with the other: a cost, a weight, a recipe, a distance on so much petrol.
    private static let evidence = #"\b(?:costs?|cost|price|pays?|paid|weighs?|weight|mass|recipe|ingredients|needs?|needed|uses?|used|makes?|made|make|travels?|travelled|goes|go|drives?|earns?|earned|contains?|serves?|enough|requires?|buys?|bought|fills?|prints?|produces?|types?|burns?|thick|feeds?|steps|laps?|holds?|flows?|sold|sells?)\b"#

    /// "A recipe for 4 people uses 300 g of flour. How much flour is needed for 10 people?", "8 books weigh 3.6 kg. Work out the weight of 5 books", "Each lap is 2 3/4 miles. How far is 6 laps?"
    private static func together(_ question: NumberQuestion) -> Problem? {
        guard has(evidence, question.text) || has(#"\b(?:each|every)\b"#, question.text), !has(#"\b(?:takes?|took|proportional|square|squared|cube|area|volume|bounds?|speed|average|mean|probability|ratio|scale|percent\w*|interest|simplify|estimate|temperature|age|old|years?)\b"#, question.text) else { return nil }
        var sentences = NumberQuestion.sentences(question.text)
        guard sentences.count == 2, let asked = sentences.popLast(), let told = sentences.first else { return nil }
        guard has(#"^(?:\#(ask)|how (?:much|many|far|long|heavy|thick|tall))\b"#, asked) else { return nil }
        var telling = Telling(told), asking = Telling(asked)
        // "Each lap is", "one lap is", "a cake needs": one of them.
        let known = telling.takeAmounts(), wanted = asking.takeAmounts()
        guard wanted.count == 1, !telling.has(#"[\d:]"#), !asking.has(#"[\d:]"#) else { return nil }
        let new = wanted[0]
        var a: Amount, b: Amount
        if known.count == 2 { (a, b) = (known[0], known[1]) } else if known.count == 1, case .count = new.unit {
            // The same thing as there's one of.
            guard let single = telling.take(#"^(?:each|one|a|an|every|1) ([a-z]+(?: [a-z]+)?)\b"#), !PercentWords.words(single[1]).isDisjoint(with: PercentWords.words(new.noun)) else { return nil }
            a = Amount(value: Rational(1), unit: .count(""), said: "1", noun: new.noun)
            b = known[0]
        } else { return nil }
        // The new amount is of the same kind as one of them, and not of the other.
        let kinds = [kind(a), kind(b)], own = kind(new)
        guard !own.isEmpty, !kinds[0].isEmpty || a.unit == .none, !kinds[1].isEmpty || b.unit == .none else { return nil }
        let first = !kinds[0].isDisjoint(with: own), second = !kinds[1].isDisjoint(with: own)
        guard first != second else { return nil }
        let (same, other) = first ? (a, b) : (b, a)
        guard same.value.numerator > 0, other.value.numerator > 0 else { return nil }
        guard telling.isSpent(allowing: "each|every|one|total|given|half"), asking.isSpent(allowing: "total|same|how|what|work out|find|calculate"), !telling.has(#"\bhalf\b"#), !asking.has(#"\b(?:left|more|extra|less|change|save|difference|cheaper|than|not|each|every|after|discount)\b"#), !telling.has(#"\b(?:plus|and then|first|deposit|fixed|free|off|left|more|than)\b"#) else { return nil }
        // Asked for in the other's kind: its money, its weight, its flour.
        let isMoney = kind(other) == ["£"]
        if has(#"\bhow much (?:does|do|will|would|is|are|did|money)\b|\bcost\b|\bprice\b|\bpaid\b|\bearns?\b"#, asked), !isMoney, !has(#"\b(?:weigh|need|needed|use|used|required?|hold|contain|make|flour|sugar|butter|milk|rice|paint|petrol|water)\b"#, asked) { return nil }
        if isMoney, !has(#"\b(?:cost|price|much|pay|paid|earn|charge|money|total)\b"#, asked) { return nil }
        // "2 1/2 cups of flour": the cups are what it's measured in.
        var measure = ""
        if case .count = other.unit, let cup = groups(#"^((?:tea|table|dessert)?spoons?|spoonfuls?|cups?|tins?|pints?|bags?|scoops?|sticks?|cloves?|jugs?|mugs?|glasses|packets?|slices?)(?: of)?$"#, in: other.noun)?[1], let of = groups("§ \(cup) of ([a-z]+)", in: telling.text)?[1] {
            guard !PercentWords.words(of).isDisjoint(with: PercentWords.words(asked)) else { return nil }
            measure = cup
        } else if case .count = other.unit {
            guard has(#"\bhow many\b|\bnumber of\b"#, asked), !PercentWords.words(other.noun).isDisjoint(with: PercentWords.words(asked)) else { return nil }
        }
        if case .measure(let name) = other.unit, name != "p" {
            let type = NumberQuestion.unit(name)?.kind ?? ""
            // (The flour, where the recipe's amount is of flour: what's asked for has to be the thing told.)
            let of = PercentWords.words(other.noun).union(groups(#"§ of ([a-z]+(?: [a-z]+)?)"#, in: telling.text).map { PercentWords.words($0[1]) } ?? [])
            if !of.isEmpty, has(#"\bhow much (?!does|do|will|would)([a-z]+)"#, asked) { guard !of.isDisjoint(with: PercentWords.words(asked)) else { return nil } }
            let says = ["length": #"\b(?:far|long|length|distance|thick|thickness|high|height|tall|much|metres|km|kilometres|cm|wide)\b"#, "mile": #"\b(?:far|distance|miles|long)\b"#, "mass": #"\b(?:weigh|weight|mass|heavy|much|grams|kg)\b"#, "capacity": #"\b(?:much|litres|ml|volume|many)\b"#, "time": #"\b(?:long|time|minutes|hours|seconds|days|many)\b"#][type]
            if let says { guard has(says, asked) else { return nil } }
        }
        guard let (x, y) = same.unit == new.unit || same.said == "1" ? (same.value, new.value) : PercentWords.same(same, new), let scale = y / x, let value = other.value * scale, scale != Rational(1) else { return nil }
        let one = other.value / same.value
        var steps: [Step] = []
        if same.value == Rational(1) || one == nil || (scale.isInteger && !(one.map { NumberWords.stops($0) } ?? false)) {
            steps.append(Step("Multiply", scale.isInteger ? "\(new.said) is \(said(scale)) times as many." : "", [line("\(said(other.value, other.unit)) × \(said(scale))", said(value, other.unit))])
                .hinted("Multiply up", "How many times as many is it now? Everything else goes up by the same number of times."))
        } else if let one, same.unit == new.unit {
            let single: Unit = { if case .count = same.unit { return .none } else { return same.unit } }()
            let lone = said(Rational(1), single)
            steps.append(Step(single == .none ? "Find it for one" : "Find it for \(lone.hasPrefix("1") ? "1 " + lone.dropFirst(2) : lone)", "Divide by \(said(same.value)).", [line("\(said(other.value, other.unit)) ÷ \(said(same.value))", said(one, other.unit))]))
            steps.append(Step("Multiply by \(said(new.value))", "You want it for \(new.said).", [line("\(said(one, other.unit)) × \(said(new.value))", said(value, other.unit))]))
        } else {
            steps.append(Step("Find how many times as much it is", "Divide the new amount by the old one.", [line("\(new.said) ÷ \(same.said)", said(scale))]))
            steps.append(Step("Multiply by that", "The two go up together, so scale the other by the same amount.", [line("\(said(other.value, other.unit)) × \(said(scale))", said(value, other.unit))]))
        }
        // (Money that doesn't come to whole pennies, with nothing said about rounding: something was misread.)
        if isMoney, !question.form.isRounded { guard let pence = (other.unit == .measure("p") ? Optional(value) : value * Rational(100)), pence.isInteger else { return nil } }
        var unit = measure.isEmpty ? other.unit : .measure(measure), shown = value
        if unit == .measure("p"), value.double >= 100, let pounds = value / Rational(100) { unit = .money; shown = pounds; steps.append(Step("Write it in pounds", "100p makes £1, so divide by 100.", [line(said(value, other.unit), said(pounds, .money))])) }
        guard let answer = NumberWords.answer(.exact(shown), unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told("for \(new.said)", answer, steps)
    }
}
