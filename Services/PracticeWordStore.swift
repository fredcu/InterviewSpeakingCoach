import Foundation

enum PracticeWordStore {
    static func documentsDirectory() -> URL {
        SessionStore.documentsDirectory()
    }

    static func save(_ list: PracticeWordList) throws {
        try save(list, in: documentsDirectory())
    }

    static func save(_ list: PracticeWordList, in root: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(list).write(to: root.appendingPathComponent("PracticeWords.json"), options: .atomic)
    }

    static func load() throws -> (list: PracticeWordList, unreadableFilename: String?) {
        try load(in: documentsDirectory())
    }

    static func load(in root: URL) throws -> (list: PracticeWordList, unreadableFilename: String?) {
        let url = root.appendingPathComponent("PracticeWords.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return (PracticeWordList(), nil) }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return (try decoder.decode(PracticeWordList.self, from: data), nil)
        } catch {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
            let filename = "PracticeWords.unreadable-\(formatter.string(from: Date())).json"
            let unreadableURL = root.appendingPathComponent(filename)
            try FileManager.default.moveItem(at: url, to: unreadableURL)
            return (PracticeWordList(), filename)
        }
    }
}
