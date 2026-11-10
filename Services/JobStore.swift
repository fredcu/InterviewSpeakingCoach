import Foundation

/// One job Fred is preparing for. Every job keeps its own JD, its own tailored resume notes and
/// its own questions; `QuestionBank.json` holds the questions that are shared by all jobs.
struct JobProfile: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var jobDescription: String
    var jobDescriptionFilename: String
    var resumeNotes: String
    var resumeNotesFilename: String
    var questions: [QuestionBankItem]
    var createdAt: Date = Date()
}

enum JobStoreLoad {
    case missing
    case loaded([JobProfile])
    case unreadable
}

enum JobStore {
    static func directory() -> URL {
        SessionStore.documentsDirectory().appendingPathComponent("InterviewSpeakingCoach", isDirectory: true)
    }

    static func fileURL(in root: URL) -> URL {
        root.appendingPathComponent("Jobs.json")
    }

    static func load(in root: URL) -> JobStoreLoad {
        let url = fileURL(in: root)
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let jobs = try decoder.decode([JobProfile].self, from: Data(contentsOf: url))
            return jobs.isEmpty ? .missing : .loaded(jobs)
        } catch {
            return .unreadable
        }
    }

    static func save(_ jobs: [JobProfile], in root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(jobs).write(to: fileURL(in: root), options: .atomic)
    }

    /// Job questions first, then the general bank. A question that appears in both (ignoring case
    /// and surrounding spaces) is kept once, as the job's version.
    static func combinedQuestions(job: [QuestionBankItem], general: [QuestionBankItem]) -> [QuestionBankItem] {
        let jobKeys = Set(job.map { questionKey($0.question) })
        return job + general.filter { !jobKeys.contains(questionKey($0.question)) }
    }

    /// The list every practice screen picks from: this job's questions plus the general bank.
    static func loadPracticeQuestions(activeJobID: String, in root: URL) -> [QuestionBankItem] {
        let jobQuestions: [QuestionBankItem]
        if case .loaded(let jobs) = load(in: root) {
            jobQuestions = jobs.first { $0.id.uuidString == activeJobID }?.questions ?? []
        } else {
            jobQuestions = []
        }
        return combinedQuestions(job: jobQuestions, general: SessionStore.loadQuestionBank(in: root))
    }

    static func loadPracticeQuestions(activeJobID: String) -> [QuestionBankItem] {
        loadPracticeQuestions(activeJobID: activeJobID, in: directory())
    }

    private static func questionKey(_ question: String) -> String {
        question.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
