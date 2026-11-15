import Foundation

struct DrillOutcome: Equatable {
    var result: DrillResult
    var confidence: Double?
    var heardAs: String?
    var alternatives: [String]
    var isAssessable = true
}

enum WordDrill {
    static func evaluate(word: String,
                         targetText: String,
                         transcript: String,
                         words: [SpeechMetricWord]) -> DrillOutcome {
        let targetWords = PronunciationPractice.tokens(in: targetText)
        let spokenWords = PronunciationPractice.tokens(in: transcript)
        let wordKey = PracticeWordList.key(for: word)
        guard let targetIndex = targetWords.firstIndex(where: { $0.normalized == wordKey }) else {
            return DrillOutcome(result: .missed, confidence: nil, heardAs: nil, alternatives: [])
        }

        let matches = PronunciationPractice.alignedTranscriptIndices(targetWords: targetWords.map(\.normalized),
                                                                      spokenWords: spokenWords.map(\.normalized))
        guard let transcriptIndex = matches[targetIndex] else {
            let previous = matches.indices.reversed()
                .first(where: { $0 < targetIndex && matches[$0] != nil })
                .flatMap { matches[$0] }
            let next = matches.indices
                .first(where: { $0 > targetIndex && matches[$0] != nil })
                .flatMap { matches[$0] }
            let start = previous.map { $0 + 1 } ?? 0
            let end = next ?? spokenWords.count
            let heard = start < end
                ? spokenWords[start..<min(end, start + 3)].map(\.original).joined(separator: " ")
                : ""
            return DrillOutcome(result: .missed,
                                confidence: nil,
                                heardAs: heard.isEmpty ? nil : heard,
                                alternatives: [])
        }

        let asrWord: SpeechMetricWord?
        if words.count == spokenWords.count {
            asrWord = words[transcriptIndex]
        } else {
            asrWord = words.first { PracticeWordList.key(for: $0.word) == spokenWords[transcriptIndex].normalized }
        }
        guard !words.isEmpty,
              !words.allSatisfy({ $0.confidence == 0 }),
              let confidence = asrWord?.confidence else {
            return DrillOutcome(result: .clear,
                                confidence: nil,
                                heardAs: nil,
                                alternatives: asrWord?.alternatives ?? [],
                                isAssessable: false)
        }
        return DrillOutcome(result: confidence < SpeechMetrics.lowConfidenceThreshold ? .unclear : .clear,
                            confidence: confidence,
                            heardAs: nil,
                            alternatives: asrWord?.alternatives ?? [])
    }

}
