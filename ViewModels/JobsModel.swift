import Foundation
import Combine

/// Owns the list of jobs. `AppSettings` keeps the five fields of the *active* job as a working copy,
/// because the prompts and `LLMConfiguration` read them and `LLMClient.swift` must not change.
@MainActor
final class JobsModel: ObservableObject {
    @Published private(set) var jobs: [JobProfile] = []

    private let settings: AppSettings
    private let root: URL
    private let moveFile: (URL, URL) throws -> Void
    private var cancellables: Set<AnyCancellable> = []
    private var flushTask: Task<Void, Never>?
    private var canWriteJobs = true

    init(settings: AppSettings,
         root: URL = JobStore.directory(),
         moveFile: ((URL, URL) throws -> Void)? = nil) {
        self.settings = settings
        self.root = root
        self.moveFile = moveFile ?? { try FileManager.default.moveItem(at: $0, to: $1) }
        migrateIfNeeded()
        observeSettings()
    }

    var activeJob: JobProfile? {
        jobs.first { $0.id.uuidString == settings.activeJobID }
    }

    // MARK: - Loading and migration

    private func migrateIfNeeded() {
        switch JobStore.load(in: root) {
        case .missing:
            migrateFromSettings()
        case .unreadable:
            guard quarantineUnreadableFile() else {
                canWriteJobs = false
                migrateFromSettings()
                return
            }
            migrateFromSettings()
        case .loaded(let stored):
            jobs = stored
            guard let active = stored.first(where: { $0.id.uuidString == settings.activeJobID }) else {
                let first = stored[0]
                settings.activeJobID = first.id.uuidString
                apply(first)
                return
            }
            // A valid id: settings stay the working copy, they are not overwritten on launch.
            _ = active
        }
    }

    private func migrateFromSettings() {
        let first = JobProfile(title: settings.jobTitle,
                               jobDescription: settings.jobDescription,
                               jobDescriptionFilename: settings.jobDescriptionFilename,
                               resumeNotes: settings.resumeNotes,
                               resumeNotesFilename: settings.resumeNotesFilename,
                               questions: [])
        jobs = [first]
        settings.activeJobID = first.id.uuidString
        try? saveJobs()
    }

    private func quarantineUnreadableFile() -> Bool {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let backup = root.appendingPathComponent("Jobs.unreadable-\(formatter.string(from: Date())).json")
        do {
            try moveFile(JobStore.fileURL(in: root), backup)
            return true
        } catch {
            return false
        }
    }

    private func saveJobs() throws {
        guard canWriteJobs else { return }
        try JobStore.save(jobs, in: root)
    }

    private func observeSettings() {
        let changes: [AnyPublisher<Void, Never>] = [
            settings.$jobTitle,
            settings.$jobDescription,
            settings.$jobDescriptionFilename,
            settings.$resumeNotes,
            settings.$resumeNotesFilename
        ].map { $0.dropFirst().map { _ in () }.eraseToAnyPublisher() }

        Publishers.MergeMany(changes)
            .sink { [weak self] in self?.scheduleFlush() }
            .store(in: &cancellables)
    }

    private func scheduleFlush() {
        flushTask?.cancel()
        flushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    // MARK: - Writing back

    /// Copies the five working-copy fields into the active job and saves.
    func flush() {
        flushTask?.cancel()
        flushTask = nil
        guard let index = jobs.firstIndex(where: { $0.id.uuidString == settings.activeJobID }) else { return }
        jobs[index].title = settings.jobTitle
        jobs[index].jobDescription = settings.jobDescription
        jobs[index].jobDescriptionFilename = settings.jobDescriptionFilename
        jobs[index].resumeNotes = settings.resumeNotes
        jobs[index].resumeNotesFilename = settings.resumeNotesFilename
        try? saveJobs()
    }

    private func apply(_ job: JobProfile) {
        settings.jobTitle = job.title
        settings.jobDescription = job.jobDescription
        settings.jobDescriptionFilename = job.jobDescriptionFilename
        settings.resumeNotes = job.resumeNotes
        settings.resumeNotesFilename = job.resumeNotesFilename
    }

    // MARK: - Switching

    func select(_ id: UUID) {
        guard id.uuidString != settings.activeJobID else { return }
        flush()
        guard let job = jobs.first(where: { $0.id == id }) else { return }
        // The id goes first: the write-back then lands on the new job, where the values are equal.
        settings.activeJobID = job.id.uuidString
        apply(job)
    }

    func addJob() {
        flush()
        let job = JobProfile(title: L("新岗位"),
                             jobDescription: "",
                             jobDescriptionFilename: "",
                             resumeNotes: "",
                             resumeNotesFilename: "",
                             questions: [])
        jobs.append(job)
        try? saveJobs()
        settings.activeJobID = job.id.uuidString
        apply(job)
    }

    /// Only refuses the last job. Practice records keep their own `jobTitle`, so nothing else is deleted.
    func delete(_ id: UUID) {
        guard jobs.count > 1, let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        let wasActive = jobs[index].id.uuidString == settings.activeJobID
        jobs.remove(at: index)
        try? saveJobs()
        if wasActive, let next = jobs.first {
            settings.activeJobID = next.id.uuidString
            apply(next)
        }
    }

    // MARK: - This job's questions

    func questions(for id: UUID) -> [QuestionBankItem] {
        jobs.first { $0.id == id }?.questions ?? []
    }

    func setQuestions(_ items: [QuestionBankItem], for id: UUID) throws {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].questions = items
        try saveJobs()
    }

    /// Used by the practice screen's 存入题库: the answer was written for this job's JD and resume.
    @discardableResult
    func addToActiveJobQuestions(_ item: QuestionBankItem) throws -> QuestionBankMergeResult? {
        guard let index = jobs.firstIndex(where: { $0.id.uuidString == settings.activeJobID }) else { return nil }
        let merged = QuestionBankMarkdown.merge([item], into: jobs[index].questions)
        jobs[index].questions = merged.items
        try saveJobs()
        return merged
    }
}
