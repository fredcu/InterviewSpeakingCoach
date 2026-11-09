import Foundation

struct WeakPointSummary: Equatable {
    struct GrammarGroup: Equatable, Identifiable {
        let type: GrammarIssueType
        let occurrences: [GrammarOccurrence]
        var id: GrammarIssueType { type }
        var count: Int { occurrences.count }
    }

    struct GrammarOccurrence: Equatable, Identifiable {
        let id: String
        let quote: String
        let correction: String
        let question: String
        let date: Date
    }

    struct WordCount: Equatable, Identifiable {
        let word: String
        let count: Int
        var id: String { word }
    }

    let grammar: [GrammarGroup]
    let unclearWords: [WordCount]
    let longPauseCount: Int
    let averageLongPausesPerAnswer: Double
    let pauseWords: [WordCount]

    var isEmpty: Bool {
        grammar.isEmpty && unclearWords.isEmpty && longPauseCount == 0
    }

    static func make(sessions: [InterviewSession], since: Date?) -> WeakPointSummary {
        let included = sessions.filter { session in since.map { session.startedAt >= $0 } ?? true }
        var grammar: [GrammarIssueType: [GrammarOccurrence]] = [:]
        var unclearWordCounts: [String: Int] = [:]
        var pauseWordCounts: [String: Int] = [:]
        var longPauseCount = 0
        var metricsAnswerCount = 0

        for session in included {
            for exchange in session.exchanges {
                for (index, issue) in (exchange.review?.grammarIssues ?? []).enumerated() {
                    grammar[issue.type, default: []].append(GrammarOccurrence(
                        id: "\(exchange.id.uuidString)-\(index)",
                        quote: issue.quote,
                        correction: issue.correction,
                        question: exchange.question,
                        date: exchange.askedAt
                    ))
                }

                guard let metrics = exchange.metrics else { continue }
                metricsAnswerCount += 1
                longPauseCount += metrics.longPauses.count
                for word in metrics.lowConfidenceWords {
                    count(word.word, in: &unclearWordCounts)
                }
                for pause in metrics.longPauses {
                    count(pause.afterWord, in: &pauseWordCounts)
                }
            }
        }

        var grammarGroups: [GrammarGroup] = []
        for (type, occurrences) in grammar {
            let sortedOccurrences = occurrences.sorted { lhs, rhs in
                lhs.date == rhs.date ? lhs.id < rhs.id : lhs.date > rhs.date
            }
            grammarGroups.append(GrammarGroup(type: type, occurrences: sortedOccurrences))
        }
        grammarGroups.sort { lhs, rhs in
            lhs.count == rhs.count ? lhs.type.rawValue < rhs.type.rawValue : lhs.count > rhs.count
        }

        return WeakPointSummary(grammar: grammarGroups,
                                unclearWords: words(unclearWordCounts, limit: 20),
                                longPauseCount: longPauseCount,
                                averageLongPausesPerAnswer: metricsAnswerCount == 0
                                    ? 0 : Double(longPauseCount) / Double(metricsAnswerCount),
                                pauseWords: words(pauseWordCounts, limit: 10))
    }

    private static func count(_ rawWord: String, in counts: inout [String: Int]) {
        let word = rawWord.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !word.isEmpty else { return }
        counts[word, default: 0] += 1
    }

    private static func words(_ counts: [String: Int], limit: Int) -> [WordCount] {
        var sorted: [WordCount] = []
        for (word, count) in counts {
            sorted.append(WordCount(word: word, count: count))
        }
        sorted.sort { lhs, rhs in
            lhs.count == rhs.count ? lhs.word < rhs.word : lhs.count > rhs.count
        }
        return Array(sorted.prefix(limit))
    }
}

enum WeakPointRange: String, CaseIterable, Identifiable {
    case last7Days
    case last30Days
    case all

    var id: String { rawValue }
    var title: String {
        switch self {
        case .last7Days: L("最近 7 天")
        case .last30Days: L("最近 30 天")
        case .all: L("全部")
        }
    }

    func since(now: Date = Date()) -> Date? {
        switch self {
        case .last7Days: Calendar.current.date(byAdding: .day, value: -7, to: now)
        case .last30Days: Calendar.current.date(byAdding: .day, value: -30, to: now)
        case .all: nil
        }
    }
}
