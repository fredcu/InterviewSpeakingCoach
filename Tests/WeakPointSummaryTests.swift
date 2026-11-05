import XCTest
@testable import InterviewSpeakingCoach

final class WeakPointSummaryTests: XCTestCase {
    func testGrammarCountsSortByFrequencyAndDetailsNewestFirst() {
        let old = Date(timeIntervalSince1970: 100)
        let new = Date(timeIntervalSince1970: 200)
        let sessions = [makeSession(startedAt: old, exchanges: [
            exchange(askedAt: old, review: review([
                GrammarIssue(quote: "we has", correction: "we had", type: .past_tense),
                GrammarIssue(quote: "a inventory", correction: "an inventory", type: .article)
            ]))
        ]), makeSession(startedAt: new, exchanges: [
            exchange(askedAt: new, review: review([
                GrammarIssue(quote: "I go", correction: "I went", type: .past_tense)
            ]))
        ])]

        let summary = WeakPointSummary.make(sessions: sessions, since: nil)

        XCTAssertEqual(summary.grammar.map(\.type), [.past_tense, .article])
        XCTAssertEqual(summary.grammar.map(\.count), [2, 1])
        XCTAssertEqual(summary.grammar[0].occurrences.map(\.date), [new, old])
    }

    func testSinceFiltersBySessionStartAndCountsStrictModeRetries() {
        let oldDate = Date(timeIntervalSince1970: 100)
        let recentDate = Date(timeIntervalSince1970: 1_000)
        let issue = GrammarIssue(quote: "I go", correction: "I went", type: .past_tense)
        let sessions = [
            makeSession(startedAt: oldDate, exchanges: [exchange(askedAt: oldDate, review: review([issue]))]),
            makeSession(startedAt: recentDate, strictMode: true,
                        exchanges: [exchange(askedAt: recentDate, review: review([issue]), isRetry: true)])
        ]

        let recent = WeakPointSummary.make(sessions: sessions, since: Date(timeIntervalSince1970: 500))
        let all = WeakPointSummary.make(sessions: sessions, since: nil)

        XCTAssertEqual(recent.grammar.first?.count, 1)
        XCTAssertEqual(all.grammar.first?.count, 2)
    }

    func testUnclearWordsNormalizeAndSortThenLimitToTwenty() {
        let words = ["(Inventory,", "inventory", "zebra!", "apple.", "banana?"]
            + (0..<21).map { String(format: "word%02d", $0) }
        let metrics = makeMetrics(lowConfidenceWords: words.map {
            LowConfidenceWord(word: $0, confidence: 0.2, timestamp: 0)
        })
        let session = makeSession(startedAt: Date(), exchanges: [exchange(metrics: metrics)])

        let result = WeakPointSummary.make(sessions: [session], since: nil).unclearWords

        XCTAssertEqual(result.count, 20)
        XCTAssertEqual(result.first, .init(word: "inventory", count: 2))
        XCTAssertEqual(result.map(\.word), ["inventory", "apple", "banana"] + (0..<17).map {
            String(format: "word%02d", $0)
        })
    }

    func testLongPauseAverageUsesOnlyAnswersWithMetrics() {
        let metricsWithPauses = makeMetrics(longPauses: [
            LongPause(afterWord: "Stock,", seconds: 2),
            LongPause(afterWord: "stock", seconds: 3)
        ])
        let metricsWithoutPauses = makeMetrics()
        let session = makeSession(startedAt: Date(), exchanges: [
            exchange(metrics: metricsWithPauses),
            exchange(metrics: metricsWithoutPauses),
            exchange()
        ])

        let summary = WeakPointSummary.make(sessions: [session], since: nil)

        XCTAssertEqual(summary.longPauseCount, 2)
        XCTAssertEqual(summary.averageLongPausesPerAnswer, 1)
        XCTAssertEqual(summary.pauseWords, [.init(word: "stock", count: 2)])
    }

    func testMissingReviewsAndMetricsProduceAnEmptySummary() {
        let session = makeSession(startedAt: Date(), exchanges: [exchange()])

        XCTAssertTrue(WeakPointSummary.make(sessions: [session], since: nil).isEmpty)
    }

    @MainActor
    func testPracticeQuestionUsesMatchingBankAnswerAndExcludesSameQuestion() {
        let matching = QuestionBankItem(question: "Tell me about inventory.", modelAnswer: "Prepared answer")
        let duplicate = QuestionBankItem(question: "  tell ME about inventory.  ", modelAnswer: "Duplicate")
        let other = QuestionBankItem(question: "Describe a delay.", modelAnswer: "Other")

        let selection = InterviewCoach.selectInitialQuestion(
            firstQuestion: " Tell me about INVENTORY. ",
            bankQuestions: [matching, duplicate, other]
        )

        XCTAssertEqual(selection.question, " Tell me about INVENTORY. ")
        XCTAssertEqual(selection.bankItem, matching)
        XCTAssertEqual(selection.bankItem?.modelAnswer, "Prepared answer")
        XCTAssertEqual(selection.remainingBankQuestions, [other])
    }

    @MainActor
    func testNormalQuestionSelectionStillUsesFirstBankItemOrNil() {
        let first = QuestionBankItem(question: "First", modelAnswer: "Answer")
        let second = QuestionBankItem(question: "Second", modelAnswer: "Answer")

        let withBank = InterviewCoach.selectInitialQuestion(firstQuestion: nil, bankQuestions: [first, second])
        let withoutBank = InterviewCoach.selectInitialQuestion(firstQuestion: nil, bankQuestions: [])

        XCTAssertEqual(withBank.question, "First")
        XCTAssertEqual(withBank.bankItem, first)
        XCTAssertEqual(withBank.remainingBankQuestions, [second])
        XCTAssertNil(withoutBank.question)
        XCTAssertNil(withoutBank.bankItem)
        XCTAssertTrue(withoutBank.remainingBankQuestions.isEmpty)
    }

    func testUnreadableSessionJSONPreventsOrphanDeletionUntilRemoved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let sessionsDirectory = root.appendingPathComponent("Sessions", isDirectory: true)
        let recordingsDirectory = root.appendingPathComponent("Recordings", isDirectory: true)
        try FileManager.default.createDirectory(at: sessionsDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: recordingsDirectory, withIntermediateDirectories: true)
        let brokenSession = sessionsDirectory.appendingPathComponent("broken.json")
        try Data("not valid JSON".utf8).write(to: brokenSession)
        let recording = recordingsDirectory.appendingPathComponent("orphan.m4a")
        try Data([1, 2, 3]).write(to: recording)
        let now = Date(timeIntervalSince1970: 2_000_000)
        let oldDate = now.addingTimeInterval(-24 * 60 * 60 - 1)
        try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: recording.path)

        XCTAssertEqual(try SessionStore.loadSessions(in: root).unreadableJSONCount, 1)
        XCTAssertTrue(SessionStore.loadAll(in: root).isEmpty)
        try SessionStore.cleanOrphanRecordings(in: root, now: now)
        XCTAssertTrue(FileManager.default.fileExists(atPath: recording.path))

        try FileManager.default.removeItem(at: brokenSession)
        try SessionStore.cleanOrphanRecordings(in: root, now: now)
        XCTAssertFalse(FileManager.default.fileExists(atPath: recording.path))
    }

    private func exchange(askedAt: Date = Date(),
                          review: CoachReview? = nil,
                          metrics: SpeechMetrics? = nil,
                          isRetry: Bool? = nil) -> InterviewExchange {
        InterviewExchange(askedAt: askedAt,
                          question: "Tell me about inventory.",
                          transcript: "I worked in inventory.",
                          recordingFilename: nil,
                          durationSeconds: 10,
                          review: review,
                          metrics: metrics,
                          isRetry: isRetry)
    }

    private func makeSession(startedAt: Date,
                             strictMode: Bool = false,
                             exchanges: [InterviewExchange]) -> InterviewSession {
        InterviewSession(startedAt: startedAt,
                         jobTitle: "Test",
                         strictMode: strictMode,
                         targetQuestions: max(1, exchanges.count),
                         exchanges: exchanges)
    }

    private func review(_ issues: [GrammarIssue]) -> CoachReview {
        CoachReview(relevance: nil, specificity: nil, structure: nil, grammar: nil,
                    grammarIssues: issues, notes: nil, suggestedAnswer: nil,
                    nextQuestion: nil, isFollowUp: nil)
    }

    private func makeMetrics(longPauses: [LongPause] = [],
                             lowConfidenceWords: [LowConfidenceWord] = []) -> SpeechMetrics {
        SpeechMetrics(speechStartSeconds: 0,
                      wordsPerMinute: 0,
                      averagePauseSeconds: nil,
                      longPauses: longPauses,
                      lowConfidenceWords: lowConfidenceWords,
                      averageConfidence: 0.8)
    }
}
