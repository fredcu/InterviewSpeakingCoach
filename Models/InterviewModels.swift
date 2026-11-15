import Foundation

struct InterviewSession: Codable, Identifiable {
    var id: UUID = UUID()
    var startedAt: Date = Date()
    var finishedAt: Date?
    var jobTitle: String
    /// The job this session belongs to; older records have no value.
    var jobID: UUID? = nil
    var strictMode: Bool
    var targetQuestions: Int
    var exchanges: [InterviewExchange] = []

    /// Questions answered, not counting re-answers of an earlier question.
    var answeredQuestionCount: Int { exchanges.filter { $0.isRetry != true }.count }
}

struct QuestionBankItem: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var question: String
    var modelAnswer: String
}

enum ModelAnswerSource: String, Codable, Equatable {
    case bank
    case generated
}

enum InterviewQuestionSource: Equatable {
    case followUp(String)
    case bank(QuestionBankItem)
    case model(String)
    case fallback(String)
}

struct InitialQuestionSelection: Equatable {
    let question: String?
    let bankItem: QuestionBankItem?
    let remainingBankQuestions: [QuestionBankItem]
}

struct PendingNextQuestion: Equatable {
    let question: String
    let bankItem: QuestionBankItem?
}

struct QuestionBankMergeResult: Equatable {
    let items: [QuestionBankItem]
    let added: Int
    let updated: Int
}

enum QuestionBankMarkdown {
    static func parse(_ text: String) -> [QuestionBankItem] {
        let normalized = DocumentTextImporter.normalizeText(text)
        var entries: [(String, [String])] = []
        var question: String?
        var answer: [String] = []

        for line in normalized.components(separatedBy: "\n") {
            if let heading = questionHeading(in: line) {
                if let question { entries.append((question, answer)) }
                question = heading
                answer = []
            } else if line.hasPrefix("# ") {
                // A level-1 heading is the document title: it ends the current question and is
                // never part of an answer.
                if let question { entries.append((question, answer)) }
                question = nil
                answer = []
            } else if question != nil {
                answer.append(line)
            }
        }
        if let question { entries.append((question, answer)) }

        return entries.compactMap { question, answer in
            guard !question.isEmpty else { return nil }
            return QuestionBankItem(question: question,
                                    modelAnswer: answer.joined(separator: "\n")
                                        .trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// `## `, `### ` and `#### ` all start a question; `# ` is the document title.
    private static func questionHeading(in line: String) -> String? {
        for marker in ["#### ", "### ", "## "] where line.hasPrefix(marker) {
            return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    static func render(_ items: [QuestionBankItem]) -> String {
        items.map { "## \($0.question)\n\n\($0.modelAnswer)" }.joined(separator: "\n\n") + (items.isEmpty ? "" : "\n")
    }

    static func merge(_ imported: [QuestionBankItem], into existing: [QuestionBankItem]) -> QuestionBankMergeResult {
        var items = existing
        var added = 0
        var updated = 0
        for item in imported {
            let key = item.question.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let index = items.firstIndex(where: {
                $0.question.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
            }) {
                items[index].modelAnswer = item.modelAnswer
                updated += 1
            } else {
                items.append(item)
                added += 1
            }
        }
        return QuestionBankMergeResult(items: items, added: added, updated: updated)
    }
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
    var modelAnswer: String? = nil
    var modelAnswerSource: ModelAnswerSource? = nil
    var modelAnswerShown: Bool? = nil
    var isRetry: Bool? = nil

    var wordsPerMinute: Int {
        if let metrics { return metrics.wordsPerMinute }
        guard durationSeconds > 1 else { return 0 }
        let count = transcript.split(whereSeparator: \.isWhitespace).count
        return Int((Double(count) / durationSeconds) * 60)
    }
}

enum InterviewAnswerNumbering {
    static func prefixes(for exchanges: [InterviewExchange]) -> [String] {
        var questionNumber = 0
        var retryNumber = 0
        var prefixes: [String] = []
        for exchange in exchanges {
            if exchange.isRetry == true {
                retryNumber += 1
                prefixes.append(L("Q\(questionNumber) · 重答 \(retryNumber)"))
            } else {
                questionNumber += 1
                retryNumber = 0
                prefixes.append("Q\(questionNumber)")
            }
        }
        return prefixes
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
    var misheardWords: [MisheardWord] = []
    var notes: String?
    var suggestedAnswer: String?
    var nextQuestion: String?
    var isFollowUp: Bool?

    private enum CodingKeys: String, CodingKey {
        case relevance, specificity, structure, grammar, fluency, clarity, grammarIssues, misheardWords
        case notes, suggestedAnswer, nextQuestion, isFollowUp
    }

    var dimensions: [(String, Int)] {
        [
            (L("岗位相关性"), relevance),
            (L("具体证据"), specificity),
            (L("回答结构"), structure),
            (L("语法时态"), grammar),
            (L("表达流利度"), fluency),
            (L("语音清晰度"), clarity)
        ].compactMap { label, score in score.map { (label, min(5, max(1, $0))) } }
    }
}

struct MisheardWord: Codable, Equatable {
    var heard: String
    var intended: String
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
        misheardWords = (try? values.decode([LossyDecodable<MisheardWord>].self, forKey: .misheardWords))?
            .compactMap(\.value) ?? []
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

    var displayName: String {
        switch self {
        case .past_tense: L("过去时")
        case .agreement: L("主谓一致")
        case .article: L("冠词")
        case .preposition: L("介词")
        case .other: L("其他")
        }
    }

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
    var words: [SpeechMetricWord] = []
    var modelAnswer: String? = nil
    var modelAnswerSource: ModelAnswerSource? = nil
    var modelAnswerShown: Bool? = nil
}

enum CoachPhase: Equatable {
    case idle, connecting, ready, recording, evaluating, reviewed, finished, failed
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
