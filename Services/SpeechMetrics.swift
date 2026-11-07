import Foundation

struct SpeechMetricWord: Equatable, Sendable {
    let word: String
    let timestamp: Double
    let duration: Double
    let confidence: Double
    var alternatives: [String] = []
}

struct LongPause: Codable, Equatable, Sendable {
    let afterWord: String
    let seconds: Double
}

struct LowConfidenceWord: Codable, Equatable, Sendable {
    let word: String
    let confidence: Double
    let timestamp: Double
    var duration: Double? = nil
}

struct SpeechMetrics: Codable, Equatable, Sendable {
    static let longPauseThresholdSeconds = 1.5
    static let lowConfidenceThreshold = 0.5

    let speechStartSeconds: Double
    let wordsPerMinute: Int
    let averagePauseSeconds: Double?
    let longPauses: [LongPause]
    let lowConfidenceWords: [LowConfidenceWord]
    let averageConfidence: Double

    static func calculate(words: [SpeechMetricWord],
                          speechDuration: Double?,
                          averagePauseDuration: Double?) -> SpeechMetrics? {
        guard let first = words.first, let last = words.last else { return nil }
        let wordCount = words.reduce(0) { $0 + $1.word.split(whereSeparator: \.isWhitespace).count }
        let duration = speechDuration.flatMap { $0 > 0 ? $0 : nil }
            ?? (last.timestamp + last.duration - first.timestamp)
        let wordsPerMinute = duration > 0 ? Int(Double(wordCount) / duration * 60) : 0
        let longPauses = zip(words, words.dropFirst()).compactMap { previous, next in
            let seconds = next.timestamp - previous.timestamp - previous.duration
            return seconds >= longPauseThresholdSeconds
                ? LongPause(afterWord: previous.word, seconds: seconds)
                : nil
        }
        let averageConfidence = words.map(\.confidence).reduce(0, +) / Double(words.count)
        let lowConfidenceWords = averageConfidence == 0 ? [] : words.compactMap { word in
            word.confidence < lowConfidenceThreshold
                ? LowConfidenceWord(word: word.word,
                                   confidence: word.confidence,
                                   timestamp: word.timestamp,
                                   duration: word.duration)
                : nil
        }

        return SpeechMetrics(speechStartSeconds: first.timestamp,
                             wordsPerMinute: wordsPerMinute,
                             averagePauseSeconds: averagePauseDuration,
                             longPauses: longPauses,
                             lowConfidenceWords: lowConfidenceWords,
                             averageConfidence: averageConfidence)
    }
}
