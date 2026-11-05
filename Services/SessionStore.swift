import Foundation

enum SessionStore {
    static func documentsDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("InterviewSpeakingCoach", isDirectory: true)
    }

    static func recordingsDirectory() -> URL {
        documentsDirectory().appendingPathComponent("Recordings", isDirectory: true)
    }

    private static func sessionsDirectory() -> URL {
        documentsDirectory().appendingPathComponent("Sessions", isDirectory: true)
    }

    static func newRecordingURL() throws -> URL {
        let directory = recordingsDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(UUID().uuidString + ".caf")
    }

    static func save(_ session: InterviewSession) throws {
        let directory = sessionsDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(session)
        try data.write(to: directory.appendingPathComponent("\(session.id.uuidString).json"), options: .atomic)
    }

    static func loadAll() -> [InterviewSession] {
        let directory = sessionsDirectory()
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return urls.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? decoder.decode(InterviewSession.self, from: data)
        }.sorted { $0.startedAt > $1.startedAt }
    }
}
