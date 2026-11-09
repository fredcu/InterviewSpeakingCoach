import Foundation
import HuggingFace
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers
#if canImport(UIKit)
import UIKit
#endif

enum OnDeviceEngineError: LocalizedError {
    case unknownModel(String)
    case notDownloaded(String)
    case interruptedByBackground

    var errorDescription: String? {
        switch self {
        case .unknownModel(let id):
            return L("目录里没有这个本机模型：\(id)")
        case .notDownloaded(let name):
            return L("本机模型尚未下载：\(name)")
        case .interruptedByBackground:
            return L("端侧生成被中断：应用进入后台")
        }
    }
}

/// Memory and thermal facts for the log. `os_proc_available_memory` only exists on iOS.
enum OnDeviceProcess {
    static var physicalFootprintBytes: Int64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Int64(info.phys_footprint)
    }

    static var availableMemoryBytes: Int64? {
        #if os(iOS)
        return Int64(os_proc_available_memory())
        #else
        return nil
        #endif
    }

    static var thermalState: ProcessInfo.ThermalState {
        ProcessInfo.processInfo.thermalState
    }
}

/// One generation as the model produced it, before the caller strips reasoning tags.
struct OnDeviceRawOutput {
    var text: String
    var promptTokens: Int?
    var completionTokens: Int?
    var ttftSeconds: Double?
    var totalSeconds: Double
}

enum OnDeviceThinkStripper {
    /// Product prompts never want reasoning text, but some templates emit it anyway. A block can
    /// also be cut off by the token limit: then everything from the opening tag on is dropped,
    /// because what follows is reasoning, not an answer.
    static func strip(_ text: String) -> (text: String, hadThinkTags: Bool) {
        let pattern = "<think[\\s\\S]*?</think>"
        var cleaned = text
        var hadTags = false
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let range = NSRange(text.startIndex..., in: text)
            hadTags = regex.firstMatch(in: text, range: range) != nil
            cleaned = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
        }
        if let unclosed = cleaned.range(of: "<think") {
            hadTags = true
            cleaned = String(cleaned[cleaned.startIndex..<unclosed.lowerBound])
        }
        return (cleaned.trimmingCharacters(in: .whitespacesAndNewlines), hadTags)
    }
}


/// What the engine needs from a loaded model. `MLXRunner` is the production implementation;
/// tests substitute a stub so they never need weights.
protocol OnDeviceModelRunner: Sendable {
    func generate(system: String, user: String, maxTokens: Int) async throws -> OnDeviceRawOutput
}

/// Downloads and generations can both want the screen to stay awake. A counter keeps one of them
/// from switching it off while the other one is still running (Fred downloads the next model while
/// practising with the current one).
@MainActor
enum OnDeviceScreenAwake {
    private static var holders = 0

    static func begin() {
        holders += 1
        apply()
    }

    static func end() {
        holders = max(0, holders - 1)
        apply()
    }

    /// How many callers hold the screen awake right now; read by tests.
    static var activeCount: Int { holders }

    private static func apply() {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = holders > 0
        #endif
    }
}

/// Holds one loaded model and runs one generation at a time. `ChatSession` is created per call so
/// every request starts from an empty KV cache, exactly like one production request.
final class MLXRunner: OnDeviceModelRunner, @unchecked Sendable {
    let model: OnDeviceModel
    private let container: ModelContainer

    init(model: OnDeviceModel, container: ModelContainer) {
        self.model = model
        self.container = container
    }

    static func load(model: OnDeviceModel, directory: URL) async throws -> MLXRunner {
        let container = try await loadModelContainer(from: directory,
                                                     using: #huggingFaceTokenizerLoader())
        return MLXRunner(model: model, container: container)
    }

    /// Qwen-style templates need `enable_thinking: false`; SmolLM3-style ones need a suffix.
    var additionalContext: [String: any Sendable]? {
        model.thinking == .enableThinkingFalse ? ["enable_thinking": false] : nil
    }

    private func userText(_ user: String) -> String {
        model.thinking == .noThinkSuffix ? user + " /no_think" : user
    }

    func generate(system: String, user: String, maxTokens: Int) async throws -> OnDeviceRawOutput {
        var parameters = GenerateParameters()
        parameters.temperature = 0.35
        parameters.maxTokens = maxTokens
        let session = ChatSession(container,
                                  instructions: system,
                                  generateParameters: parameters,
                                  additionalContext: additionalContext)
        let start = Date()
        var firstChunkAt: Date?
        var text = ""
        var info: GenerateCompletionInfo?

        for try await event in session.streamDetails(to: userText(user)) {
            if Task.isCancelled { throw CancellationError() }
            switch event {
            case .chunk(let chunk):
                if firstChunkAt == nil, !chunk.isEmpty { firstChunkAt = Date() }
                text += chunk
            case .info(let completion):
                info = completion
            default:
                break
            }
        }

        return OnDeviceRawOutput(text: text,
                                 promptTokens: info?.promptTokenCount,
                                 completionTokens: info?.generationTokenCount,
                                 ttftSeconds: firstChunkAt.map { $0.timeIntervalSince(start) },
                                 totalSeconds: Date().timeIntervalSince(start))
    }
}

/// Owns the loaded weights for the product. Requests queue up: one generation runs at a time.
actor OnDeviceEngine {
    private let store: OnDeviceStore
    private let logURL: URL

    private var runner: (any OnDeviceModelRunner)?
    private var loadedModelID: String?
    private var currentGeneration: Task<OnDeviceRawOutput, Error>?
    private var runningTask: LLMTask?
    private var interruptedByBackground = false
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    /// Test seam: when set it replaces `MLXRunner.load`, so tests need no weights on disk.
    private let loader: (@Sendable (OnDeviceModel, URL) async throws -> any OnDeviceModelRunner)?

    init(store: OnDeviceStore = OnDeviceStore(),
         logURL: URL = OnDeviceLog.defaultFileURL(),
         loader: (@Sendable (OnDeviceModel, URL) async throws -> any OnDeviceModelRunner)? = nil) {
        self.store = store
        self.logURL = logURL
        self.loader = loader
    }

    var loadedModel: String? { loadedModelID }
    var currentTask: LLMTask? { runningTask }
    var isModelLoaded: Bool { runner != nil }
    /// True while a load or a generation holds the engine; read by tests.
    var isWorking: Bool { busy }

    /// The generator the app installs into `OnDeviceHook` at launch.
    func generate(modelID: String, task: LLMTask, system: String, user: String) async throws -> String {
        guard let model = OnDeviceCatalog.model(id: modelID) else {
            throw OnDeviceEngineError.unknownModel(modelID)
        }
        await acquire()
        await OnDeviceScreenAwake.begin()
        defer { release() }

        let maxTokens = task == .evaluate ? 1200 : 600
        var record = OnDeviceGenerateRecord(model: model,
                                            task: task,
                                            outcome: "error",
                                            error: nil,
                                            systemPromptCharacters: system.count,
                                            userPrompt: user,
                                            output: nil,
                                            hadThinkTags: false,
                                            promptTokens: nil,
                                            completionTokens: nil,
                                            maxTokens: maxTokens,
                                            hitMaxTokens: false,
                                            ttftSeconds: nil,
                                            totalSeconds: nil,
                                            tokensPerSecond: nil,
                                            physFootprintPeakBytes: nil,
                                            availableMemoryStartBytes: OnDeviceProcess.availableMemoryBytes,
                                            availableMemoryEndBytes: nil,
                                            thermalStateStart: OnDeviceLog.thermalStateName(OnDeviceProcess.thermalState),
                                            thermalStateEnd: nil,
                                            coldLoad: false)

        do {
            if runner == nil || loadedModelID != model.id {
                try await load(model)
                record.coldLoad = true
            }
            if interruptedByBackground {
                // The app went to the background while the weights were loading: no GPU work, and
                // the freshly loaded weights are dropped again.
                runner = nil
                loadedModelID = nil
                throw OnDeviceEngineError.interruptedByBackground
            }
            OnDeviceLog.beginInflight(.init(modelID: model.id,
                                            task: task.rawValue,
                                            phase: "generate",
                                            startedAt: OnDeviceLog.isoTimestamp(),
                                            systemPromptCharacters: system.count,
                                            availableMemoryBytes: record.availableMemoryStartBytes))

            let work = Task { [runner] () -> OnDeviceRawOutput in
                guard let runner else { throw OnDeviceEngineError.notDownloaded(model.displayName) }
                return try await runner.generate(system: system, user: user, maxTokens: maxTokens)
            }
            currentGeneration = work
            runningTask = task
            let sampler = Task { () -> Int64 in await Self.sampleFootprint() }

            let output: OnDeviceRawOutput
            do {
                output = try await work.value
            } catch {
                sampler.cancel()
                _ = await sampler.value
                currentGeneration = nil
                runningTask = nil
                throw error
            }
            sampler.cancel()
            let peak = await sampler.value
            currentGeneration = nil
            runningTask = nil

            let stripped = OnDeviceThinkStripper.strip(output.text)
            record.outcome = "ok"
            record.output = output.text
            record.hadThinkTags = stripped.hadThinkTags
            record.promptTokens = output.promptTokens
            record.completionTokens = output.completionTokens
            record.ttftSeconds = output.ttftSeconds
            record.totalSeconds = output.totalSeconds
            record.tokensPerSecond = output.completionTokens.map {
                output.totalSeconds > 0 ? Double($0) / output.totalSeconds : 0
            }
            record.hitMaxTokens = (output.completionTokens ?? 0) >= maxTokens
            record.physFootprintPeakBytes = peak
            record.availableMemoryEndBytes = OnDeviceProcess.availableMemoryBytes
            record.thermalStateEnd = OnDeviceLog.thermalStateName(OnDeviceProcess.thermalState)
            OnDeviceLog.generate(record, to: logURL)
            OnDeviceLog.endInflight(at: logURL)
            await OnDeviceScreenAwake.end()
            return stripped.text
        } catch {
            await OnDeviceScreenAwake.end()
            let backgrounded = interruptedByBackground
            record.outcome = backgrounded || error is CancellationError ? "cancelled" : "error"
            record.error = backgrounded ? nil : String(describing: error)
            record.availableMemoryEndBytes = OnDeviceProcess.availableMemoryBytes
            record.thermalStateEnd = OnDeviceLog.thermalStateName(OnDeviceProcess.thermalState)
            OnDeviceLog.generate(record, to: logURL)
            OnDeviceLog.endInflight(at: logURL)
            if backgrounded { throw OnDeviceEngineError.interruptedByBackground }
            throw error
        }
    }

    // MARK: - Loading

    private func load(_ model: OnDeviceModel) async throws {
        let directory = await store.modelDirectory(model)
        guard await store.isDownloaded(model) else {
            throw OnDeviceEngineError.notDownloaded(model.displayName)
        }
        // Dropping the old runner frees the previous weights before the new ones are read.
        runner = nil
        loadedModelID = nil

        OnDeviceLog.beginInflight(.init(modelID: model.id,
                                        task: nil,
                                        phase: "load",
                                        startedAt: OnDeviceLog.isoTimestamp(),
                                        systemPromptCharacters: nil,
                                        availableMemoryBytes: OnDeviceProcess.availableMemoryBytes))
        let start = Date()
        do {
            let loaded: any OnDeviceModelRunner
            if let loader {
                loaded = try await loader(model, directory)
            } else {
                loaded = try await MLXRunner.load(model: model, directory: directory)
            }
            runner = loaded
            loadedModelID = model.id
            OnDeviceLog.load(model: model,
                             outcome: "ok",
                             seconds: Date().timeIntervalSince(start),
                             error: nil,
                             physFootprintAfterBytes: OnDeviceProcess.physicalFootprintBytes,
                             to: logURL)
            OnDeviceLog.endInflight(at: logURL)
        } catch {
            OnDeviceLog.load(model: model,
                             outcome: "error",
                             seconds: Date().timeIntervalSince(start),
                             error: String(describing: error),
                             physFootprintAfterBytes: OnDeviceProcess.physicalFootprintBytes,
                             to: logURL)
            OnDeviceLog.endInflight(at: logURL)
            throw error
        }
    }

    /// Frees the weights; a running generation keeps its own reference until it ends.
    func unload() {
        runner = nil
        loadedModelID = nil
    }

    /// Called before deleting weights, so no file is removed while the model is mapped.
    func release(modelID: String) {
        guard loadedModelID == modelID else { return }
        runner = nil
        loadedModelID = nil
    }

    // MARK: - App lifecycle

    /// iOS cannot submit GPU work from the background: cancel, then drop the weights.
    func handleBackground() {
        let model = loadedModelID.flatMap(OnDeviceCatalog.model(id:))
        OnDeviceLog.backgrounded(model: model, task: runningTask, to: logURL)
        // A load in progress counts too: no generation may start after the app went background.
        if busy { interruptedByBackground = true }
        currentGeneration?.cancel()
        runner = nil
        loadedModelID = nil
    }

    /// A memory warning frees an idle model; a running generation is never interrupted.
    func handleMemoryWarning() {
        let model = loadedModelID.flatMap(OnDeviceCatalog.model(id:))
        OnDeviceLog.memoryWarning(model: model, task: runningTask, to: logURL)
        if currentGeneration == nil {
            runner = nil
            loadedModelID = nil
        }
    }

    // MARK: - Serialisation

    private func acquire() async {
        if !busy {
            busy = true
            interruptedByBackground = false
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    private func release() {
        if waiters.isEmpty {
            busy = false
        } else {
            waiters.removeFirst().resume()
        }
    }

    private static func sampleFootprint() async -> Int64 {
        var peak = OnDeviceProcess.physicalFootprintBytes ?? 0
        while !Task.isCancelled {
            if let footprint = OnDeviceProcess.physicalFootprintBytes {
                peak = max(peak, footprint)
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        if let footprint = OnDeviceProcess.physicalFootprintBytes {
            peak = max(peak, footprint)
        }
        return peak
    }

}
