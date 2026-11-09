import Foundation
import HuggingFace
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

enum BackendError: LocalizedError {
    case notLoaded
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .notLoaded: return "模型尚未加载"
        case .unavailable(let reason): return reason
        }
    }
}

/// Generation settings one call uses; the defaults match the light tasks (OD-0).
struct GenerationSettings {
    var maxTokens = 600
    var temperature: Float = 0.35
    var kvBits: Int? = nil
    var kvGroupSize = 64
    var quantizedKVStart = 0

    var parameters: GenerateParameters {
        var parameters = GenerateParameters()
        parameters.temperature = temperature
        parameters.maxTokens = maxTokens
        parameters.kvBits = kvBits
        parameters.kvGroupSize = kvGroupSize
        parameters.quantizedKVStart = quantizedKVStart
        return parameters
    }

    var description: String {
        var parts = ["temperature \(temperature)", "maxTokens \(maxTokens)"]
        if let kvBits { parts.append("kvBits \(kvBits), kvGroupSize \(kvGroupSize), quantizedKVStart \(quantizedKVStart)") }
        return parts.joined(separator: ", ")
    }
}

/// Runs one MLX model from a local weights directory.
final class MLXBackend {
    private let directory: URL
    let thinking: ThinkingControl
    let candidateID: String
    private var container: ModelContainer?
    /// Kept so 3.10 V1 can render tokens and prefill without going through `ChatSession`.
    private var loadedContext: ModelContext?

    private(set) var coldLoadSeconds: Double?

    init(directory: URL, thinking: ThinkingControl? = nil, candidateID: String = "") {
        self.directory = directory
        self.thinking = thinking ?? ThinkingControl.resolve(directory: directory)
        self.candidateID = candidateID
    }

    func load() async throws -> Double {
        let start = Date()
        let loaded = try await loadModelContainer(from: directory,
                                                 using: #huggingFaceTokenizerLoader())
        let elapsed = Date().timeIntervalSince(start)
        container = loaded
        loadedContext = try? await loaded.perform { $0 }
        coldLoadSeconds = elapsed
        return elapsed
    }

    func generate(system: String,
                  user: String,
                  options: GenerationSettings = GenerationSettings()) async throws -> GenerationOutput {
        guard let container else { throw BackendError.notLoaded }

        // A fresh session per request keeps the KV cache empty, matching one production call.
        let session = ChatSession(container,
                                  instructions: system,
                                  generateParameters: options.parameters,
                                  additionalContext: additionalContext)
        return try await stream(session: session, user: thinkFree(user), options: options)
    }

    /// Prefills `system` once with a one-token turn and stores the raw KV cache on disk (3.10 V1).
    func savePrefilledCache(system: String,
                            to url: URL,
                            options: GenerationSettings = GenerationSettings()) async throws -> Double {
        guard let container else { throw BackendError.notLoaded }
        var warmupOptions = options
        warmupOptions.maxTokens = 1
        let session = ChatSession(container,
                                  instructions: system,
                                  generateParameters: warmupOptions.parameters,
                                  additionalContext: additionalContext)
        _ = try await stream(session: session, user: "OK", options: warmupOptions)
        let start = Date()
        try await session.saveCache(to: url)
        return Date().timeIntervalSince(start)
    }

    /// Restores a saved prefix and appends the real user turn (3.10 V1).
    func generate(withPromptCache url: URL,
                  user: String,
                  options: GenerationSettings = GenerationSettings()) async throws -> GenerationOutput {
        guard let container else { throw BackendError.notLoaded }
        let start = Date()
        let snapshot = try loadPromptCacheSnapshot(url: url)
        let restoreSeconds = Date().timeIntervalSince(start)
        // The cache already holds the system prompt, so no instructions are passed again.
        let session = ChatSession(container,
                                  instructions: nil,
                                  promptCache: snapshot,
                                  generateParameters: options.parameters,
                                  additionalContext: additionalContext)
        var output = try await stream(session: session, user: thinkFree(user), options: options)
        output.cacheRestoreSeconds = restoreSeconds
        return output
    }

    /// Releases the weights so the directory can be deleted while the process keeps running.
    func unload() {
        container = nil
        loadedContext = nil
    }

    /// The model, tokenizer and input processor, for the token-level prefix cache path.
    func context() throws -> ModelContext {
        guard let loadedContext else { throw BackendError.notLoaded }
        return loadedContext
    }

    /// The chat-template flags a product call passes (only Qwen-style toggles exist today).
    var thinkingContext: [String: any Sendable]? {
        additionalContext
    }

    func tokensPerSecond(output: GenerationOutput) -> Double? {
        guard let tokens = output.completionTokens, output.totalSeconds > 0 else { return nil }
        return Double(tokens) / output.totalSeconds
    }

    var additionalContext: [String: any Sendable]? {
        thinking == .enableThinkingFalse ? ["enable_thinking": false] : nil
    }

    private func thinkFree(_ user: String) -> String {
        thinking == .noThinkSuffix ? user + " /no_think" : user
    }

    private func stream(session: ChatSession,
                        user: String,
                        options: GenerationSettings) async throws -> GenerationOutput {
        let start = Date()
        var firstChunkAt: Date?
        var text = ""
        var info: GenerateCompletionInfo?

        for try await event in session.streamDetails(to: user) {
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

        let end = Date()
        return GenerationOutput(text: text,
                                ttftSeconds: firstChunkAt.map { $0.timeIntervalSince(start) },
                                totalSeconds: end.timeIntervalSince(start),
                                promptTokens: info?.promptTokenCount,
                                completionTokens: info?.generationTokenCount)
    }
}
