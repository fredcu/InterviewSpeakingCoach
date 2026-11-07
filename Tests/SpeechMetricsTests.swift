import XCTest
@testable import InterviewSpeakingCoach

final class SpeechMetricsTests: XCTestCase {
    func testLongPauseAtThresholdIsIncluded() {
        let metrics = SpeechMetrics.calculate(words: [
            .init(word: "I", timestamp: 0, duration: 0.5, confidence: 0.9),
            .init(word: "worked", timestamp: 2, duration: 0.5, confidence: 0.9)
        ], speechDuration: 3, averagePauseDuration: nil)

        XCTAssertEqual(metrics?.longPauses, [LongPause(afterWord: "I", seconds: 1.5)])
    }

    func testLowConfidenceWordsAreSelected() {
        let metrics = SpeechMetrics.calculate(words: [
            .init(word: "supplier", timestamp: 0, duration: 0.4, confidence: 0.31),
            .init(word: "late", timestamp: 0.5, duration: 0.3, confidence: 0.8)
        ], speechDuration: 1, averagePauseDuration: 0.2)

        XCTAssertEqual(metrics?.lowConfidenceWords, [
            LowConfidenceWord(word: "supplier", confidence: 0.31, timestamp: 0, duration: 0.4)
        ])
        XCTAssertEqual(metrics?.averagePauseSeconds, 0.2)
    }

    func testNoWordsReturnsNil() {
        XCTAssertNil(SpeechMetrics.calculate(words: [], speechDuration: nil, averagePauseDuration: nil))
    }

    func testWordsPerMinuteFallsBackToWordTimesWithoutMetadata() {
        let metrics = SpeechMetrics.calculate(words: [
            .init(word: "I", timestamp: 1, duration: 0.5, confidence: 0.8),
            .init(word: "worked", timestamp: 3, duration: 0.5, confidence: 0.8)
        ], speechDuration: nil, averagePauseDuration: nil)

        XCTAssertEqual(metrics?.wordsPerMinute, 48)
    }

    func testWordsPerMinuteCountsWordsInsideSegments() {
        let metrics = SpeechMetrics.calculate(words: [
            .init(word: "had a", timestamp: 0, duration: 0.4, confidence: 0.8),
            .init(word: "them in the", timestamp: 0.5, duration: 0.5, confidence: 0.8)
        ], speechDuration: 60, averagePauseDuration: nil)

        XCTAssertEqual(metrics?.wordsPerMinute, 5)
    }

    func testAllZeroConfidenceDoesNotMarkWordsAsUnclear() {
        let metrics = SpeechMetrics.calculate(words: [
            .init(word: "I", timestamp: 0, duration: 0.3, confidence: 0),
            .init(word: "worked", timestamp: 0.4, duration: 0.4, confidence: 0)
        ], speechDuration: 1, averagePauseDuration: nil)

        XCTAssertEqual(metrics?.lowConfidenceWords, [])
        XCTAssertEqual(metrics?.averageConfidence, 0)
    }
}

final class SpeechAssessmentDecodingTests: XCTestCase {
    func testInterviewExchangeUsesSpeechMetricsWordRate() {
        let metrics = SpeechMetrics(speechStartSeconds: 0.4,
                                    wordsPerMinute: 100,
                                    averagePauseSeconds: nil,
                                    longPauses: [],
                                    lowConfidenceWords: [],
                                    averageConfidence: 0.8)
        let exchange = InterviewExchange(question: "Tell me about your work.",
                                         transcript: "I improved stock accuracy.",
                                         recordingFilename: nil,
                                         durationSeconds: 10,
                                         review: nil,
                                         metrics: metrics)

        XCTAssertEqual(exchange.wordsPerMinute, 100)
    }

    func testCoachReviewDecodesAllNewFields() throws {
        let review = try JSONDecoder().decode(CoachReview.self, from: Data(#"""
        {"relevance":4,"specificity":3,"structure":4,"grammar":2,
         "fluency":3,"clarity":2,
         "grammarIssues":[{"quote":"we has","correction":"we had","type":"past_tense"}]}
        """#.utf8))

        XCTAssertEqual(review.fluency, 3)
        XCTAssertEqual(review.clarity, 2)
        XCTAssertEqual(review.grammarIssues?.first,
                       GrammarIssue(quote: "we has", correction: "we had", type: .past_tense))
    }

    func testCoachReviewKeepsValidGrammarIssuesAndDropsIncompleteOnes() throws {
        let review = try JSONDecoder().decode(CoachReview.self, from: Data(#"""
        {"grammarIssues":[
          {"correction":"we had","type":"past_tense"},
          {"quote":"we has","correction":"we had","type":"past_tense"}
        ]}
        """#.utf8))

        XCTAssertEqual(review.grammarIssues, [
            GrammarIssue(quote: "we has", correction: "we had", type: .past_tense)
        ])
    }

    func testCoachReviewDecodesOldFormatAndMissingGrammarIssues() throws {
        let review = try JSONDecoder().decode(CoachReview.self, from: Data(#"{"relevance":4,"grammar":3}"#.utf8))

        XCTAssertNil(review.fluency)
        XCTAssertNil(review.clarity)
        XCTAssertNil(review.grammarIssues)
    }

    func testLowConfidenceWordDecodesWithoutNewDuration() throws {
        let word = try JSONDecoder().decode(LowConfidenceWord.self, from: Data(#"{"word":"supplier","confidence":0.3,"timestamp":1.2}"#.utf8))
        XCTAssertNil(word.duration)
    }

    func testUnknownGrammarIssueTypeDecodesAsOther() throws {
        let review = try JSONDecoder().decode(CoachReview.self, from: Data(#"""
        {"grammarIssues":[{"quote":"an issue","correction":"a fix","type":"future_type"}]}
        """#.utf8))

        XCTAssertEqual(review.grammarIssues?.first?.type, .other)
    }

    func testOldInterviewExchangeDecodesWithoutMetrics() throws {
        let exchange = try JSONDecoder().decode(InterviewExchange.self, from: Data(#"""
        {"id":"00000000-0000-0000-0000-000000000001","askedAt":0,
         "question":"Tell me about your work.","transcript":"I improved stock accuracy.",
         "durationSeconds":4}
        """#.utf8))

        XCTAssertNil(exchange.metrics)
    }

    func testInterviewExchangeWithMetricsRoundTrips() throws {
        let metrics = SpeechMetrics(speechStartSeconds: 0.4,
                                    wordsPerMinute: 120,
                                    averagePauseSeconds: 0.3,
                                    longPauses: [LongPause(afterWord: "stock", seconds: 1.8)],
                                    lowConfidenceWords: [LowConfidenceWord(word: "supplier", confidence: 0.31, timestamp: 1.2)],
                                    averageConfidence: 0.75)
        let exchange = InterviewExchange(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                                         askedAt: Date(timeIntervalSince1970: 42),
                                         question: "Tell me about your work.",
                                         transcript: "I improved stock accuracy.",
                                         recordingFilename: nil,
                                         durationSeconds: 4,
                                         review: nil,
                                         metrics: metrics)
        let data = try JSONEncoder().encode(exchange)

        XCTAssertEqual(try JSONDecoder().decode(InterviewExchange.self, from: data), exchange)
    }
}

final class PlaybackValueTests: XCTestCase {
    func testPlaybackTimeFormatting() {
        XCTAssertEqual(SpeechOutput.formattedTime(0), "0:00")
        XCTAssertEqual(SpeechOutput.formattedTime(65.4), "1:05")
        XCTAssertEqual(SpeechOutput.formattedTime(599.9), "9:59")
    }

    func testPlaybackSeekClamping() {
        XCTAssertEqual(SpeechOutput.clampedTime(-1, duration: 10), 0)
        XCTAssertEqual(SpeechOutput.clampedTime(12, duration: 10), 10)
    }

    func testPlaybackSegmentClamping() {
        XCTAssertEqual(SpeechOutput.clampedSegment(from: -1, to: 15, duration: 10), 0...10)
        XCTAssertNil(SpeechOutput.clampedSegment(from: 8, to: 7, duration: 10))
    }

    func testAustralianVoiceSelectionPrefersQualityAndLanguage() {
        let candidates = [SpeechVoiceCandidate(language: "en-AU", quality: 1),
                          SpeechVoiceCandidate(language: "en-US", quality: 3),
                          SpeechVoiceCandidate(language: "en-AU", quality: 2),
                          SpeechVoiceCandidate(language: "en-AU", quality: 3)]
        XCTAssertEqual(SpeechOutput.bestAustralianVoiceIndex(from: candidates), 3)
        XCTAssertNil(SpeechOutput.bestAustralianVoiceIndex(from: [SpeechVoiceCandidate(language: "en-US", quality: 3)]))
    }
}
