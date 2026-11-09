import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's on-device system model. Plain text in, plain text out, so it stays
/// comparable with the MLX candidates.
final class AppleFoundationBackend {
    private(set) var coldLoadSeconds: Double?

    func load() async throws -> Double {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, visionOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                let start = Date()
                _ = LanguageModelSession(instructions: "warmup")
                let elapsed = Date().timeIntervalSince(start)
                coldLoadSeconds = elapsed
                return elapsed
            case .unavailable(let reason):
                throw BackendError.unavailable("SystemLanguageModel 不可用：\(reason)")
            }
        }
        #endif
        throw BackendError.unavailable("FoundationModels 需要 iOS 26 / macOS 26 或更新系统")
    }

    func generate(system: String, user: String) async throws -> GenerationOutput {
        guard coldLoadSeconds != nil else { throw BackendError.notLoaded }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, visionOS 26.0, *) {
            let session = LanguageModelSession(model: SystemLanguageModel.default,
                                               instructions: system)
            let options = GenerationOptions(temperature: 0.35, maximumResponseTokens: 600)

            let start = Date()
            var firstChunkAt: Date?
            var text = ""
            for try await snapshot in session.streamResponse(to: user, options: options) {
                if firstChunkAt == nil { firstChunkAt = Date() }
                text = snapshot.content
            }
            let end = Date()
            return GenerationOutput(text: text,
                                    ttftSeconds: firstChunkAt.map { $0.timeIntervalSince(start) },
                                    totalSeconds: end.timeIntervalSince(start),
                                    promptTokens: nil,
                                    completionTokens: nil)
        }
        #endif
        throw BackendError.unavailable("FoundationModels 需要 iOS 26 / macOS 26 或更新系统")
    }

    /// FoundationModels does not expose token counts; characters per second is the
    /// closest available speed number and is labelled as such in the report.
    func charactersPerSecond(output: GenerationOutput) -> Double? {
        guard output.totalSeconds > 0 else { return nil }
        return Double(output.text.count) / output.totalSeconds
    }
}
