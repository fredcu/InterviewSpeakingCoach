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

struct InterviewExchange: Codable, Identifiable {
    var id: UUID = UUID()
    var askedAt: Date = Date()
    var question: String
    var transcript: String
    var recordingFilename: String?
    var durationSeconds: Double
    var review: CoachReview?

    var wordsPerMinute: Int {
        guard durationSeconds > 1 else { return 0 }
        let count = transcript.split(whereSeparator: \.isWhitespace).count
        return Int((Double(count) / durationSeconds) * 60)
    }
}

struct CoachReview: Codable {
    var relevance: Int?
    var specificity: Int?
    var structure: Int?
    var grammar: Int?
    var notes: String?
    var suggestedAnswer: String?
    var nextQuestion: String?
    var isFollowUp: Bool?

    var dimensions: [(String, Int)] {
        [
            ("岗位相关性", relevance),
            ("具体证据", specificity),
            ("回答结构", structure),
            ("语法时态", grammar)
        ].compactMap { label, score in score.map { (label, min(5, max(1, $0))) } }
    }
}

struct RecordedAnswer {
    var transcript: String
    var recordingFilename: String?
    var durationSeconds: Double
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
