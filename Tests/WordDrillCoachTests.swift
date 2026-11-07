import XCTest
@testable import InterviewSpeakingCoach

@MainActor
final class WordDrillCoachTests: XCTestCase {
    func testAttemptWritesStateCleansOldPracticeAudioAndPasses() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let recordings = root.appendingPathComponent("Recordings", isDirectory: true)
        try FileManager.default.createDirectory(at: recordings, withIntermediateDirectories: true)
        let interviewCoach = InterviewCoach()
        let coach = makeCoach(root: root, interviewCoach: interviewCoach)
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let metrics = SpeechMetrics(speechStartSeconds: 0,
                                    wordsPerMinute: 100,
                                    averagePauseSeconds: nil,
                                    longPauses: [],
                                    lowConfidenceWords: [LowConfidenceWord(word: "think", confidence: 0.2, timestamp: 1, duration: 0.3)],
                                    averageConfidence: 0.2)
        let exchange = InterviewExchange(askedAt: base,
                                         question: "Tell me about your work.",
                                         transcript: "I think carefully.",
                                         recordingFilename: "interview.m4a",
                                         durationSeconds: 2,
                                         review: nil,
                                         metrics: metrics)
        let key = try XCTUnwrap(coach.addInterviewWords(from: exchange))
        FileManager.default.createFile(atPath: recordings.appendingPathComponent("interview.m4a").path, contents: Data([1]))

        let first = coach.record(answer: RecordedAnswer(transcript: "think", recordingFilename: "practice-0.m4a", durationSeconds: 1),
                                 for: key,
                                 targetText: "think",
                                 mode: .word,
                                 date: base)
        XCTAssertEqual(first.result, .clear)
        FileManager.default.createFile(atPath: recordings.appendingPathComponent("practice-0.m4a").path, contents: Data([1]))

        var deleted: [String] = []
        for index in 1...30 {
            let result: DrillResult = index < 28 ? .missed : .clear
            let filename = "practice-\(index).m4a"
            FileManager.default.createFile(atPath: recordings.appendingPathComponent(filename).path, contents: Data([1]))
            let attempt = DrillAttempt(date: base.addingTimeInterval(Double(index) * 86_400),
                                       mode: .word,
                                       text: "think",
                                       result: result,
                                       confidence: nil,
                                       heardAs: result == .missed ? "sink" : nil,
                                       recordingFilename: filename)
            deleted += coach.record(attempt, for: key)
        }

        let stored = try PracticeWordStore.load(in: root).list.words[0]
        XCTAssertEqual(stored.attempts.count, DrillRules.maxAttempts)
        XCTAssertTrue(stored.isPassed)
        XCTAssertTrue(deleted.contains("practice-0.m4a"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: recordings.appendingPathComponent("practice-0.m4a").path))
        XCTAssertEqual(stored.attempts.compactMap(\.recordingFilename).count, DrillRules.keepRecordings)
        XCTAssertTrue(FileManager.default.fileExists(atPath: recordings.appendingPathComponent("interview.m4a").path))
    }

    func testQueueSkipsDeletedAndNoLongerDueWords() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let card = WordCard(ipa: "/x/", syllables: [], stressIndex: 0, tip: "", pitfall: nil, examples: [])
        let words = ["think", "stock", "replenishment", "supplier"].map {
            PracticeWord(key: $0, word: $0, addedAt: date, card: card)
        }
        try PracticeWordStore.save(PracticeWordList(words: words), in: root)
        let coach = makeCoach(root: root)

        coach.startTraining()
        XCTAssertEqual(coach.activeWordKey, "think")
        coach.deleteWord("stock")
        XCTAssertEqual(coach.queueKeys, ["think", "replenishment", "supplier"])

        for day in 0..<3 {
            _ = coach.record(DrillAttempt(date: date.addingTimeInterval(Double(day) * 86_400 + 1),
                                          mode: .word,
                                          text: "replenishment",
                                          result: .clear,
                                          confidence: nil,
                                          heardAs: nil,
                                          recordingFilename: nil), for: "replenishment")
        }
        for day in 0..<3 {
            _ = coach.record(DrillAttempt(date: date.addingTimeInterval(Double(day) * 86_400 + 10),
                                          mode: .word,
                                          text: "think",
                                          result: .clear,
                                          confidence: nil,
                                          heardAs: nil,
                                          recordingFilename: nil), for: "think")
        }
        XCTAssertTrue(coach.canAdvanceQueue)
        coach.repeatOrAdvance()
        XCTAssertEqual(coach.activeWordKey, "supplier")

        coach.deleteWord("supplier")
        XCTAssertNil(coach.activeWordKey)
        XCTAssertTrue(coach.queueKeys.isEmpty)
    }

    func testQueueCanSkipUnpassedNewWordsAndReturnToList() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let card = WordCard(ipa: "/x/", syllables: [], stressIndex: 0, tip: "", pitfall: nil, examples: [])
        try PracticeWordStore.save(PracticeWordList(words: [
            PracticeWord(key: "think", word: "think", addedAt: date, card: card),
            PracticeWord(key: "stock", word: "stock", addedAt: date, card: card)
        ]), in: root)
        let coach = makeCoach(root: root)
        coach.startTraining()

        for attemptIndex in 0..<3 {
            _ = coach.record(answer: RecordedAnswer(transcript: "think", recordingFilename: nil, durationSeconds: 0.2),
                            for: "think", targetText: "think", mode: .word,
                            date: date.addingTimeInterval(Double(attemptIndex)))
        }
        XCTAssertFalse(try XCTUnwrap(coach.word(for: "think")).isPassed)
        coach.advanceQueue()
        XCTAssertEqual(coach.activeWordKey, "stock")

        for attemptIndex in 0..<3 {
            _ = coach.record(answer: RecordedAnswer(transcript: "stock", recordingFilename: nil, durationSeconds: 0.2),
                            for: "stock", targetText: "stock", mode: .word,
                            date: date.addingTimeInterval(Double(attemptIndex + 10)))
        }
        XCTAssertFalse(try XCTUnwrap(coach.word(for: "stock")).isPassed)
        coach.advanceQueue()
        XCTAssertNil(coach.activeWordKey)
    }

    func testCurrentAttemptIsScopedToAnOpenCard() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let card = WordCard(ipa: "/x/", syllables: [], stressIndex: 0, tip: "", pitfall: nil, examples: [])
        let oldAttempt = DrillAttempt(date: date.addingTimeInterval(-86_400), mode: .word,
                                      text: "think", transcript: "sink", result: .missed,
                                      confidence: nil, heardAs: "sink", recordingFilename: nil)
        try PracticeWordStore.save(PracticeWordList(words: [
            PracticeWord(key: "think", word: "think", addedAt: date, card: card, attempts: [oldAttempt]),
            PracticeWord(key: "stock", word: "stock", addedAt: date, card: card)
        ]), in: root)
        let coach = makeCoach(root: root)

        coach.openWord("think")
        XCTAssertNil(coach.currentAttempt)
        let attempt = coach.record(answer: RecordedAnswer(transcript: "think", recordingFilename: nil, durationSeconds: 0.2),
                                  for: "think", targetText: "think", mode: .word, date: date)
        XCTAssertEqual(coach.currentAttempt, attempt)

        coach.startTraining()
        XCTAssertEqual(coach.activeWordKey, "think")
        XCTAssertNil(coach.currentAttempt)
        coach.advanceQueue()
        XCTAssertEqual(coach.activeWordKey, "stock")
        XCTAssertNil(coach.currentAttempt)
    }

    func testRepeatedInterviewAdditionKeepsPassedWordAndHitCount() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let base = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)).addingTimeInterval(12 * 60 * 60)
        let metrics = SpeechMetrics(speechStartSeconds: 0, wordsPerMinute: 100,
                                    averagePauseSeconds: nil, longPauses: [],
                                    lowConfidenceWords: [LowConfidenceWord(word: "think", confidence: 0.2, timestamp: 1, duration: 0.3)],
                                    averageConfidence: 0.2)
        let exchange = InterviewExchange(askedAt: base, question: "Tell me about your work.",
                                        transcript: "I think carefully.", recordingFilename: nil,
                                        durationSeconds: 2, review: nil, metrics: metrics)
        let coach = makeCoach(root: root)
        let key = try XCTUnwrap(coach.addInterviewWords(from: exchange))
        let nextDay = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: base))
        for date in [base.addingTimeInterval(60), nextDay.addingTimeInterval(60), nextDay.addingTimeInterval(120)] {
            _ = coach.record(DrillAttempt(date: date, mode: .word, text: "think", result: .clear,
                                          confidence: nil, heardAs: nil, recordingFilename: nil), for: key)
        }
        let before = try XCTUnwrap(coach.word(for: key))
        XCTAssertTrue(before.isPassed)
        XCTAssertEqual(before.interviewHitCount, 1)

        XCTAssertEqual(coach.addInterviewWords(from: exchange), key)
        XCTAssertEqual(coach.addInterviewWords(from: exchange), key)
        let after = try XCTUnwrap(coach.word(for: key))
        XCTAssertEqual(after.interviewHitCount, 1)
        XCTAssertEqual(after.lastFlaggedAt, before.lastFlaggedAt)
        XCTAssertTrue(after.isPassed)
    }

    func testInterviewAnswerCollectionAddsWordOnceWhenSameExchangeIsDeliveredAgain() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let metrics = SpeechMetrics(speechStartSeconds: 0, wordsPerMinute: 100,
                                    averagePauseSeconds: nil, longPauses: [],
                                    lowConfidenceWords: [LowConfidenceWord(word: "think", confidence: 0.2, timestamp: 1, duration: 0.3)],
                                    averageConfidence: 0.2)
        let exchange = InterviewExchange(askedAt: base, question: "Tell me about your work.",
                                        transcript: "I think carefully.", recordingFilename: nil,
                                        durationSeconds: 2, review: nil, metrics: metrics)
        let coach = makeCoach(root: root, now: base)

        XCTAssertEqual(coach.addInterviewWords(from: exchange), "think")
        XCTAssertEqual(coach.addInterviewWords(from: exchange), "think")
        XCTAssertEqual(coach.word(for: "think")?.interviewHitCount, 1)
    }

    func testOneTimeBackfillUsesRecentSessionsFiltersFunctionWordsAndKeepsDeletions() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cutoff = try XCTUnwrap(WeakPointRange.last30Days.since(now: now))
        let recentMetrics = SpeechMetrics(speechStartSeconds: 0, wordsPerMinute: 100,
                                          averagePauseSeconds: nil, longPauses: [],
                                          lowConfidenceWords: [LowConfidenceWord(word: "think", confidence: 0.2, timestamp: 1),
                                                               LowConfidenceWord(word: "the", confidence: 0.2, timestamp: 2)],
                                          averageConfidence: 0.2)
        let recentExchange = InterviewExchange(askedAt: cutoff, question: "Tell me about your work.",
                                              transcript: "I think the plan worked.", recordingFilename: nil,
                                              durationSeconds: 2, review: nil, metrics: recentMetrics)
        let oldMetrics = SpeechMetrics(speechStartSeconds: 0, wordsPerMinute: 100,
                                       averagePauseSeconds: nil, longPauses: [],
                                       lowConfidenceWords: [LowConfidenceWord(word: "stock", confidence: 0.2, timestamp: 1)],
                                       averageConfidence: 0.2)
        let oldExchange = InterviewExchange(askedAt: cutoff.addingTimeInterval(-60), question: "Old question.",
                                           transcript: "Stock was delayed.", recordingFilename: nil,
                                           durationSeconds: 2, review: nil, metrics: oldMetrics)
        try SessionStore.save(InterviewSession(startedAt: cutoff, jobTitle: "Test", strictMode: false,
                                               targetQuestions: 1, exchanges: [recentExchange]), in: root)
        try SessionStore.save(InterviewSession(startedAt: cutoff.addingTimeInterval(-60), jobTitle: "Test",
                                               strictMode: false, targetQuestions: 1, exchanges: [oldExchange]), in: root)
        let defaults = testDefaults(for: root)

        let first = makeCoach(root: root, defaults: defaults, now: now)
        XCTAssertTrue(defaults.bool(forKey: "wordDrillBackfillDone"))
        XCTAssertEqual(first.list.words.map(\.key), ["think"])
        XCTAssertEqual(first.word(for: "think")?.interviewHitCount, 1)

        let second = makeCoach(root: root, defaults: defaults, now: now)
        XCTAssertEqual(second.word(for: "think")?.interviewHitCount, 1)
        second.deleteWord("think")

        let third = makeCoach(root: root, defaults: defaults, now: now)
        XCTAssertNil(third.word(for: "think"))
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeCoach(root: URL,
                           interviewCoach: InterviewCoach? = nil,
                           defaults: UserDefaults? = nil,
                           now: Date = Date()) -> WordDrillCoach {
        WordDrillCoach(settings: AppSettings(),
                       interviewCoach: interviewCoach ?? InterviewCoach(),
                       root: root,
                       sessionRoot: root,
                       defaults: defaults ?? testDefaults(for: root),
                       now: now)
    }

    private func testDefaults(for root: URL) -> UserDefaults {
        let name = "WordDrillCoachTests.\(root.lastPathComponent)"
        return UserDefaults(suiteName: name)!
    }

    private func cleanup(_ root: URL) {
        let name = "WordDrillCoachTests.\(root.lastPathComponent)"
        UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: root)
    }
}
