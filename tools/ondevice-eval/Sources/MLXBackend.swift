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

/// Runs one MLX model from a local weights directory.
final class MLXBackend {
    private let directory: URL
    private let supportsThinkingToggle: Bool
    private var container: ModelContainer?

    private(set) var coldLoadSeconds: Double?

    init(directory: URL, supportsThinkingToggle: Bool) {
        self.directory = directory
        self.supportsThinkingToggle = supportsThinkingToggle
    }

    func load() async throws -> Double {
        let start = Date()
        let loaded = try await loadModelContainer(from: directory,
                                                 using: #huggingFaceTokenizerLoader())
        let elapsed = Date().timeIntervalSince(start)
        container = loaded
        coldLoadSeconds = elapsed
        return elapsed
    }

    func generate(system: String, user: String) async throws -> GenerationOutput {
        guard let container else { throw BackendError.notLoaded }

        var parameters = GenerateParameters()
        parameters.temperature = 0.35
        parameters.maxTokens = 600
        let context: [String: any Sendable]? = supportsThinkingToggle
            ? ["enable_thinking": false]
            : nil

        // A fresh session per request keeps the KV cache empty, matching one production call.
        let session = ChatSession(container,
                                  instructions: system,
                                  generateParameters: parameters,
                                  additionalContext: context)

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

    func tokensPerSecond(output: GenerationOutput) -> Double? {
        guard let tokens = output.completionTokens, output.totalSeconds > 0 else { return nil }
        return Double(tokens) / output.totalSeconds
    }
}
