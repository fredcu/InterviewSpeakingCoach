import Foundation

/// Append-only token usage log. Stores numbers only: never request or response text, never the key.
enum UsageLog {
    struct Entry: Codable, Equatable {
        var time: String
        var provider: String
        var model: String
        var task: String
        var promptTokens: Int
        var cachedTokens: Int
        var completionTokens: Int
    }

    struct Totals: Equatable {
        var promptTokens = 0
        var cachedTokens = 0
        var completionTokens = 0
    }

    static let fileName = "usage-log.jsonl"

    static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = base.appendingPathComponent("InterviewSpeakingCoach", isDirectory: true)
        return folder.appendingPathComponent(fileName)
    }

    static func entry(provider: ModelProvider,
                      model: String,
                      task: LLMTask,
                      promptTokens: Int,
                      cachedTokens: Int?,
                      completionTokens: Int,
                      now: Date = Date()) -> Entry {
        Entry(time: isoString(from: now),
              provider: provider.rawValue,
              model: model,
              task: task.rawValue,
              promptTokens: promptTokens,
              cachedTokens: cachedTokens ?? 0,
              completionTokens: completionTokens)
    }

    static func append(_ entry: Entry, to url: URL = defaultFileURL) {
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(entry) else { return }
        var line = data
        line.append(0x0A)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }

    /// Corrupt lines are skipped instead of failing the whole file.
    static func entries(at url: URL = defaultFileURL) -> [Entry] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n", omittingEmptySubsequences: true).compactMap { line in
            guard let data = line.data(using: .utf8) else { return nil }
            return try? JSONDecoder().decode(Entry.self, from: data)
        }
    }

    /// Totals for the local calendar day of `now`.
    static func today(provider: ModelProvider,
                      fileURL: URL = defaultFileURL,
                      calendar: Calendar = .current,
                      now: Date = Date()) -> Totals {
        var totals = Totals()
        let raw = provider.rawValue
        for entry in entries(at: fileURL) {
            guard entry.provider == raw,
                  let time = date(from: entry.time),
                  calendar.isDate(time, inSameDayAs: now) else { continue }
            totals.promptTokens += entry.promptTokens
            totals.cachedTokens += entry.cachedTokens
            totals.completionTokens += entry.completionTokens
        }
        return totals
    }

    static func isoString(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func date(from text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}
