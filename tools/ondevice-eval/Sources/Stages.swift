import Foundation

// MARK: - Stage A → B gate (3.2)

enum StageAPolicy {
    static let wordCardThreshold = 0.95
    static let textCheckThreshold = 0.90
    /// The two text tasks stage A has to clear before a candidate may be scored.
    static let textTasks: [EvalTask] = [.pronunciationFeedback, .wordDrillFeedback]

    struct Decision: Codable {
        var candidate: String
        var entersStageB: Bool
        var forced: Bool
        var wordCardFirstPassRate: Double?
        var textCheckPassRates: [String: Double]
        var reasons: [String]
    }

    /// Mechanical: `wordCard` first-pass ≥ 95% and both text-task check pass rates ≥ 90%.
    /// The three candidates listed in 3.2 enter stage B regardless.
    static func decide(candidate: Candidate,
                       wordCardFirstPassRate: Double?,
                       textCheckPassRates: [EvalTask: Double]) -> Decision {
        var reasons: [String] = []
        var clearsThresholds = true

        if let rate = wordCardFirstPassRate {
            if rate >= wordCardThreshold {
                reasons.append("wordCard 一次通过率 \(percent(rate)) ≥ 95%")
            } else {
                reasons.append("wordCard 一次通过率 \(percent(rate)) < 95%")
                clearsThresholds = false
            }
        } else {
            reasons.append("wordCard 没有数据")
            clearsThresholds = false
        }

        for task in textTasks {
            guard let rate = textCheckPassRates[task] else {
                reasons.append("\(task.rawValue) 没有数据")
                clearsThresholds = false
                continue
            }
            if rate >= textCheckThreshold {
                reasons.append("\(task.rawValue) 检查通过率 \(percent(rate)) ≥ 90%")
            } else {
                reasons.append("\(task.rawValue) 检查通过率 \(percent(rate)) < 90%")
                clearsThresholds = false
            }
        }

        if candidate.alwaysEntersStageB {
            reasons.append("3.2 规定该候选无论如何进入阶段 B")
            return Decision(candidate: candidate.id,
                            entersStageB: true,
                            forced: true,
                            wordCardFirstPassRate: wordCardFirstPassRate,
                            textCheckPassRates: named(textCheckPassRates),
                            reasons: reasons)
        }
        return Decision(candidate: candidate.id,
                        entersStageB: clearsThresholds,
                        forced: false,
                        wordCardFirstPassRate: wordCardFirstPassRate,
                        textCheckPassRates: named(textCheckPassRates),
                        reasons: reasons)
    }

    private static func named(_ rates: [EvalTask: Double]) -> [String: Double] {
        Dictionary(uniqueKeysWithValues: rates.map { ($0.key.rawValue, $0.value) })
    }

    private static func percent(_ rate: Double) -> String {
        String(format: "%.1f%%", rate * 100)
    }
}

// MARK: - Stage C ranking (3.2)

struct StageCScore: Codable {
    var candidate: String
    var jsonParseRate: Double
    var strongVsWeakOrdering: Double
    var approxGigabytes: Double
    var rank: Int = 0
    var reason: String = ""
}

enum StageCRanking {
    /// JSON first-parse rate, then strong-vs-weak paired ordering, then the smaller download.
    static func rank(_ scores: [StageCScore]) -> [StageCScore] {
        let sorted = scores.sorted { lhs, rhs in
            if lhs.jsonParseRate != rhs.jsonParseRate { return lhs.jsonParseRate > rhs.jsonParseRate }
            if lhs.strongVsWeakOrdering != rhs.strongVsWeakOrdering {
                return lhs.strongVsWeakOrdering > rhs.strongVsWeakOrdering
            }
            if lhs.approxGigabytes != rhs.approxGigabytes { return lhs.approxGigabytes < rhs.approxGigabytes }
            return lhs.candidate < rhs.candidate
        }
        return sorted.enumerated().map { index, score in
            var score = score
            score.rank = index + 1
            score.reason = "解析率 \(String(format: "%.1f%%", score.jsonParseRate * 100))"
                + "，strong/weak 配对 \(String(format: "%.1f%%", score.strongVsWeakOrdering * 100))"
                + "，\(String(format: "%.2f", score.approxGigabytes)) GB"
            return score
        }
    }

    static func topTwo(_ scores: [StageCScore], candidates: [Candidate]) -> [Candidate] {
        rank(scores).prefix(2).compactMap { score in
            candidates.first { $0.id == score.candidate }
        }
    }
}
