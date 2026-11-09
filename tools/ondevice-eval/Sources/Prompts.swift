import Foundation

struct PromptCase: Identifiable {
    var id: String
    var task: EvalTask
    var fixtureID: Int
    var userPrompt: String
    /// English words that appear in the fixture input; used by the citation check.
    var inputWords: [String]
    /// Subject word for the word-card task.
    var subjectWord: String?
}

enum PromptBuilder {
    static var system: String { PromptLibrary.lightSystem() }

    static func allCases() throws -> [PromptCase] {
        var cases: [PromptCase] = []

        for fixture in try FixtureLoader.wordCards() {
            cases.append(PromptCase(id: "wordCard-\(fixture.id)",
                                    task: .wordCard,
                                    fixtureID: fixture.id,
                                    userPrompt: LLMClient.wordCardPrompt(word: fixture.word,
                                                                         context: fixture.context),
                                    inputWords: englishWords(in: [fixture.word, fixture.context ?? ""]),
                                    subjectWord: fixture.word))
        }

        for fixture in try FixtureLoader.pronunciation() {
            let metrics = SpeechMetrics(speechStartSeconds: 0.4,
                                        wordsPerMinute: fixture.wordsPerMinute,
                                        averagePauseSeconds: 0.5,
                                        longPauses: fixture.longPauses.map {
                                            LongPause(afterWord: $0.afterWord, seconds: $0.seconds)
                                        },
                                        lowConfidenceWords: fixture.lowConfidenceWords.map {
                                            LowConfidenceWord(word: $0.word,
                                                              confidence: $0.confidence,
                                                              timestamp: 0,
                                                              duration: 0.3)
                                        },
                                        averageConfidence: fixture.averageConfidence)
            cases.append(PromptCase(id: "pronunciationFeedback-\(fixture.id)",
                                    task: .pronunciationFeedback,
                                    fixtureID: fixture.id,
                                    userPrompt: LLMClient.pronunciationFeedbackPrompt(
                                        target: fixture.target,
                                        transcript: fixture.transcript,
                                        mismatchedWords: fixture.mismatchedWords,
                                        metrics: metrics),
                                    inputWords: englishWords(in: [fixture.target,
                                                                  fixture.transcript,
                                                                  fixture.mismatchedWords.joined(separator: " ")]),
                                    subjectWord: nil))
        }

        for fixture in try FixtureLoader.wordDrills() {
            let card = fixture.card.map {
                WordCard(ipa: $0.ipa,
                         syllables: $0.syllables,
                         stressIndex: $0.stressIndex,
                         tip: $0.tip,
                         pitfall: $0.pitfall,
                         examples: $0.examples)
            }
            cases.append(PromptCase(id: "wordDrillFeedback-\(fixture.id)",
                                    task: .wordDrillFeedback,
                                    fixtureID: fixture.id,
                                    userPrompt: LLMClient.wordDrillFeedbackPrompt(
                                        word: fixture.word,
                                        card: card,
                                        targetText: fixture.targetText,
                                        transcript: fixture.transcript,
                                        result: DrillResult(rawValue: fixture.result) ?? .unclear,
                                        heardAs: fixture.heardAs,
                                        confidence: fixture.confidence,
                                        alternatives: fixture.alternatives,
                                        recentResults: fixture.recentResults.compactMap(DrillResult.init(rawValue:))),
                                    inputWords: englishWords(in: [fixture.word,
                                                                  fixture.targetText,
                                                                  fixture.transcript]),
                                    subjectWord: nil))
        }

        return cases
    }

    static func englishWords(in texts: [String]) -> [String] {
        var seen = Set<String>()
        var words: [String] = []
        for text in texts {
            for raw in text.split(whereSeparator: { !$0.isLetter && $0 != "-" && $0 != "'" }) {
                let word = raw.lowercased()
                guard word.count > 1, seen.insert(word).inserted else { continue }
                words.append(word)
            }
        }
        return words
    }
}
