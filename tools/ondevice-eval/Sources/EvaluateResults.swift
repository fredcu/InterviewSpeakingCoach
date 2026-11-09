import Foundation

struct EvaluateSample: Codable {
    var fixtureID: Int
    var pair: String
    var length: String
    var tier: String
    /// 1 or 2: every item is generated twice for the stability figures.
    var run: Int
    var hasNext: Bool
    var hasMetrics: Bool
    var jobDescriptionCharacters: Int
    var resumeCharacters: Int
    var transcriptCharacters: Int
    var earlierTurns: Int
    var systemPrompt: String
    var userPrompt: String
    var output: String
    var error: String?
    var ttftSeconds: Double?
    var totalSeconds: Double
    var promptTokens: Int?
    var completionTokens: Int?
    var physFootprintBytes: UInt64
    var downloadInProgress: Bool
    var checks: EvaluateCheckDetail?
}

struct EvaluateTaskRun: Codable {
    var candidate: String
    var displayName: String
    var kind: String
    var repoID: String?
    var revision: String?
    var task: String = "evaluate"
    var generatedAt: String
    var coldLoadSeconds: Double?
    var loadError: String?
    var warmupSeconds: Double?
    var thinkingControl: String?
    var parameters: String
    var samples: [EvaluateSample]
    var summary: EvaluateSummary?
}

struct ScoreStat: Codable {
    var count: Int
    var mean: Double?
    var standardDeviation: Double?
}

struct PairOrdering: Codable {
    var comparisons: Int
    /// Wins counted as 1, ties as 0.5.
    var wins: Double
    var rate: Double?
}

struct StabilityBlock: Codable {
    var itemCount: Int
    var meanAbsoluteTotalDiff: Double?
    var withinOneRate: Double?
}

struct TimingBlock: Codable {
    var itemCount: Int
    var promptTokensMedian: Double?
    var promptTokensMax: Double?
    var ttftMedianSeconds: Double?
    var ttftP95Seconds: Double?
    var totalMedianSeconds: Double?
    var totalP95Seconds: Double?
    var outputTokensPerSecondMedian: Double?
    var peakFootprintBytes: UInt64
}

struct EvaluateSummary: Codable {
    var sampleCount: Int
    var itemCount: Int
    var parsePassRate: Double?
    /// Per check name (3.7 checks 1–7) pass rate over all generations.
    var checkPassRates: [String: Double]
    var failureCounts: [String: Int]
    var inventedNumberFixtures: [Int]
    var coreScoreByTier: [String: ScoreStat]
    var pairing: [String: PairOrdering]
    var stability: StabilityBlock
    var ordinary: TimingBlock
    var longest: TimingBlock
    var samplesWithDownloadInProgress: Int
    var ttftMedianWithDownload: Double?
    var ttftMedianWithoutDownload: Double?
}

enum EvaluateSummaryBuilder {
    static let checkNames = ["解析", "分数范围", "语法问题", "下一个问题", "建议回答数字", "点评", "未截断"]

    static func build(_ samples: [EvaluateSample]) -> EvaluateSummary {
        let valid = samples.filter { $0.checks != nil }
        let parseRate = valid.isEmpty ? nil : ratio(valid.filter { $0.checks?.parse == true }.count, valid.count)

        var checkPassRates: [String: Double] = [:]
        let checks: [(String, KeyPath<EvaluateCheckDetail, Bool>)] = [
            ("解析", \EvaluateCheckDetail.parse),
            ("分数范围", \.scoresValid),
            ("语法问题", \.grammarIssuesValid),
            ("下一个问题", \.nextQuestionValid),
            ("建议回答数字", \.noInventedNumbers),
            ("点评", \.notesClean),
            ("未截断", \.notTruncated)
        ]
        for (name, check) in checks {
            // V3 does not ask for two of the fields, so those checks do not apply there.
            let applicable = valid.filter { !(($0.checks?.notApplicable) ?? []).contains(name) }
            let passing = applicable.filter { $0.checks?[keyPath: check] == true }.count
            checkPassRates[name] = applicable.isEmpty ? nil : ratio(passing, applicable.count)
        }

        var failureCounts: [String: Int] = [:]
        var inventedFixtures: [Int] = []
        for sample in valid {
            for failure in sample.checks?.failures ?? [] {
                failureCounts[failure, default: 0] += 1
            }
            if sample.checks?.noInventedNumbers == false, !inventedFixtures.contains(sample.fixtureID) {
                inventedFixtures.append(sample.fixtureID)
            }
        }

        let firstRuns = valid.filter { $0.run == 1 }
        var tierSums: [String: [Int]] = [:]
        for sample in firstRuns {
            guard let sum = sample.checks?.review?.coreScoreSum else { continue }
            tierSums[sample.tier, default: []].append(sum)
        }
        let coreByTier = tierSums.mapValues { values in
            ScoreStat(count: values.count,
                      mean: Statistics.mean(values.map(Double.init)),
                      standardDeviation: Statistics.standardDeviation(values.map(Double.init)))
        }

        let pairing = ["strong>weak": pairOrdering(tierSums, "strong", "weak"),
                       "strong>mid": pairOrdering(tierSums, "strong", "mid"),
                       "mid>weak": pairOrdering(tierSums, "mid", "weak")]

        let byItem = Dictionary(grouping: valid.filter { $0.checks?.review?.coreScoreSum != nil },
                                by: \.fixtureID)
        var diffs: [Double] = []
        var withinOne = 0
        for (_, runs) in byItem {
            let sums = runs.prefix(2).compactMap { $0.checks?.review?.coreScoreSum }
            guard sums.count == 2 else { continue }
            let diff = abs(sums[0] - sums[1])
            diffs.append(Double(diff))
            if diff <= 1 { withinOne += 1 }
        }
        let stability = StabilityBlock(itemCount: diffs.count,
                                       meanAbsoluteTotalDiff: diffs.isEmpty ? nil : diffs.reduce(0, +) / Double(diffs.count),
                                       withinOneRate: diffs.isEmpty ? nil : ratio(withinOne, diffs.count))

        let withDownload = valid.filter { $0.downloadInProgress }.compactMap(\.ttftSeconds)
        let withoutDownload = valid.filter { !$0.downloadInProgress }.compactMap(\.ttftSeconds)

        return EvaluateSummary(sampleCount: samples.count,
                               itemCount: Set(valid.map(\.fixtureID)).count,
                               parsePassRate: parseRate,
                               checkPassRates: checkPassRates,
                               failureCounts: failureCounts,
                               inventedNumberFixtures: inventedFixtures.sorted(),
                               coreScoreByTier: coreByTier,
                               pairing: pairing,
                               stability: stability,
                               ordinary: timing(firstRuns.filter { $0.length == "ordinary" }),
                               longest: timing(firstRuns.filter { $0.length == "longest" }),
                               samplesWithDownloadInProgress: withDownload.count,
                               ttftMedianWithDownload: Statistics.median(withDownload),
                               ttftMedianWithoutDownload: Statistics.median(withoutDownload))
    }

    private static func timing(_ samples: [EvaluateSample]) -> TimingBlock {
        let finished = samples.filter { $0.error == nil }
        let promptTokens = finished.compactMap { $0.promptTokens.map(Double.init) }
        let ttfts = finished.compactMap(\.ttftSeconds)
        let totals = finished.map(\.totalSeconds)
        let speeds = finished.compactMap { sample -> Double? in
            guard let tokens = sample.completionTokens, sample.totalSeconds > 0 else { return nil }
            return Double(tokens) / sample.totalSeconds
        }
        return TimingBlock(itemCount: finished.count,
                           promptTokensMedian: Statistics.median(promptTokens),
                           promptTokensMax: promptTokens.max(),
                           ttftMedianSeconds: Statistics.median(ttfts),
                           ttftP95Seconds: Statistics.percentile(ttfts, 95),
                           totalMedianSeconds: Statistics.median(totals),
                           totalP95Seconds: Statistics.percentile(totals, 95),
                           outputTokensPerSecondMedian: Statistics.median(speeds),
                           peakFootprintBytes: samples.map(\.physFootprintBytes).max() ?? 0)
    }

    private static func pairOrdering(_ sums: [String: [Int]], _ better: String, _ worse: String) -> PairOrdering {
        let betterScores = sums[better] ?? []
        let worseScores = sums[worse] ?? []
        guard !betterScores.isEmpty, !worseScores.isEmpty else {
            return PairOrdering(comparisons: 0, wins: 0, rate: nil)
        }
        var wins = 0.0
        for lhs in betterScores {
            for rhs in worseScores {
                if lhs > rhs { wins += 1 } else if lhs == rhs { wins += 0.5 }
            }
        }
        let comparisons = betterScores.count * worseScores.count
        return PairOrdering(comparisons: comparisons, wins: wins, rate: wins / Double(comparisons))
    }

    private static func ratio(_ part: Int, _ total: Int) -> Double? {
        total == 0 ? nil : Double(part) / Double(total)
    }
}
