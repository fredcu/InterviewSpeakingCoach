import Foundation

struct Sample: Codable {
    var fixtureID: Int
    var systemPrompt: String
    var userPrompt: String
    var output: String
    var error: String?
    var ttftSeconds: Double?
    var totalSeconds: Double
    var promptTokens: Int?
    var completionTokens: Int?
    var speed: Double?
    var speedUnit: String?
    var physFootprintBytes: UInt64
    var availableMemoryBytes: UInt64?
    var textCheck: CheckResult?
    var wordCardCheck: WordCardCheck?
}

struct TaskSummary: Codable {
    var sampleCount: Int
    var wordCardParsePassRate: Double?
    var wordCardCleanRate: Double?
    var textCheckPassRate: Double?
    var failedChecks: [String: Int]
    var ttftMedianSeconds: Double?
    var ttftP95Seconds: Double?
    var totalMedianSeconds: Double?
    var totalP95Seconds: Double?
    var speedMedian: Double?
    var speedUnit: String?
    var peakFootprintBytes: UInt64
}

struct TaskRun: Codable {
    var candidate: String
    var displayName: String
    var kind: String
    var repoID: String?
    var revision: String?
    var task: String
    var generatedAt: String
    var coldLoadSeconds: Double?
    var loadError: String?
    var warmupSeconds: Double?
    var samples: [Sample]
    var summary: TaskSummary?
}

struct GenerationOutput {
    var text: String
    var ttftSeconds: Double?
    var totalSeconds: Double
    var promptTokens: Int?
    var completionTokens: Int?
    /// Only set when the generation restored a saved prefix cache (3.10 V1).
    var cacheRestoreSeconds: Double? = nil
}

enum SummaryBuilder {
    static func build(_ samples: [Sample]) -> TaskSummary {
        let wordCardSamples = samples.filter { $0.wordCardCheck != nil }
        let parsePass = wordCardSamples.isEmpty ? nil : Double(wordCardSamples.filter {
            $0.wordCardCheck?.parsePassed == true
        }.count) / Double(wordCardSamples.count)
        let cleanRate = wordCardSamples.isEmpty ? nil : Double(wordCardSamples.filter {
            $0.wordCardCheck?.clean == true
        }.count) / Double(wordCardSamples.count)

        var failureCounts: [String: Int] = [:]
        for sample in samples {
            for failure in sample.textCheck?.failures ?? [] {
                failureCounts[failure, default: 0] += 1
            }
        }

        let textSamples = samples.filter { $0.textCheck != nil }
        let checkPassRate = textSamples.isEmpty ? nil : Double(textSamples.filter {
            $0.textCheck?.pass == true
        }.count) / Double(textSamples.count)

        let ttfts = samples.compactMap(\.ttftSeconds)
        let totals = samples.map(\.totalSeconds)
        let speeds = samples.compactMap(\.speed)
        let unit = samples.compactMap(\.speedUnit).first

        return TaskSummary(sampleCount: samples.count,
                           wordCardParsePassRate: parsePass,
                           wordCardCleanRate: cleanRate,
                           textCheckPassRate: checkPassRate,
                           failedChecks: failureCounts,
                           ttftMedianSeconds: Statistics.median(ttfts),
                           ttftP95Seconds: Statistics.percentile(ttfts, 95),
                           totalMedianSeconds: Statistics.median(totals),
                           totalP95Seconds: Statistics.percentile(totals, 95),
                           speedMedian: Statistics.median(speeds),
                           speedUnit: unit,
                           peakFootprintBytes: samples.map(\.physFootprintBytes).max() ?? 0)
    }
}
