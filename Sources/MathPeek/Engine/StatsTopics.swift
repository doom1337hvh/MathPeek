import Foundation

/// Averages, tables, chances, sets and best buys, each read in a file of its own. Tried before the older readers of words, because each of these takes
/// in the whole question or none of it.
enum StatsTopics {
    private static let known = Memo<Problem?>()

    static func problem(_ text: String) -> Problem? {
        known.value(for: text) {
            if let found = read(text) { return found }
            guard text.count <= 600, Words.has(#"\bprobability\b|\bsample\b|\bmean\b|\bquartiles?\b|\bhistogram\b|\bdigits?\b|\bcards\b|\boutcomes\b|\bfactors of\b|\bmultiples of\b|\b(?:prime|square|cube|even|odd|whole|triangular) numbers\b"#, text), let same = Reworded.plain(text), var found = read(same.text) else { return nil }
            found.lead = same.steps + found.lead; found.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return found
        }
    }

    private static func read(_ text: String) -> Problem? {
        guard text.count <= 1200 else { return nil }
        for kind in [FrequencyTables.problem, LabelTables.problem, StemLeaf.problem, OrderedLists.problem, DataLists.problem, MeanGroups.problem, SampleSpaces.problem, ChanceRules.problem, ChanceTimes.problem, TwoBags.problem, EventAlgebra.problem, VennSets.problem, SampleWords.problem, TwoWayTables.problem, GroupShares.problem, KindCounts.problem, BestBuys.problem, PayAndPrices.problem, Shopping.problem, UnknownCounts.problem, NamedLines.problem] {
            if let problem = kind(text), let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty { return problem }
        }
        return nil
    }
}
