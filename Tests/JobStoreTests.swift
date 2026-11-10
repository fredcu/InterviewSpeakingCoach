import XCTest
@testable import InterviewSpeakingCoach

private func storedJobs(in root: URL) -> [JobProfile] {
    guard case .loaded(let jobs) = JobStore.load(in: root) else { return [] }
    return jobs
}

@MainActor
final class JobStoreTests: XCTestCase {
    private func makeRoot() -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("jobs-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeSettings() -> AppSettings {
        AppSettings(defaults: UserDefaults(suiteName: "JP-1-\(UUID().uuidString)")!)
    }

    // MARK: 1. Migration

    func testFirstLaunchBuildsOneJobFromSettingsAndDoesNotRepeat() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try SessionStore.saveQuestionBank([QuestionBankItem(question: "General?", modelAnswer: "g")], in: root)
        let settings = makeSettings()
        settings.jobTitle = "Inventory Lead"
        settings.jobDescription = "JD body"
        settings.jobDescriptionFilename = "jd.txt"
        settings.resumeNotes = "Resume body"
        settings.resumeNotesFilename = "cv.pdf"

        let model = JobsModel(settings: settings, root: root)
        XCTAssertEqual(model.jobs.count, 1)
        let job = try XCTUnwrap(model.jobs.first)
        XCTAssertEqual(job.title, "Inventory Lead")
        XCTAssertEqual(job.jobDescription, "JD body")
        XCTAssertEqual(job.jobDescriptionFilename, "jd.txt")
        XCTAssertEqual(job.resumeNotes, "Resume body")
        XCTAssertEqual(job.resumeNotesFilename, "cv.pdf")
        XCTAssertEqual(job.questions, [])
        XCTAssertEqual(settings.activeJobID, job.id.uuidString)
        XCTAssertEqual(storedJobs(in: root).map(\.id), [job.id])
        XCTAssertEqual(SessionStore.loadQuestionBank(in: root).count, 1, "the general bank is not migrated")

        let again = JobsModel(settings: settings, root: root)
        XCTAssertEqual(again.jobs.count, 1)
        XCTAssertEqual(again.jobs.first?.id, job.id)
    }

    func testAnUnknownActiveIDFallsBackToTheFirstJob() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let saved = JobProfile(title: "Stored", jobDescription: "stored jd", jobDescriptionFilename: "",
                               resumeNotes: "stored resume", resumeNotesFilename: "", questions: [])
        try JobStore.save([saved], in: root)
        let settings = makeSettings()
        settings.activeJobID = "not-a-job"

        let model = JobsModel(settings: settings, root: root)
        XCTAssertEqual(model.jobs.count, 1)
        XCTAssertEqual(settings.activeJobID, saved.id.uuidString)
        XCTAssertEqual(settings.jobTitle, "Stored")
        XCTAssertEqual(settings.resumeNotes, "stored resume")
    }

    func testUnreadableJobsFileIsQuarantinedBeforeMigration() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = Data("{broken json".utf8)
        try original.write(to: JobStore.fileURL(in: root))
        let settings = makeSettings()
        settings.jobTitle = "Inventory Lead"
        settings.jobDescription = "JD body"

        let model = JobsModel(settings: settings, root: root)

        let backups = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.range(of: #"^Jobs\.unreadable-\d{8}-\d{6}\.json$"#, options: .regularExpression) != nil }
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: backups[0]), original)
        XCTAssertEqual(storedJobs(in: root).count, 1)
        XCTAssertEqual(model.activeJob?.title, "Inventory Lead")
        XCTAssertEqual(model.activeJob?.jobDescription, "JD body")
    }

    func testEmptyJobsArrayMigratesWithoutQuarantine() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("[]".utf8).write(to: JobStore.fileURL(in: root))
        let settings = makeSettings()
        settings.jobTitle = "Migrated job"

        let model = JobsModel(settings: settings, root: root)

        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        XCTAssertFalse(files.contains { $0.lastPathComponent.hasPrefix("Jobs.unreadable-") })
        XCTAssertEqual(storedJobs(in: root).count, 1)
        XCTAssertEqual(model.activeJob?.title, "Migrated job")
    }

    func testFailedQuarantinePreservesFileAndDisablesAllJobWrites() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = Data("{broken json".utf8)
        let file = JobStore.fileURL(in: root)
        try original.write(to: file)
        let settings = makeSettings()
        settings.jobTitle = "Temporary job"
        let model = JobsModel(settings: settings, root: root, moveFile: { _, _ in
            throw CocoaError(.fileWriteNoPermission)
        })

        XCTAssertEqual(model.jobs.count, 1)
        XCTAssertEqual(model.activeJob?.title, "Temporary job")
        settings.jobDescription = "changed in memory"
        model.flush()
        model.addJob()
        let activeID = try XCTUnwrap(model.activeJob?.id)
        try model.setQuestions([QuestionBankItem(question: "Saved?", modelAnswer: "answer")], for: activeID)
        try model.addToActiveJobQuestions(QuestionBankItem(question: "Another?", modelAnswer: "answer"))
        model.delete(activeID)
        model.flush()

        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.map(\.lastPathComponent), ["Jobs.json"])
        XCTAssertEqual(try Data(contentsOf: file), original)
    }

    // MARK: 2. Combined questions

    func testCombinedQuestionsPutTheJobFirstAndDropDuplicates() {
        let job = [QuestionBankItem(question: "Shared?", modelAnswer: "job answer"),
                   QuestionBankItem(question: "Job only?", modelAnswer: "j")]
        let general = [QuestionBankItem(question: "  shared? ", modelAnswer: "general answer"),
                       QuestionBankItem(question: "General only?", modelAnswer: "g")]

        let combined = JobStore.combinedQuestions(job: job, general: general)

        XCTAssertEqual(combined.map(\.question), ["Shared?", "Job only?", "General only?"])
        XCTAssertEqual(combined.first?.modelAnswer, "job answer")
        XCTAssertTrue(JobStore.combinedQuestions(job: [], general: []).isEmpty)
    }

    func testPracticeQuestionsReadBothFiles() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let job = JobProfile(title: "A", jobDescription: "", jobDescriptionFilename: "",
                             resumeNotes: "", resumeNotesFilename: "",
                             questions: [QuestionBankItem(question: "Job?", modelAnswer: "j")])
        try JobStore.save([job], in: root)
        try SessionStore.saveQuestionBank([QuestionBankItem(question: "General?", modelAnswer: "g")], in: root)

        let questions = JobStore.loadPracticeQuestions(activeJobID: job.id.uuidString, in: root)

        XCTAssertEqual(questions.map(\.question), ["Job?", "General?"])
        XCTAssertEqual(JobStore.loadPracticeQuestions(activeJobID: "unknown", in: root).map(\.question),
                       ["General?"])
    }

    func testPracticeQuestionsIgnoreAnUnreadableJobFile() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let original = Data("not json".utf8)
        try original.write(to: JobStore.fileURL(in: root))
        try SessionStore.saveQuestionBank([QuestionBankItem(question: "General?", modelAnswer: "g")], in: root)

        XCTAssertEqual(JobStore.loadPracticeQuestions(activeJobID: UUID().uuidString, in: root).map(\.question),
                       ["General?"])
        XCTAssertEqual(try Data(contentsOf: JobStore.fileURL(in: root)), original)
    }

    func testClearModelAnswerCacheClearsDisplayedAnswer() async {
        let coach = InterviewCoach()
        let settings = makeSettings()
        let ready = expectation(description: "picked question is ready")
        let observation = coach.$phase.sink { if $0 == .ready { ready.fulfill() } }
        coach.start(settings: settings,
                    selectedQuestions: [QuestionBankItem(question: "Question?", modelAnswer: "Example")])
        await fulfillment(of: [ready], timeout: 2)

        XCTAssertEqual(coach.currentModelAnswer, "Example")
        coach.clearModelAnswerCache()
        XCTAssertNil(coach.currentModelAnswer)
        XCTAssertNil(coach.currentModelAnswerSource)
        XCTAssertFalse(coach.isGeneratingModelAnswer)
        withExtendedLifetime(observation) {}
    }

@MainActor
final class JobsModelWriteTests: XCTestCase {
    private func makeRoot() -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("jobs-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeSettings() -> AppSettings {
        AppSettings(defaults: UserDefaults(suiteName: "JP-1-\(UUID().uuidString)")!)
    }

    // MARK: 3. Write-back

    func testFlushWritesOnlyTheActiveJob() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = makeSettings()
        settings.jobTitle = "A"
        let model = JobsModel(settings: settings, root: root)
        model.addJob()

        settings.jobDescription = "changed for the second job"
        model.flush()

        let stored = storedJobs(in: root)
        XCTAssertEqual(stored.count, 2)
        XCTAssertEqual(stored[0].jobDescription, "")
        XCTAssertEqual(stored[1].jobDescription, "changed for the second job")
    }

    // MARK: 4. Switching

    func testSwitchingSavesPendingChangesAndRestoresEachJobsFields() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = makeSettings()
        settings.jobTitle = "A"
        let model = JobsModel(settings: settings, root: root)
        model.addJob()
        settings.jobTitle = "B title"

        let first = try XCTUnwrap(model.jobs.first)
        model.select(first.id)

        XCTAssertEqual(settings.jobTitle, "A")
        XCTAssertEqual(storedJobs(in: root)[1].title, "B title", "B's pending change was saved first")

        settings.jobDescription = "A jd"
        model.select(model.jobs[1].id)
        XCTAssertEqual(settings.jobTitle, "B title")
        XCTAssertEqual(settings.jobDescription, "")

        model.select(model.jobs[0].id)
        XCTAssertEqual(settings.jobDescription, "A jd")
    }

    // MARK: 5. Delete

    func testDeleteRefusesTheLastJobAndSwitchesAwayFromADeletedOne() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = makeSettings()
        settings.jobTitle = "A"
        let model = JobsModel(settings: settings, root: root)

        model.delete(model.jobs[0].id)
        XCTAssertEqual(model.jobs.count, 1)

        model.addJob()
        XCTAssertEqual(model.jobs.count, 2)
        model.delete(model.jobs[1].id)

        XCTAssertEqual(model.jobs.count, 1)
        XCTAssertEqual(model.jobs[0].title, "A")
        XCTAssertEqual(settings.activeJobID, model.jobs[0].id.uuidString)
        XCTAssertEqual(settings.jobTitle, "A")
    }

    // MARK: 7. 存入题库 goes to this job

    func testSaveToBankAddsToTheActiveJobOnly() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try SessionStore.saveQuestionBank([QuestionBankItem(question: "General?", modelAnswer: "g")], in: root)
        let settings = makeSettings()
        let model = JobsModel(settings: settings, root: root)

        let added = try model.addToActiveJobQuestions(QuestionBankItem(question: "Job question?", modelAnswer: "a"))
        XCTAssertEqual(added?.added, 1)
        XCTAssertEqual(model.activeJob?.questions.map(\.question), ["Job question?"])
        XCTAssertEqual(storedJobs(in: root).first?.questions.count, 1)
        XCTAssertEqual(SessionStore.loadQuestionBank(in: root).map(\.question), ["General?"], "general stays untouched")

        let updated = try model.addToActiveJobQuestions(QuestionBankItem(question: " job question? ", modelAnswer: "b"))
        XCTAssertEqual(updated?.updated, 1)
        XCTAssertEqual(model.activeJob?.questions.count, 1)
        XCTAssertEqual(model.activeJob?.questions.first?.modelAnswer, "b")
    }
}

final class InterviewSessionJobTests: XCTestCase {
    // MARK: 6. jobID coding

    func testJobIDRoundTripsAndOlderRecordsStillDecode() throws {
        let id = UUID()
        let session = InterviewSession(jobTitle: "T", jobID: id, strictMode: false, targetQuestions: 2)
        let back = try JSONDecoder().decode(InterviewSession.self, from: JSONEncoder().encode(session))
        XCTAssertEqual(back.jobID, id)

        let legacy = #"{"id":"00000000-0000-0000-0000-000000000001","startedAt":0,"jobTitle":"T","strictMode":false,"targetQuestions":2,"exchanges":[]}"#
        let old = try JSONDecoder().decode(InterviewSession.self, from: Data(legacy.utf8))
        XCTAssertNil(old.jobID)
    }
}

}
