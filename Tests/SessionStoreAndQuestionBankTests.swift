import XCTest
@testable import InterviewSpeakingCoach

final class SessionStoreAndQuestionBankTests: XCTestCase {
    func testDeleteRemovesSessionAndBothRecordings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let recordingDirectory = root.appendingPathComponent("Recordings", isDirectory: true)
        try FileManager.default.createDirectory(at: recordingDirectory, withIntermediateDirectories: true)
        let filenames = ["first.caf", "second.m4a"]
        for filename in filenames {
            try Data([1, 2, 3]).write(to: recordingDirectory.appendingPathComponent(filename))
        }
        let session = makeSession(filenames: filenames)
        try SessionStore.save(session, in: root)
        let sessionURL = root.appendingPathComponent("Sessions", isDirectory: true)
            .appendingPathComponent("\(session.id.uuidString).json")

        try SessionStore.delete(session, in: root)

        XCTAssertFalse(FileManager.default.fileExists(atPath: sessionURL.path))
        for filename in filenames {
            XCTAssertFalse(FileManager.default.fileExists(atPath: recordingDirectory.appendingPathComponent(filename).path))
        }
    }

    func testDeleteToleratesAlreadyMissingRecordings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let session = makeSession(filenames: ["missing.caf"])
        try SessionStore.save(session, in: root)

        XCTAssertNoThrow(try SessionStore.delete(session, in: root))
    }

    func testOrphanCleanupOnlySelectsUnreferencedFilesOlderThan24HoursWithDates() {
        let now = Date(timeIntervalSince1970: 2_000_000)
        let old = now.addingTimeInterval(-24 * 60 * 60 - 1)
        let files = [
            RecordingFile(filename: "referenced.caf", modificationDate: old),
            RecordingFile(filename: "recent.m4a", modificationDate: now.addingTimeInterval(-60)),
            RecordingFile(filename: "unknown-date.m4a", modificationDate: nil),
            RecordingFile(filename: "orphan.m4a", modificationDate: old)
        ]

        XCTAssertEqual(SessionStore.orphanRecordingFilenames(files: files,
                                                              referencedFilenames: ["referenced.caf"],
                                                              now: now), ["orphan.m4a"])
    }

    func testQuestionBankMarkdownTreatsNestedHeadingsAsQuestionsAndDropsDocumentTitles() {
        let markdown = """
# Title
Ignored introduction.
##  Tell me about forecasting.  
First paragraph.

### Detail is now a question.
# A hash line ends the previous question.
## Describe a delay.
"""
        let items = QuestionBankMarkdown.parse(markdown)

        XCTAssertEqual(items.map(\.question),
                       ["Tell me about forecasting.", "Detail is now a question.", "Describe a delay."])
        XCTAssertEqual(items.map(\.modelAnswer), ["First paragraph.", "", ""])
    }

    func testQuestionBankMarkdownAcceptsThreeQuestionHeadingLevels() {
        let markdown = """
# Question bank
## Second level?
Answer two.
### Third level?
Answer three.
#### Fourth level?
Answer four.
# Another title
Text under a title is ignored.
## After the title?
"""
        let items = QuestionBankMarkdown.parse(markdown)

        XCTAssertEqual(items.map(\.question),
                       ["Second level?", "Third level?", "Fourth level?", "After the title?"])
        XCTAssertEqual(items.map(\.modelAnswer), ["Answer two.", "Answer three.", "Answer four.", ""])
    }

    func testPasteResultAppliesIgnoresOrConfirms() {
        XCTAssertEqual(DocumentTextImporter.pasteResult(existing: "", pasted: "New JD"), .apply("New JD"))
        XCTAssertEqual(DocumentTextImporter.pasteResult(existing: "Old JD", pasted: " \n\t "), .ignore)
        XCTAssertEqual(DocumentTextImporter.pasteResult(existing: "Same", pasted: "Same"), .ignore)
        XCTAssertEqual(DocumentTextImporter.pasteResult(existing: "Old JD", pasted: "New JD"), .confirm("New JD"))
        XCTAssertEqual(DocumentTextImporter.pasteResult(existing: "", pasted: "line1\r\nline2"),
                       .apply("line1\nline2"))
        XCTAssertEqual(DocumentTextImporter.pasteResult(existing: "old", pasted: "a\r\nb"),
                       .confirm("a\nb"))
    }

    func testAddToQuestionBankAddsThenUpdatesTheSameQuestion() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try SessionStore.saveQuestionBank([QuestionBankItem(question: "Existing?", modelAnswer: "old")], in: root)

        let added = try SessionStore.addToQuestionBank(
            QuestionBankItem(question: "New?", modelAnswer: "first answer"), in: root)
        XCTAssertEqual(added.added, 1)
        XCTAssertEqual(added.updated, 0)
        XCTAssertEqual(SessionStore.loadQuestionBank(in: root).count, 2)

        let updated = try SessionStore.addToQuestionBank(
            QuestionBankItem(question: "  new?  ", modelAnswer: "second answer"), in: root)
        XCTAssertEqual(updated.added, 0)
        XCTAssertEqual(updated.updated, 1)

        let items = SessionStore.loadQuestionBank(in: root)
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.first { $0.question.lowercased() == "new?" }?.modelAnswer, "second answer")
        XCTAssertEqual(items.first { $0.question == "Existing?" }?.modelAnswer, "old")
    }

    func testQuestionBankMarkdownNormalizesCRLF() {
        let lf = "# Questions\n## Tell me about yourself.\nMy answer.\n## Describe a challenge.\nAnother answer.\n"
        let crlf = lf.replacingOccurrences(of: "\n", with: "\r\n")
        let lhs = QuestionBankMarkdown.parse(lf)
        let rhs = QuestionBankMarkdown.parse(crlf)

        XCTAssertEqual(lhs.map(\.question), rhs.map(\.question))
        XCTAssertEqual(lhs.map(\.modelAnswer), rhs.map(\.modelAnswer))
    }

    func testQuestionBankImportMergeUpdatesMatchingQuestionAndAppendsNewOne() {
        let existing = [QuestionBankItem(question: "Tell me about inventory.", modelAnswer: "Old")]
        let imported = [
            QuestionBankItem(question: "  tell ME about inventory. ", modelAnswer: "Updated"),
            QuestionBankItem(question: "Describe a supplier delay.", modelAnswer: "New")
        ]

        let result = QuestionBankMarkdown.merge(imported, into: existing)

        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.updated, 1)
        XCTAssertEqual(result.items.map(\.question), ["Tell me about inventory.", "Describe a supplier delay."])
        XCTAssertEqual(result.items.map(\.modelAnswer), ["Updated", "New"])
    }

    func testQuestionBankExportRoundTripsAnswersAndMarkdownBody() {
        let items = [
            QuestionBankItem(question: "Describe a planning decision.",
                             modelAnswer: "First paragraph.\n\nSecond paragraph with #tag.\nIn-depth: this is answer text."),
            QuestionBankItem(question: "Tell me about a delay.", modelAnswer: "")
        ]

        let imported = QuestionBankMarkdown.parse(QuestionBankMarkdown.render(items))

        XCTAssertEqual(imported.map(\.question), items.map(\.question))
        XCTAssertEqual(imported.map(\.modelAnswer), items.map(\.modelAnswer))
    }

    func testQuestionBankPersistsAtomicallyInAppFolder() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let items = [QuestionBankItem(question: "A question", modelAnswer: "A sample answer")]

        try SessionStore.saveQuestionBank(items, in: root)
        let data = try Data(contentsOf: root.appendingPathComponent("QuestionBank.json"))
        let loaded = try JSONDecoder().decode([QuestionBankItem].self, from: data)

        XCTAssertEqual(loaded, items)
    }

    @MainActor
    func testQuestionSelectionPrioritizesFollowUpThenBankThenModelThenFallback() {
        let bank = QuestionBankItem(question: "Bank question", modelAnswer: "Bank answer")
        XCTAssertEqual(InterviewCoach.selectNextQuestion(review: review(next: "Probe", isFollowUp: true),
                                                         bankQuestions: [bank], fallback: "Fallback"), .followUp("Probe"))
        XCTAssertEqual(InterviewCoach.selectNextQuestion(review: review(next: "Not a follow-up", isFollowUp: false),
                                                         bankQuestions: [bank], fallback: "Fallback"), .bank(bank))
        XCTAssertEqual(InterviewCoach.selectNextQuestion(review: review(next: "New question", isFollowUp: false),
                                                         bankQuestions: [], fallback: "Fallback"), .model("New question"))
        XCTAssertEqual(InterviewCoach.selectNextQuestion(review: review(next: " ", isFollowUp: true),
                                                         bankQuestions: [], fallback: "Fallback"), .fallback("Fallback"))
    }

    func testModelAnswerFieldsDecodeOldSessionsAndRoundTripNewFields() throws {
        let old = try JSONDecoder().decode(InterviewExchange.self, from: Data(#"{"id":"00000000-0000-0000-0000-000000000001","askedAt":0,"question":"Q","transcript":"A","durationSeconds":1}"#.utf8))
        XCTAssertNil(old.modelAnswer)
        XCTAssertNil(old.modelAnswerSource)
        XCTAssertNil(old.modelAnswerShown)

        let current = InterviewExchange(question: "Q", transcript: "A", recordingFilename: nil,
                                       durationSeconds: 1, review: nil, modelAnswer: "Sample",
                                       modelAnswerSource: .generated, modelAnswerShown: false)
        let roundTripped = try JSONDecoder().decode(InterviewExchange.self, from: JSONEncoder().encode(current))
        XCTAssertEqual(roundTripped, current)
    }

    @MainActor
    func testNextStepStoresFirstQuestionAndPreservesItAcrossRetries() {
        let bank = QuestionBankItem(question: "Bank", modelAnswer: "A")
        let firstAnswer = InterviewCoach.nextStep(isRetry: false,
                                                  pendingNextQuestion: nil,
                                                  isLastQuestion: false,
                                                  review: review(next: "Model question", isFollowUp: false),
                                                  bankQuestions: [bank],
                                                  fallback: "Fallback")
        XCTAssertEqual(firstAnswer, PendingNextQuestion(question: "Bank", bankItem: bank))

        let finalAnswer = InterviewCoach.nextStep(isRetry: false,
                                                  pendingNextQuestion: nil,
                                                  isLastQuestion: true,
                                                  review: review(next: "Ignored", isFollowUp: true),
                                                  bankQuestions: [bank],
                                                  fallback: "Fallback")
        XCTAssertNil(finalAnswer)

        let retry = InterviewCoach.nextStep(isRetry: true,
                                            pendingNextQuestion: firstAnswer,
                                            isLastQuestion: false,
                                            review: review(next: "Different question", isFollowUp: true),
                                            bankQuestions: [],
                                            fallback: "Fallback")
        XCTAssertEqual(retry, firstAnswer)
    }

    @MainActor
    func testPickedModeFollowsBankOrderIgnoresFollowUpAndKeepsNextOnRetry() {
        let a = QuestionBankItem(question: "A", modelAnswer: "a")
        let b = QuestionBankItem(question: "B", modelAnswer: "b")
        let next = InterviewCoach.nextStep(isRetry: false, pendingNextQuestion: nil, isLastQuestion: false,
                                           review: review(next: "Follow up", isFollowUp: true),
                                           bankQuestions: [a, b], fallback: "Fallback", isPickedMode: true)
        XCTAssertEqual(next, PendingNextQuestion(question: "A", bankItem: a))

        let last = InterviewCoach.nextStep(isRetry: false, pendingNextQuestion: nil, isLastQuestion: true,
                                           review: review(next: "Follow up", isFollowUp: true),
                                           bankQuestions: [], fallback: "Fallback", isPickedMode: true)
        XCTAssertNil(last)

        let exhausted = InterviewCoach.nextStep(isRetry: false, pendingNextQuestion: nil, isLastQuestion: false,
                                                review: review(next: "Model", isFollowUp: false),
                                                bankQuestions: [], fallback: "Fallback", isPickedMode: true)
        XCTAssertNil(exhausted)

        let retry = InterviewCoach.nextStep(isRetry: true, pendingNextQuestion: next, isLastQuestion: false,
                                            review: review(next: "Other", isFollowUp: true),
                                            bankQuestions: [b], fallback: "Fallback", isPickedMode: true)
        XCTAssertEqual(retry, next)
    }

    func testAnswerNumberingWithoutRetries() {
        XCTAssertEqual(InterviewAnswerNumbering.prefixes(for: makeNumberingExchanges([nil, nil, nil])),
                       ["Q1", "Q2", "Q3"])
    }

    func testAnswerNumberingCountsRepeatedAnswersForSameQuestion() {
        XCTAssertEqual(InterviewAnswerNumbering.prefixes(for: makeNumberingExchanges([nil, true, true])),
                       [L("Q1"), L("Q\(1) · 重答 \(1)"), L("Q\(1) · 重答 \(2)")])
    }

    func testAnswerNumberingResetsRetryCountForInterleavedQuestions() {
        XCTAssertEqual(InterviewAnswerNumbering.prefixes(for: makeNumberingExchanges([nil, true, nil, true, nil])),
                       [L("Q1"), L("Q\(1) · 重答 \(1)"), L("Q2"), L("Q\(2) · 重答 \(1)"), L("Q3")])
    }

    func testAnsweredQuestionCountExcludesRetriesAndIsRetryRoundTrips() throws {
        var session = makeSession(filenames: ["a", "b"])
        session.exchanges[1].isRetry = true
        XCTAssertEqual(session.answeredQuestionCount, 1)

        let old = try JSONDecoder().decode(InterviewExchange.self, from: Data(#"{"id":"00000000-0000-0000-0000-000000000001","askedAt":0,"question":"Q","transcript":"A","durationSeconds":1}"#.utf8))
        XCTAssertNil(old.isRetry)
        let back = try JSONDecoder().decode(InterviewExchange.self, from: JSONEncoder().encode(session.exchanges[1]))
        XCTAssertEqual(back.isRetry, true)
    }

    func testTextNormalizationRemovesBOMAndNormalizesLineEndings() {
        XCTAssertEqual(DocumentTextImporter.normalizeText("\u{FEFF}a\r\nb\rc"), "a\nb\nc")
    }

    private func makeSession(filenames: [String]) -> InterviewSession {
        InterviewSession(jobTitle: "Test", strictMode: false, targetQuestions: filenames.count,
                         exchanges: filenames.map {
                             InterviewExchange(question: "Q", transcript: "A", recordingFilename: $0,
                                               durationSeconds: 1, review: nil)
                         })
    }

    private func makeNumberingExchanges(_ retries: [Bool?]) -> [InterviewExchange] {
        retries.map { retry in
            InterviewExchange(question: "Q", transcript: "A", recordingFilename: nil,
                              durationSeconds: 1, review: nil, isRetry: retry)
        }
    }

    private func review(next: String?, isFollowUp: Bool?) -> CoachReview {
        CoachReview(relevance: nil, specificity: nil, structure: nil, grammar: nil,
                    fluency: nil, clarity: nil, grammarIssues: nil, notes: nil,
                    suggestedAnswer: nil, nextQuestion: next, isFollowUp: isFollowUp)
    }
}
