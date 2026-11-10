import Foundation

struct RecordingFile: Equatable {
    let filename: String
    let modificationDate: Date?
}

enum SessionStore {
    static func documentsDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("InterviewSpeakingCoach", isDirectory: true)
    }

    static func recordingsDirectory() -> URL {
        documentsDirectory().appendingPathComponent("Recordings", isDirectory: true)
    }

    static func newRecordingURL() throws -> URL {
        let directory = recordingsDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(UUID().uuidString + ".m4a")
    }

    static func save(_ session: InterviewSession) throws {
        try save(session, in: documentsDirectory())
    }

    static func save(_ session: InterviewSession, in root: URL) throws {
        let directory = root.appendingPathComponent("Sessions", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(session)
        try data.write(to: directory.appendingPathComponent("\(session.id.uuidString).json"), options: .atomic)
    }

    static func loadAll() -> [InterviewSession] {
        loadAll(in: documentsDirectory())
    }

    static func loadAll(in root: URL) -> [InterviewSession] {
        (try? loadSessions(in: root).sessions) ?? []
    }

    static func loadSessions(in root: URL) throws -> (sessions: [InterviewSession], unreadableJSONCount: Int) {
        let manager = FileManager.default
        let directory = root.appendingPathComponent("Sessions", isDirectory: true)
        guard manager.fileExists(atPath: directory.path) else { return ([], 0) }
        let urls = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var sessions: [InterviewSession] = []
        var unreadableJSONCount = 0
        for url in urls where url.pathExtension == "json" {
            do {
                guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
                sessions.append(try decoder.decode(InterviewSession.self, from: Data(contentsOf: url)))
            } catch {
                unreadableJSONCount += 1
            }
        }
        return (sessions.sorted { $0.startedAt > $1.startedAt }, unreadableJSONCount)
    }

    static func delete(_ session: InterviewSession) throws {
        try delete(session, in: documentsDirectory())
    }

    static func delete(_ session: InterviewSession, in root: URL) throws {
        let manager = FileManager.default
        let recordingDirectory = root.appendingPathComponent("Recordings", isDirectory: true)
        for filename in Set(session.exchanges.compactMap(\.recordingFilename)) {
            let safeFilename = URL(fileURLWithPath: filename).lastPathComponent
            guard safeFilename == filename, safeFilename != ".", safeFilename != ".." else { continue }
            let url = recordingDirectory.appendingPathComponent(safeFilename)
            if manager.fileExists(atPath: url.path) { try manager.removeItem(at: url) }
        }
        let sessionURL = root.appendingPathComponent("Sessions", isDirectory: true)
            .appendingPathComponent("\(session.id.uuidString).json")
        if manager.fileExists(atPath: sessionURL.path) { try manager.removeItem(at: sessionURL) }
    }

    static func loadQuestionBank() -> [QuestionBankItem] {
        loadQuestionBank(in: documentsDirectory().appendingPathComponent("InterviewSpeakingCoach", isDirectory: true))
    }

    static func loadQuestionBank(in root: URL) -> [QuestionBankItem] {
        let url = root.appendingPathComponent("QuestionBank.json")
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([QuestionBankItem].self, from: data)) ?? []
    }

    /// Adds one item with the same rule as `QuestionBankMarkdown.merge`: a question that is already
    /// there (ignoring case and surrounding spaces) has its answer updated instead.
    static func addToQuestionBank(_ item: QuestionBankItem) throws -> QuestionBankMergeResult {
        try addToQuestionBank(item, in: documentsDirectory().appendingPathComponent("InterviewSpeakingCoach", isDirectory: true))
    }

    static func addToQuestionBank(_ item: QuestionBankItem, in root: URL) throws -> QuestionBankMergeResult {
        let merged = QuestionBankMarkdown.merge([item], into: loadQuestionBank(in: root))
        try saveQuestionBank(merged.items, in: root)
        return merged
    }

    static func saveQuestionBank(_ items: [QuestionBankItem]) throws {
        try saveQuestionBank(items, in: documentsDirectory().appendingPathComponent("InterviewSpeakingCoach", isDirectory: true))
    }

    static func saveQuestionBank(_ items: [QuestionBankItem], in root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(items).write(to: root.appendingPathComponent("QuestionBank.json"), options: .atomic)
    }

    static func orphanRecordingFilenames(files: [RecordingFile],
                                         referencedFilenames: Set<String>,
                                         now: Date) -> [String] {
        let cutoff = now.addingTimeInterval(-24 * 60 * 60)
        return files.compactMap { file in
            guard !referencedFilenames.contains(file.filename),
                  let date = file.modificationDate,
                  date < cutoff else { return nil }
            return file.filename
        }
    }

    static func cleanOrphanRecordings(now: Date = Date()) throws {
        try cleanOrphanRecordings(in: documentsDirectory(), now: now)
    }

    static func cleanOrphanRecordings(in root: URL, now: Date = Date()) throws {
        let manager = FileManager.default
        let load = try loadSessions(in: root)
        guard load.unreadableJSONCount == 0 else { return }
        let directory = root.appendingPathComponent("Recordings", isDirectory: true)
        guard manager.fileExists(atPath: directory.path) else { return }
        let urls = try manager.contentsOfDirectory(at: directory,
                                                   includingPropertiesForKeys: [.contentModificationDateKey],
                                                   options: [.skipsSubdirectoryDescendants])
        let files = urls.compactMap { url -> RecordingFile? in
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey]),
                  values.isRegularFile == true else { return nil }
            return RecordingFile(filename: url.lastPathComponent,
                                 modificationDate: values.contentModificationDate)
        }
        let referenced = Set(load.sessions.flatMap { $0.exchanges.compactMap(\.recordingFilename) })
        for filename in orphanRecordingFilenames(files: files, referencedFilenames: referenced, now: now) {
            let url = directory.appendingPathComponent(filename)
            if manager.fileExists(atPath: url.path) { try manager.removeItem(at: url) }
        }
    }

    static func recordingStorageBytes() -> Int64 {
        let manager = FileManager.default
        let urls = (try? manager.contentsOfDirectory(at: recordingsDirectory(),
                                                     includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                                                     options: [.skipsSubdirectoryDescendants])) ?? []
        return urls.reduce(Int64(0)) { total, url in
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return total }
            return total + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }
}
