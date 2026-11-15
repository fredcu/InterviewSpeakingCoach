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
        let key = try XCTUnwrap(coach.addWeakPointWord("think", origin: nil))
        FileManager.default.createFile(atPath: recordings.appendingPathComponent("interview.m4a").path, contents: Data([1]))

        let first = try XCTUnwrap(coach.record(answer: RecordedAnswer(transcript: "think",
                                                                     recordingFilename: "practice-0.m4a",
                                                                     durationSeconds: 1,
                                                                     words: [.init(word: "think", timestamp: 0, duration: 0.3, confidence: 0.9)]),
                                 for: key,
                                 targetText: "think",
                                 mode: .word,
                                 date: base))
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
            _ = coach.record(answer: RecordedAnswer(transcript: "think", recordingFilename: nil, durationSeconds: 0.2,
                                                    words: [.init(word: "think", timestamp: 0, duration: 0.2, confidence: 0.9)]),
                            for: "think", targetText: "think", mode: .word,
                            date: date.addingTimeInterval(Double(attemptIndex)))
        }
        XCTAssertFalse(try XCTUnwrap(coach.word(for: "think")).isPassed)
        coach.advanceQueue()
        XCTAssertEqual(coach.activeWordKey, "stock")

        for attemptIndex in 0..<3 {
            _ = coach.record(answer: RecordedAnswer(transcript: "stock", recordingFilename: nil, durationSeconds: 0.2,
                                                    words: [.init(word: "stock", timestamp: 0, duration: 0.2, confidence: 0.9)]),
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
        let attempt = try XCTUnwrap(coach.record(answer: RecordedAnswer(transcript: "think", recordingFilename: nil,
                                                                         durationSeconds: 0.2,
                                                                         words: [.init(word: "think", timestamp: 0, duration: 0.2, confidence: 0.9)]),
                                                        for: "think", targetText: "think", mode: .word, date: date))
        XCTAssertEqual(coach.currentAttempt, attempt)

        coach.startTraining()
        XCTAssertEqual(coach.activeWordKey, "think")
        XCTAssertNil(coach.currentAttempt)
        coach.advanceQueue()
        XCTAssertEqual(coach.activeWordKey, "stock")
        XCTAssertNil(coach.currentAttempt)
    }

    func testUnassessableAnswerDoesNotRecordOrAdvanceAndDeletesRecording() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let recordings = root.appendingPathComponent("Recordings", isDirectory: true)
        try FileManager.default.createDirectory(at: recordings, withIntermediateDirectories: true)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let card = WordCard(ipa: "/x/", syllables: [], stressIndex: 0, tip: "", pitfall: nil,
                            examples: ["I think about the plan carefully."])
        let attempts = (0..<3).map { offset in
            DrillAttempt(date: date.addingTimeInterval(Double(offset) * 86_400),
                        mode: .word,
                        text: "think",
                        result: .clear,
                        confidence: 0.9,
                        heardAs: nil,
                        recordingFilename: nil)
        }
        try PracticeWordStore.save(PracticeWordList(words: [
            PracticeWord(key: "think", word: "think", addedAt: date, card: card, attempts: attempts)
        ]), in: root)
        let coach = makeCoach(root: root)
        coach.openWord("think")
        XCTAssertTrue(coach.isPassed)
        XCTAssertFalse(coach.activeSentences.isEmpty)
        FileManager.default.createFile(atPath: recordings.appendingPathComponent("unassessable.m4a").path, contents: Data([1]))

        let result = coach.record(answer: RecordedAnswer(transcript: "think",
                                                         recordingFilename: "unassessable.m4a",
                                                         durationSeconds: 0.2),
                                  for: "think",
                                  targetText: "think",
                                  mode: .word,
                                  date: date.addingTimeInterval(3 * 86_400))

        XCTAssertNil(result)
        XCTAssertEqual(coach.word(for: "think")?.attempts.count, 3)
        XCTAssertTrue(coach.isPassed)
        XCTAssertEqual(coach.selectedTargetIndex, 0)
        XCTAssertNil(coach.currentAttempt)
        XCTAssertTrue(coach.needsRecordingRetry)
        XCTAssertFalse(FileManager.default.fileExists(atPath: recordings.appendingPathComponent("unassessable.m4a").path))
        XCTAssertFalse(coach.isLoadingFeedback)
        XCTAssertNil(coach.feedback)
        XCTAssertNil(coach.feedbackError)
    }

    func testMisheardWordIsAddedOnlyWhenRequestedWithHeardSentenceOrigin() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let exchange = InterviewExchange(askedAt: base,
                                         question: "Tell me about the network.",
                                         transcript: "I discussed obtuse yesterday. Then I checked the supply plan.",
                                         recordingFilename: "interview.m4a",
                                         durationSeconds: 8,
                                         review: CoachReview(misheardWords: [MisheardWord(heard: "obtuse", intended: "Optus")]))
        let coach = makeCoach(root: root)
        XCTAssertTrue(coach.list.words.isEmpty)

        let key = try XCTUnwrap(coach.addMisheardWord(try XCTUnwrap(exchange.review?.misheardWords.first), from: exchange))
        let added = try XCTUnwrap(coach.word(for: key))
        XCTAssertEqual(key, "optus")
        XCTAssertEqual(added.origins.first?.sentence, "I discussed obtuse yesterday.")
        XCTAssertEqual(added.origins.first?.question, exchange.question)
        XCTAssertEqual(added.origins.first?.recordingFilename, "interview.m4a")
        XCTAssertEqual(added.origins.first?.date, base)
    }

    func testMisheardPhraseCannotBeAdded() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let exchange = InterviewExchange(question: "How do you plan?",
                                         transcript: "We need time to confirm supply.",
                                         recordingFilename: nil,
                                         durationSeconds: 2,
                                         review: nil)
        let coach = makeCoach(root: root)

        XCTAssertNil(coach.addMisheardWord(MisheardWord(heard: "need", intended: "lead time"), from: exchange))
        XCTAssertTrue(coach.list.words.isEmpty)
    }

    func testRepeatedMisheardWordDoesNotAddASecondHitOrOrigin() throws {
        let root = try temporaryDirectory()
        defer { cleanup(root) }
        let exchange = InterviewExchange(question: "Tell me about the network.",
                                         transcript: "I discussed obtuse yesterday.",
                                         recordingFilename: nil,
                                         durationSeconds: 2,
                                         review: nil)
        let coach = makeCoach(root: root)
        let item = MisheardWord(heard: "obtuse", intended: "Optus")

        let first = try XCTUnwrap(coach.addMisheardWord(item, from: exchange))
        let before = try XCTUnwrap(coach.word(for: first))
        XCTAssertEqual(coach.addMisheardWord(item, from: exchange), first)
        let after = try XCTUnwrap(coach.word(for: first))
        XCTAssertEqual(after.interviewHitCount, before.interviewHitCount)
        XCTAssertEqual(after.origins, before.origins)
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeCoach(root: URL,
                           interviewCoach: InterviewCoach? = nil) -> WordDrillCoach {
        WordDrillCoach(settings: AppSettings(),
                       interviewCoach: interviewCoach ?? InterviewCoach(),
                       root: root)
    }

    private func cleanup(_ root: URL) {
        try? FileManager.default.removeItem(at: root)
    }
}
