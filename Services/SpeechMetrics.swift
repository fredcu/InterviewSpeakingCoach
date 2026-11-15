import Foundation

struct SpeechMetricWord: Equatable, Sendable {
    let word: String
    let timestamp: Double
    let duration: Double
    let confidence: Double
    var alternatives: [String] = []
}

struct SpeechTranscriptAssembly: Equatable, Sendable {
    private let finalizedText: String
    private let currentText: String
    private let finalizedWords: [SpeechMetricWord]
    private let currentWords: [SpeechMetricWord]

    init() {
        finalizedText = ""
        currentText = ""
        finalizedWords = []
        currentWords = []
    }

    private init(finalizedText: String,
                 currentText: String,
                 finalizedWords: [SpeechMetricWord],
                 currentWords: [SpeechMetricWord]) {
        self.finalizedText = finalizedText
        self.currentText = currentText
        self.finalizedWords = finalizedWords
        self.currentWords = currentWords
    }

    var transcript: String { Self.join(finalizedText, currentText) }
    var finalWords: [SpeechMetricWord] { finalizedWords }

    func updating(text: String,
                  isFinal: Bool,
                  segments: [SpeechMetricWord]) -> SpeechTranscriptAssembly {
        guard !text.isEmpty || !segments.isEmpty else { return self }

        var completedText = finalizedText
        var liveText = currentText
        var completedWords = finalizedWords
        var liveWords = currentWords

        if Self.startsNewSentence(text: text, currentText: liveText) {
            completedText = Self.join(completedText, liveText)
            completedWords.append(contentsOf: liveWords)
            liveText = ""
            liveWords = []
        }

        if !text.isEmpty { liveText = text }
        if !segments.isEmpty { liveWords = segments }

        if isFinal {
            completedText = Self.join(completedText, liveText)
            completedWords.append(contentsOf: liveWords)
            liveText = ""
            liveWords = []
        }

        return SpeechTranscriptAssembly(finalizedText: completedText,
                                        currentText: liveText,
                                        finalizedWords: completedWords,
                                        currentWords: liveWords)
    }

    private static func startsNewSentence(text: String, currentText: String) -> Bool {
        let oldCount = currentText.split(whereSeparator: \.isWhitespace).count
        let newCount = text.split(whereSeparator: \.isWhitespace).count
        return !text.isEmpty && oldCount >= 3 && newCount * 2 <= oldCount
    }

    private static func join(_ first: String, _ second: String) -> String {
        guard !first.isEmpty else { return second }
        guard !second.isEmpty else { return first }
        return "\(first) \(second)"
    }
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

    static func calculate(words: [SpeechMetricWord]) -> SpeechMetrics? {
        guard let first = words.first, let last = words.last else { return nil }
        let wordCount = words.reduce(0) { $0 + $1.word.split(whereSeparator: \.isWhitespace).count }
        var reliableWords: [SpeechMetricWord] = []
        for (index, word) in words.enumerated() {
            guard index == 0 || word.timestamp > 0 else { continue }
            if let previous = reliableWords.last,
               word.timestamp < previous.timestamp + previous.duration {
                continue
            }
            reliableWords.append(word)
        }
        let timedWords = reliableWords.isEmpty ? words : reliableWords
        let timedFirst = timedWords.first ?? first
        let timedLast = timedWords.last ?? last
        let duration = timedLast.timestamp + timedLast.duration - timedFirst.timestamp
        let wordsPerMinute = duration > 0 ? Int(Double(wordCount) / duration * 60) : 0
        let pauses = zip(timedWords, timedWords.dropFirst()).compactMap { previous, next -> Double? in
            let seconds = next.timestamp - previous.timestamp - previous.duration
            // shortcut: ignore sub-millisecond floating-point noise; revisit if Speech timestamps gain finer precision.
            return seconds > 0.001 ? seconds : nil
        }
        let longPauses = zip(timedWords, timedWords.dropFirst()).compactMap { previous, next in
            let seconds = next.timestamp - previous.timestamp - previous.duration
            return seconds >= longPauseThresholdSeconds
                ? LongPause(afterWord: previous.word, seconds: seconds)
                : nil
        }
        let knownConfidenceWords = words.filter { $0.confidence > 0 }
        let averageConfidence = knownConfidenceWords.isEmpty
            ? 0
            : knownConfidenceWords.map(\.confidence).reduce(0, +) / Double(knownConfidenceWords.count)
        let lowConfidenceWords = knownConfidenceWords.compactMap { word in
            word.confidence < lowConfidenceThreshold
                ? LowConfidenceWord(word: word.word,
                                   confidence: word.confidence,
                                   timestamp: word.timestamp,
                                   duration: word.duration)
                : nil
        }

        return SpeechMetrics(speechStartSeconds: timedFirst.timestamp,
                             wordsPerMinute: wordsPerMinute,
                             averagePauseSeconds: pauses.isEmpty ? nil : pauses.reduce(0, +) / Double(pauses.count),
                             longPauses: longPauses,
                             lowConfidenceWords: lowConfidenceWords,
                             averageConfidence: averageConfidence)
    }
}
