import XCTest
@testable import InterviewSpeakingCoach

final class PronunciationPracticeTests: XCTestCase {
    func testSentenceSplitKeepsAbbreviationsAndDecimalsTogether() {
        let text = "I met Dr. Lee and reviewed e.g. stock data, i.e. weekly records. We checked 2.5 million units."

        XCTAssertEqual(PronunciationPractice.splitSentences(text), [
            "I met Dr. Lee and reviewed e.g. stock data, i.e. weekly records.",
            "We checked 2.5 million units."
        ])
    }

    func testSentenceSplitHandlesQuestionAndExclamationAndNoPunctuation() {
        XCTAssertEqual(PronunciationPractice.splitSentences("What changed? We acted quickly! The result was stable"), [
            "What changed?", "We acted quickly!", "The result was stable"
        ])
    }

    func testQuestionBankKeepsOnlySixToThirtyWordSentences() {
        let sixWords = "I helped the team improve stock."
        let thirtyWords = Array(repeating: "word", count: 30).joined(separator: " ") + "."
        let thirtyOneWords = Array(repeating: "word", count: 31).joined(separator: " ") + "."
        let item = QuestionBankItem(question: "Tell me about your work.",
                                    modelAnswer: "Five words only. \(sixWords) \(thirtyWords) \(thirtyOneWords)")

        let sentences = PronunciationPractice.sentences(from: [item])
        XCTAssertEqual(sentences.map(\.text), [sixWords, thirtyWords])
        XCTAssertEqual(sentences.map(\.sourceQuestion), [item.question, item.question])
    }

    func testUnusableQuestionBankUsesFiveFallbackSentences() {
        let sentences = PronunciationPractice.sentences(from: [
            QuestionBankItem(question: "Short", modelAnswer: "Too short.")
        ])

        XCTAssertEqual(sentences, PronunciationPractice.fallbackSentences)
        XCTAssertEqual(sentences.count, 5)
    }

    func testSentenceChoiceExcludesCurrentAndKeepsOnlySentence() {
        let first = PronunciationSentence(text: "First sentence.", sourceQuestion: "Q1")
        let second = PronunciationSentence(text: "Second sentence.", sourceQuestion: "Q2")

        let alternatives = PronunciationPractice.choices(from: [first, second], excluding: first.text)
        XCTAssertEqual(alternatives, [second])
        XCTAssertEqual(PronunciationPractice.choose(from: alternatives, at: 0), second)

        let onlyChoice = PronunciationPractice.choices(from: [first], excluding: first.text)
        XCTAssertEqual(PronunciationPractice.choose(from: onlyChoice, at: 0), first)
    }

    func testRefreshKeepsCurrentSentenceWhenItStillExists() {
        let current = PronunciationSentence(text: "Current sentence.", sourceQuestion: "Q1")
        let other = PronunciationSentence(text: "Another sentence.", sourceQuestion: "Q2")

        XCTAssertEqual(PronunciationPractice.refreshedSentence(current: current, from: [current, other], at: 1), current)
    }

    func testRefreshSelectsFromUpdatedListWhenCurrentSentenceDisappears() {
        let current = PronunciationSentence(text: "Removed sentence.", sourceQuestion: "Old question")
        let first = PronunciationSentence(text: "First new sentence.", sourceQuestion: "Q1")
        let second = PronunciationSentence(text: "Second new sentence.", sourceQuestion: "Q2")

        XCTAssertEqual(PronunciationPractice.refreshedSentence(current: current, from: [first, second], at: 1), second)
    }

    func testRefreshUsesFallbackWhenUpdatedListIsEmpty() {
        let current = PronunciationSentence(text: "Removed sentence.", sourceQuestion: "Old question")

        XCTAssertEqual(PronunciationPractice.refreshedSentence(current: current, from: [], at: 0),
                       PronunciationPractice.fallbackSentences[0])
    }

    func testWordComparisonFindsExactMatchOmissionAndReplacement() {
        XCTAssertEqual(PronunciationPractice.compare(target: "I improved stock accuracy.",
                                                     transcript: "I improved stock accuracy.").map(\.matches),
                       [true, true, true, true])
        XCTAssertEqual(PronunciationPractice.compare(target: "I improved stock accuracy.",
                                                     transcript: "I improved accuracy").map(\.matches),
                       [true, true, false, true])
        XCTAssertEqual(PronunciationPractice.compare(target: "I improved stock accuracy.",
                                                     transcript: "I increased stock accuracy").map(\.matches),
                       [true, false, true, true])
    }

    func testWordComparisonIgnoresCaseAndPunctuationAndMarksEmptyTranscript() {
        XCTAssertEqual(PronunciationPractice.compare(target: "Inventory planning works.",
                                                     transcript: "inventory, PLANNING works!").map(\.matches),
                       [true, true, true])
        XCTAssertEqual(PronunciationPractice.compare(target: "I planned stock.", transcript: "").map(\.matches),
                       [false, false, false])
    }
}

final class PronunciationFeedbackPromptTests: XCTestCase {
    func testFeedbackRequestUsesTheAttemptFields() {
        let metrics = SpeechMetrics(speechStartSeconds: 0.2,
                                    wordsPerMinute: 120,
                                    averagePauseSeconds: nil,
                                    longPauses: [],
                                    lowConfidenceWords: [],
                                    averageConfidence: 0.8)
        let attempt = PronunciationAttempt(target: "I managed inventory planning.",
                                           transcript: "I manage inventory planning.",
                                           mismatchedWords: ["managed"],
                                           recordingFilename: "attempt.m4a",
                                           metrics: metrics,
                                           wordMatches: [PronunciationWordMatch(word: "I", matches: true)])

        let request = PronunciationPractice.feedbackRequest(for: attempt)
        XCTAssertEqual(request.target, "I managed inventory planning.")
        XCTAssertEqual(request.transcript, "I manage inventory planning.")
        XCTAssertEqual(request.mismatchedWords, ["managed"])
        XCTAssertEqual(request.metrics, metrics)
    }

    func testPromptIncludesInputsAndRecognitionOnlyLimits() {
        let metrics = SpeechMetrics(speechStartSeconds: 0.2,
                                    wordsPerMinute: 120,
                                    averagePauseSeconds: 0.3,
                                    longPauses: [LongPause(afterWord: "stock", seconds: 1.8)],
                                    lowConfidenceWords: [LowConfidenceWord(word: "supplier", confidence: 0.31, timestamp: 1)],
                                    averageConfidence: 0.7)
        let prompt = LLMClient.pronunciationFeedbackPrompt(target: "I worked with suppliers.",
                                                          transcript: "I worked with supplier.",
                                                          mismatchedWords: ["suppliers"],
                                                          metrics: metrics)

        XCTAssertTrue(prompt.contains("I worked with suppliers."))
        XCTAssertTrue(prompt.contains("from ASR, may contain recognition errors"))
        XCTAssertTrue(prompt.contains("Target words that did not match: suppliers"))
        XCTAssertTrue(prompt.contains("supplier (0.31)"))
        XCTAssertTrue(prompt.contains("120 WPM"))
        XCTAssertTrue(prompt.contains("stock: 1.80s"))
        XCTAssertTrue(prompt.contains("You cannot judge phonemes or accent from these text metrics"))
        XCTAssertTrue(prompt.contains("Output plain text only, no Markdown"))
    }

}

final class MicrophoneOwnershipTests: XCTestCase {
    func testMicrophoneOwnershipIsExclusiveAndOwnerScoped() async {
        await MainActor.run {
            let coach = InterviewCoach()

            XCTAssertTrue(coach.acquireMicrophone(for: .interview))
            XCTAssertFalse(coach.acquireMicrophone(for: .pronunciation))
            coach.releaseMicrophone(for: .pronunciation)
            XCTAssertEqual(coach.microphoneOwner, .interview)
            coach.releaseMicrophone(for: .interview)
            XCTAssertTrue(coach.acquireMicrophone(for: .pronunciation))
            XCTAssertFalse(coach.acquireMicrophone(for: .wordDrill))
            coach.releaseMicrophone(for: .pronunciation)
            XCTAssertTrue(coach.acquireMicrophone(for: .wordDrill))
            XCTAssertFalse(coach.acquireMicrophone(for: .interview))
            coach.releaseMicrophone(for: .wordDrill)
            XCTAssertNil(coach.microphoneOwner)
        }
    }
}
