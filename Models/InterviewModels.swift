import Foundation

struct InterviewSession: Codable, Identifiable {
    var id: UUID = UUID()
    var startedAt: Date = Date()
    var finishedAt: Date?
    var jobTitle: String
    var strictMode: Bool
    var targetQuestions: Int
    var exchanges: [InterviewExchange] = []
}

struct InterviewExchange: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var askedAt: Date = Date()
    var question: String
    var transcript: String
    var recordingFilename: String?
    var durationSeconds: Double
    var review: CoachReview?
    var metrics: SpeechMetrics? = nil

    var wordsPerMinute: Int {
        if let metrics { return metrics.wordsPerMinute }
        guard durationSeconds > 1 else { return 0 }
        let count = transcript.split(whereSeparator: \.isWhitespace).count
        return Int((Double(count) / durationSeconds) * 60)
    }
}

struct CoachReview: Codable, Equatable {
    var relevance: Int?
    var specificity: Int?
    var structure: Int?
    var grammar: Int?
    var fluency: Int? = nil
    var clarity: Int? = nil
    var grammarIssues: [GrammarIssue]? = nil
    var notes: String?
    var suggestedAnswer: String?
    var nextQuestion: String?
    var isFollowUp: Bool?

    private enum CodingKeys: String, CodingKey {
        case relevance, specificity, structure, grammar, fluency, clarity, grammarIssues
        case notes, suggestedAnswer, nextQuestion, isFollowUp
    }

    var dimensions: [(String, Int)] {
        [
            ("岗位相关性", relevance),
            ("具体证据", specificity),
            ("回答结构", structure),
            ("语法时态", grammar),
            ("表达流利度", fluency),
            ("语音清晰度", clarity)
        ].compactMap { label, score in score.map { (label, min(5, max(1, $0))) } }
    }
}

extension CoachReview {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        relevance = try values.decodeIfPresent(Int.self, forKey: .relevance)
        specificity = try values.decodeIfPresent(Int.self, forKey: .specificity)
        structure = try values.decodeIfPresent(Int.self, forKey: .structure)
        grammar = try values.decodeIfPresent(Int.self, forKey: .grammar)
        fluency = try values.decodeIfPresent(Int.self, forKey: .fluency)
        clarity = try values.decodeIfPresent(Int.self, forKey: .clarity)
        grammarIssues = (try? values.decode([LossyDecodable<GrammarIssue>].self, forKey: .grammarIssues))?
            .compactMap(\.value)
        notes = try values.decodeIfPresent(String.self, forKey: .notes)
        suggestedAnswer = try values.decodeIfPresent(String.self, forKey: .suggestedAnswer)
        nextQuestion = try values.decodeIfPresent(String.self, forKey: .nextQuestion)
        isFollowUp = try values.decodeIfPresent(Bool.self, forKey: .isFollowUp)
    }
}

private struct LossyDecodable<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

struct GrammarIssue: Codable, Equatable {
    var quote: String
    var correction: String
    var type: GrammarIssueType
}

enum GrammarIssueType: String, Codable, Equatable {
    case past_tense, agreement, article, preposition, other

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self = Self(rawValue: try container.decode(String.self)) ?? .other
    }
}

struct RecordedAnswer {
    var transcript: String
    var recordingFilename: String?
    var durationSeconds: Double
    var metrics: SpeechMetrics? = nil
}

enum CoachPhase: Equatable {
    case idle, connecting, ready, recording, evaluating, finished, failed
}

struct ModelSummary: Decodable {
    var data: [ModelInfo]
    struct ModelInfo: Decodable { var id: String }
}

struct CompletionResult: Decodable {
    var choices: [Choice]
    struct Choice: Decodable {
        var message: Message
        struct Message: Decodable { var content: String? }
    }
}
