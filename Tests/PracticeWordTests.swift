import XCTest
@testable import InterviewSpeakingCoach

final class PracticeWordTests: XCTestCase {
    func testAddDeduplicatesAndMergesOriginsWithoutClearingCardOrAttempts() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let origin = WordOrigin(sentence: "I improved replenishment.", question: "Tell me about it", recordingFilename: "session.m4a", timestamp: 2, duration: 0.5, date: now)
        var list = PracticeWordList()
        let key = try XCTUnwrap(list.add("Replenishment!", now: now))
        let card = WordCard(ipa: "/x/", syllables: [], stressIndex: 0, tip: "tip", pitfall: nil, examples: [])
        XCTAssertTrue(list.setCard(card, for: key))
        XCTAssertTrue(list.record(attempt: attempt("replenishment-drill.m4a", date: now), for: key).isEmpty)
        XCTAssertEqual(try list.add("REPLENISHMENT", origin: origin, source: .interview, now: now.addingTimeInterval(10)), key)
        XCTAssertEqual(list.words.count, 1)
        XCTAssertEqual(list.words[0].origins, [origin])
        XCTAssertEqual(list.words[0].interviewHitCount, 1)
        XCTAssertEqual(list.words[0].card, card)
        XCTAssertEqual(list.words[0].attempts.count, 1)
    }

    func testAddKeepsOnlyThreeNewestDistinctOrigins() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        var list = PracticeWordList()
        _ = try list.add("replenishment", source: .manual, now: date)
        for offset in 0..<4 {
            let origin = WordOrigin(sentence: "Source \(offset)", question: nil, recordingFilename: nil, timestamp: nil, duration: nil, date: date.addingTimeInterval(Double(offset)))
            _ = try list.add("replenishment", origin: origin, source: .interview, now: date.addingTimeInterval(Double(offset)))
        }
        XCTAssertEqual(list.words[0].origins.map(\.sentence), ["Source 3", "Source 2", "Source 1"])
        XCTAssertEqual(list.words[0].interviewHitCount, 4)
    }

    func testAutomaticAdditionFiltersFunctionWordsButManualAdditionAllowsThem() throws {
        var list = PracticeWordList()
        XCTAssertNil(try list.add("the", source: .sentence))
        XCTAssertEqual(try list.add("the", source: .manual), "the")
        XCTAssertEqual(list.words.count, 1)
        XCTAssertTrue(PracticeWordList.isFunctionWord("The."))
    }

    func testValidationRejectsNumbersPunctuationAndLengthOutsideBounds() {
        for word in ["a", "a1", "a/b", String(repeating: "a", count: 31)] {
            XCTAssertNotNil(PracticeWordList.validationError(for: word), word)
        }
        XCTAssertNil(PracticeWordList.validationError(for: "well-being"))
        XCTAssertNil(PracticeWordList.validationError(for: "can't"))
    }

    func testStreakRequiresThreeClearsAcrossTwoCalendarDays() throws {
        let sameDay = Date(timeIntervalSince1970: 1_800_000_000)
        let word = PracticeWord(key: "think", word: "think", addedAt: sameDay,
                                attempts: [attempt(nil, .clear, date: sameDay.addingTimeInterval(3)),
                                           attempt(nil, .clear, date: sameDay.addingTimeInterval(2)),
                                           attempt(nil, .clear, date: sameDay.addingTimeInterval(1))])
        XCTAssertEqual(word.streak, 3)
        XCTAssertFalse(word.isPassed)

        var acrossDays = word
        acrossDays.attempts[0].date = sameDay.addingTimeInterval(2 * 86_400)
        acrossDays.attempts[1].date = sameDay.addingTimeInterval(86_400)
        XCTAssertTrue(acrossDays.isPassed)
    }

    func testWholeStreakAcrossDaysPassesEvenWhenLatestThreeShareOneDay() {
        let dayOne = Date(timeIntervalSince1970: 1_800_000_000)
        let dayTwo = dayOne.addingTimeInterval(86_400)
        let word = PracticeWord(key: "think", word: "think", addedAt: dayOne,
                                attempts: [attempt(nil, .clear, date: dayTwo.addingTimeInterval(3)),
                                           attempt(nil, .clear, date: dayTwo.addingTimeInterval(2)),
                                           attempt(nil, .clear, date: dayTwo.addingTimeInterval(1)),
                                           attempt(nil, .clear, date: dayOne)])
        XCTAssertEqual(word.streak, 4)
        XCTAssertTrue(word.isPassed)
    }

    func testFiveClearsOnOneDayDoNotPass() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let attempts = (0..<5).map { attempt(nil, .clear, date: date.addingTimeInterval(Double($0))) }
        let word = PracticeWord(key: "think", word: "think", addedAt: date, attempts: attempts)
        XCTAssertEqual(word.streak, 5)
        XCTAssertFalse(word.isPassed)
    }

    func testFlagAfterEarlierAttemptsResetsStreak() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let word = PracticeWord(key: "think", word: "think", addedAt: date,
                                lastFlaggedAt: date.addingTimeInterval(86_400),
                                attempts: [attempt(nil, .clear, date: date.addingTimeInterval(3 * 86_400)),
                                           attempt(nil, .clear, date: date.addingTimeInterval(86_400)),
                                           attempt(nil, .clear, date: date)])
        XCTAssertEqual(word.streak, 1)
        XCTAssertFalse(word.isPassed)
    }

    func testPassedWordBecomesDueAfterSevenDays() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let attempts = [attempt(nil, .clear, date: date.addingTimeInterval(2 * 86_400)),
                        attempt(nil, .clear, date: date.addingTimeInterval(86_400)),
                        attempt(nil, .clear, date: date)]
        let word = PracticeWord(key: "think", word: "think", addedAt: date, attempts: attempts)
        XCTAssertTrue(word.isPassed)
        XCTAssertFalse(word.isDue(at: date.addingTimeInterval(2 * 86_400 + 6 * 86_400)))
        XCTAssertTrue(word.isDue(at: date.addingTimeInterval(2 * 86_400 + 7 * 86_400)))
    }

    func testRecordCapsAttemptsAndOnlyReturnsPracticeRecordings() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let origin = WordOrigin(sentence: "I said think.", question: nil, recordingFilename: "session.m4a", timestamp: 1, duration: 0.5, date: date)
        var list = PracticeWordList(words: [PracticeWord(key: "think", word: "think", addedAt: date, origins: [origin])])
        var deleted: [String] = []
        for index in 0..<31 {
            deleted += list.record(attempt: attempt("practice-\(index).m4a", date: date.addingTimeInterval(Double(index))), for: "think")
        }
        XCTAssertEqual(list.words[0].attempts.count, DrillRules.maxAttempts)
        XCTAssertTrue(deleted.contains("practice-0.m4a"))
        XCTAssertTrue(deleted.contains("practice-1.m4a"))
        XCTAssertFalse(deleted.contains("session.m4a"))
        XCTAssertEqual(list.words[0].attempts.compactMap(\.recordingFilename).count, DrillRules.keepRecordings)
        let remainingRecordings = list.words[0].attempts.compactMap(\.recordingFilename).sorted()
        XCTAssertEqual(list.remove(key: "think"), remainingRecordings)
    }

    func testStoreRoundTripAndLegacyMissingFields() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let list = PracticeWordList(words: [PracticeWord(key: "think", word: "think", addedAt: date)])
        try PracticeWordStore.save(list, in: root)
        XCTAssertEqual(try PracticeWordStore.load(in: root).list, list)

        let legacy = #"{"words":[{"key":"think","word":"think","addedAt":"2027-01-15T08:00:00Z"}]}"#
        try Data(legacy.utf8).write(to: root.appendingPathComponent("PracticeWords.json"))
        let decoded = try PracticeWordStore.load(in: root).list.words[0]
        XCTAssertEqual(decoded.origins, [])
        XCTAssertEqual(decoded.interviewHitCount, 0)
        XCTAssertEqual(decoded.attempts, [])
    }

    func testOldAttemptDecodesWithoutOptionalTranscript() throws {
        let json = #"{"date":"2027-01-15T08:00:00Z","mode":"word","text":"think","result":"clear"}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let attempt = try decoder.decode(DrillAttempt.self, from: Data(json.utf8))
        XCTAssertNil(attempt.transcript)
    }

    func testMissingStoreLoadsAsEmpty() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let loaded = try PracticeWordStore.load(in: root)
        XCTAssertTrue(loaded.list.words.isEmpty)
        XCTAssertNil(loaded.unreadableFilename)
    }

    func testUnreadableStoreIsRenamedAndReturnsEmptyList() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("not JSON".utf8).write(to: root.appendingPathComponent("PracticeWords.json"))
        let loaded = try PracticeWordStore.load(in: root)
        XCTAssertTrue(loaded.list.words.isEmpty)
        let filename = try XCTUnwrap(loaded.unreadableFilename)
        XCTAssertTrue(filename.hasPrefix("PracticeWords.unreadable-"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(filename).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("PracticeWords.json").path))
    }

    func testOriginUsesWholeWordsRatherThanSubstrings() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let exchange = InterviewExchange(askedAt: date, question: "Question", transcript: "This issue needs review.", recordingFilename: "session.m4a", durationSeconds: 2, review: nil,
                                         metrics: SpeechMetrics(speechStartSeconds: 0, wordsPerMinute: 100, averagePauseSeconds: nil, longPauses: [], lowConfidenceWords: [LowConfidenceWord(word: "is", confidence: 0.2, timestamp: 0.4, duration: 0.2)], averageConfidence: 0.2))
        XCTAssertNil(PracticeWordList().origin(for: "is", in: exchange))
    }

    private func attempt(_ filename: String?, _ result: DrillResult = .clear, date: Date) -> DrillAttempt {
        DrillAttempt(date: date, mode: .word, text: "think", result: result, confidence: nil, heardAs: nil, recordingFilename: filename)
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
