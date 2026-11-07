import Foundation

struct PronunciationSentence: Equatable, Identifiable {
    let text: String
    let sourceQuestion: String?

    var id: String { "\(sourceQuestion ?? "")\u{0}\(text)" }
}

struct PronunciationWordMatch: Equatable {
    let word: String
    let matches: Bool
}

enum PronunciationPractice {
    static let fallbackSentences = [
        PronunciationSentence(text: "I was responsible for inventory planning and replenishment.", sourceQuestion: nil),
        PronunciationSentence(text: "I worked with suppliers to improve product availability.", sourceQuestion: nil),
        PronunciationSentence(text: "I used stock data to identify inventory risks.", sourceQuestion: nil),
        PronunciationSentence(text: "I collaborated with stores and supply chain teams.", sourceQuestion: nil),
        PronunciationSentence(text: "I balanced product availability, working capital, and service levels.", sourceQuestion: nil)
    ]

    static func sentences(from questionBank: [QuestionBankItem]) -> [PronunciationSentence] {
        var result: [PronunciationSentence] = []
        for item in questionBank {
            for sentence in splitSentences(item.modelAnswer) where (6...30).contains(wordCount(sentence)) {
                result.append(PronunciationSentence(text: sentence, sourceQuestion: item.question))
            }
        }
        return result.isEmpty ? fallbackSentences : result
    }

    static func splitSentences(_ text: String) -> [String] {
        var sentences: [String] = []
        var start = text.startIndex
        for index in text.indices {
            let punctuation = text[index]
            guard punctuation == "." || punctuation == "?" || punctuation == "!" else { continue }
            let end = text.index(after: index)
            guard end == text.endIndex || text[end].isWhitespace else { continue }
            if punctuation == ".", isAbbreviation(at: index, in: text) { continue }
            let sentence = text[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty { sentences.append(sentence) }
            start = end
        }
        let remainder = text[start...].trimmingCharacters(in: .whitespacesAndNewlines)
        if !remainder.isEmpty { sentences.append(remainder) }
        return sentences
    }

    static func choices(from sentences: [PronunciationSentence], excluding current: String?) -> [PronunciationSentence] {
        let alternatives = sentences.filter { $0.text != current }
        return alternatives.isEmpty ? sentences : alternatives
    }

    static func choose(from sentences: [PronunciationSentence], at index: Int) -> PronunciationSentence? {
        guard !sentences.isEmpty else { return nil }
        let safeIndex = ((index % sentences.count) + sentences.count) % sentences.count
        return sentences[safeIndex]
    }

    static func refreshedSentence(current: PronunciationSentence,
                                  from sentences: [PronunciationSentence],
                                  at index: Int) -> PronunciationSentence {
        let available = sentences.isEmpty ? fallbackSentences : sentences
        guard !available.contains(where: { $0.text == current.text }) else { return current }
        return choose(from: available, at: index) ?? fallbackSentences[0]
    }

    static func feedbackRequest(for attempt: PronunciationAttempt) -> PronunciationFeedbackRequest {
        PronunciationFeedbackRequest(target: attempt.target,
                                     transcript: attempt.transcript,
                                     mismatchedWords: attempt.mismatchedWords,
                                     metrics: attempt.metrics)
    }

    static func compare(target: String, transcript: String) -> [PronunciationWordMatch] {
        let targetWords = tokens(in: target)
        let aligned = alignedTranscriptIndices(targetWords: targetWords.map(\.normalized),
                                               spokenWords: tokens(in: transcript).map(\.normalized))
        return targetWords.enumerated().map { index, word in
            PronunciationWordMatch(word: word.original, matches: aligned[index] != nil)
        }
    }

    static func alignedTranscriptIndices(targetWords: [String], spokenWords: [String]) -> [Int?] {
        let rows = targetWords.count + 1
        let columns = spokenWords.count + 1
        var lengths = Array(repeating: Array(repeating: 0, count: columns), count: rows)
        if !targetWords.isEmpty && !spokenWords.isEmpty {
            for row in 1..<rows {
                for column in 1..<columns {
                    if targetWords[row - 1] == spokenWords[column - 1] {
                        lengths[row][column] = lengths[row - 1][column - 1] + 1
                    } else {
                        lengths[row][column] = max(lengths[row - 1][column], lengths[row][column - 1])
                    }
                }
            }
        }

        var matches = Array<Int?>(repeating: nil, count: targetWords.count)
        var row = targetWords.count
        var column = spokenWords.count
        while row > 0 && column > 0 {
            if targetWords[row - 1] == spokenWords[column - 1] {
                matches[row - 1] = column - 1
                row -= 1
                column -= 1
            } else if lengths[row - 1][column] >= lengths[row][column - 1] {
                row -= 1
            } else {
                column -= 1
            }
        }
        return matches
    }

    private static func isAbbreviation(at index: String.Index, in text: String) -> Bool {
        let prefix = text[..<index]
        let token = prefix.split(whereSeparator: \.isWhitespace).last?.lowercased() ?? ""
        return token == "mr" || token == "dr" || token.hasSuffix("e.g") || token.hasSuffix("i.e")
    }

    static func tokens(in text: String) -> [(original: String, normalized: String)] {
        var result: [(original: String, normalized: String)] = []
        for part in text.split(whereSeparator: \.isWhitespace) {
            let original = String(part)
            let normalized = original.trimmingCharacters(in: .punctuationCharacters).lowercased()
            if !normalized.isEmpty { result.append((original, normalized)) }
        }
        return result
    }

    private static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }
}

struct PronunciationAttempt: Identifiable {
    let id = UUID()
    let target: String
    let transcript: String
    let mismatchedWords: [String]
    let recordingFilename: String?
    let metrics: SpeechMetrics?
    let wordMatches: [PronunciationWordMatch]
    var feedback: String?
    var feedbackError: String?
    var isLoadingFeedback = true
}

struct PronunciationFeedbackRequest: Equatable {
    let target: String
    let transcript: String
    let mismatchedWords: [String]
    let metrics: SpeechMetrics?
}
