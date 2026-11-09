import Foundation

/// One JSON value; `null` is explicit so every event carries the full field set.
enum OnDeviceJSON: Encodable {
    case string(String)
    case int(Int)
    case int64(Int64)
    case double(Double)
    case bool(Bool)
    case null

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .int64(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    static func optional(_ value: String?) -> OnDeviceJSON { value.map { .string($0) } ?? .null }
    static func optional(_ value: Int?) -> OnDeviceJSON { value.map { .int($0) } ?? .null }
    static func optional(_ value: Int64?) -> OnDeviceJSON { value.map { .int64($0) } ?? .null }
    static func optional(_ value: Double?) -> OnDeviceJSON { value.map { .double($0) } ?? .null }
    static func optional(_ value: Bool?) -> OnDeviceJSON { value.map { .bool($0) } ?? .null }
}

/// One finished `generate` call, with everything the reviewer needs to judge output quality.
struct OnDeviceGenerateRecord {
    var model: OnDeviceModel
    var task: LLMTask
    /// `ok` / `error` / `cancelled`.
    var outcome: String
    var error: String?
    var systemPromptCharacters: Int
    var userPrompt: String
    var output: String?
    var hadThinkTags: Bool
    var promptTokens: Int?
    var completionTokens: Int?
    var maxTokens: Int
    var hitMaxTokens: Bool
    var ttftSeconds: Double?
    var totalSeconds: Double?
    var tokensPerSecond: Double?
    var physFootprintPeakBytes: Int64?
    var availableMemoryStartBytes: Int64?
    var availableMemoryEndBytes: Int64?
    var thermalStateStart: String?
    var thermalStateEnd: String?
    var coldLoad: Bool
}

/// Append-only JSONL log for on-device work. It records prompts and outputs (Fred reviews output
/// quality) but never the system prompt, which contains the JD and the resume.
enum OnDeviceLog {
    static let fileName = "ondevice-log.jsonl"
    static let inflightFileName = "ondevice-inflight.json"

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("InterviewSpeakingCoach", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    static func inflightFileURL(for logURL: URL? = nil) -> URL {
        (logURL ?? defaultFileURL()).deletingLastPathComponent()
            .appendingPathComponent(inflightFileName)
    }

    // MARK: - Device facts

    static var deviceIdentifier: String {
        var info = utsname()
        uname(&info)
        let mirror = Mirror(reflecting: info.machine)
        let bytes = mirror.children.compactMap { $0.value as? Int8 }.filter { $0 != 0 }
        return String(bytes: bytes.map { UInt8(bitPattern: $0) }, encoding: .utf8) ?? "unknown"
    }

    static var physicalMemoryBytes: Int64 {
        Int64(ProcessInfo.processInfo.physicalMemory)
    }

    static var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        if short.isEmpty { return build }
        return build.isEmpty ? short : "\(short) (\(build))"
    }

    static func thermalStateName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    static func isoTimestamp(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    // MARK: - Writing

    static func baseFields(event: String,
                           model: OnDeviceModel?,
                           date: Date = Date()) -> [String: OnDeviceJSON] {
        [
            "time": .string(isoTimestamp(date)),
            "event": .string(event),
            "modelID": .optional(model?.id),
            "revision": .optional(model?.revision),
            "appVersion": .string(appVersion),
            "device": .string(deviceIdentifier),
            "physicalMemoryBytes": .int64(physicalMemoryBytes)
        ]
    }

    static func append(_ fields: [String: OnDeviceJSON], to url: URL = defaultFileURL()) {
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard var line = try? encoder.encode(fields) else { return }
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
    static func events(at url: URL = defaultFileURL()) -> [[String: Any]] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n", omittingEmptySubsequences: true).compactMap { line in
            guard let data = line.data(using: .utf8) else { return nil }
            return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }
    }

    // MARK: - Events

    static func load(model: OnDeviceModel,
                     outcome: String,
                     seconds: Double?,
                     error: String?,
                     physFootprintAfterBytes: Int64?,
                     to url: URL = defaultFileURL()) {
        var fields = baseFields(event: "load", model: model)
        fields["outcome"] = .string(outcome)
        fields["seconds"] = .optional(seconds)
        fields["error"] = .optional(error)
        fields["physFootprintAfterBytes"] = .optional(physFootprintAfterBytes)
        append(fields, to: url)
    }

    static func generate(_ record: OnDeviceGenerateRecord, to url: URL = defaultFileURL()) {
        var fields = baseFields(event: "generate", model: record.model)
        fields["task"] = .string(record.task.rawValue)
        fields["outcome"] = .string(record.outcome)
        fields["error"] = .optional(record.error)
        fields["systemPromptCharacters"] = .int(record.systemPromptCharacters)
        fields["userPrompt"] = .string(record.userPrompt)
        fields["output"] = .optional(record.output)
        fields["hadThinkTags"] = .bool(record.hadThinkTags)
        fields["promptTokens"] = .optional(record.promptTokens)
        fields["completionTokens"] = .optional(record.completionTokens)
        fields["maxTokens"] = .int(record.maxTokens)
        fields["hitMaxTokens"] = .bool(record.hitMaxTokens)
        fields["ttftSeconds"] = .optional(record.ttftSeconds)
        fields["totalSeconds"] = .optional(record.totalSeconds)
        fields["tokensPerSecond"] = .optional(record.tokensPerSecond)
        fields["physFootprintPeakBytes"] = .optional(record.physFootprintPeakBytes)
        fields["availableMemoryStartBytes"] = .optional(record.availableMemoryStartBytes)
        fields["availableMemoryEndBytes"] = .optional(record.availableMemoryEndBytes)
        fields["thermalStateStart"] = .optional(record.thermalStateStart)
        fields["thermalStateEnd"] = .optional(record.thermalStateEnd)
        fields["coldLoad"] = .bool(record.coldLoad)
        append(fields, to: url)
    }

    static func download(model: OnDeviceModel,
                         report: OnDeviceDownloadReport?,
                         error: String?,
                         to url: URL = defaultFileURL()) {
        var fields = baseFields(event: "download", model: model)
        fields["outcome"] = .string(error == nil ? "ok" : "error")
        fields["error"] = .optional(error)
        fields["bytes"] = .optional(report?.bytes)
        fields["seconds"] = .optional(report?.seconds)
        fields["megabytesPerSecond"] = .optional(report?.megabytesPerSecond)
        fields["filesDownloaded"] = report.map { .int($0.filesDownloaded) } ?? .null
        fields["filesSkipped"] = report.map { .int($0.filesSkipped) } ?? .null
        fields["sha256Verified"] = report.map { .bool($0.sha256Verified) } ?? .null
        fields["network"] = .optional(report?.network)
        append(fields, to: url)
    }

    static func delete(model: OnDeviceModel,
                       bytes: Int64?,
                       error: String?,
                       to url: URL = defaultFileURL()) {
        var fields = baseFields(event: "delete", model: model)
        fields["bytes"] = .optional(bytes)
        fields["error"] = .optional(error)
        append(fields, to: url)
    }

    static func memoryWarning(model: OnDeviceModel?,
                              task: LLMTask?,
                              to url: URL = defaultFileURL()) {
        var fields = baseFields(event: "memoryWarning", model: model)
        fields["task"] = .optional(task?.rawValue)
        append(fields, to: url)
    }

    static func backgrounded(model: OnDeviceModel?,
                             task: LLMTask?,
                             to url: URL = defaultFileURL()) {
        var fields = baseFields(event: "backgrounded", model: model)
        fields["task"] = .optional(task?.rawValue)
        append(fields, to: url)
    }

    // MARK: - In-flight marker

    /// Written before a load or a generation starts and removed when it ends (also on error or
    /// cancellation). If it is still on disk at launch, the previous run was killed mid-work.
    struct OnDeviceInflight: Codable, Equatable {
        var modelID: String
        var task: String?
        /// `load` or `generate`.
        var phase: String
        var startedAt: String
        var systemPromptCharacters: Int?
        var availableMemoryBytes: Int64?
    }

    static func beginInflight(_ marker: OnDeviceInflight, at logURL: URL = defaultFileURL()) {
        let url = inflightFileURL(for: logURL)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(marker) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func endInflight(at logURL: URL = defaultFileURL()) {
        try? FileManager.default.removeItem(at: inflightFileURL(for: logURL))
    }

    static func inflight(at logURL: URL = defaultFileURL()) -> OnDeviceInflight? {
        guard let data = try? Data(contentsOf: inflightFileURL(for: logURL)) else { return nil }
        return try? JSONDecoder().decode(OnDeviceInflight.self, from: data)
    }

    /// A marker left behind means the last run was terminated mid-load or mid-generation.
    @discardableResult
    static func recoverInflight(at logURL: URL = defaultFileURL()) -> OnDeviceInflight? {
        guard let marker = inflight(at: logURL) else { return nil }
        let model = OnDeviceCatalog.model(id: marker.modelID)
        var fields = baseFields(event: "terminated", model: model)
        fields["task"] = .optional(marker.task)
        fields["phase"] = .string(marker.phase)
        fields["startedAt"] = .string(marker.startedAt)
        fields["systemPromptCharacters"] = .optional(marker.systemPromptCharacters)
        fields["availableMemoryBytes"] = .optional(marker.availableMemoryBytes)
        append(fields, to: logURL)
        endInflight(at: logURL)
        return marker
    }
}
