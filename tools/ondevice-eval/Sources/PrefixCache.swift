import Foundation
import MLX
import MLXLMCommon

/// 3.10 V1: share the JD + resume prefix at the token level.
///
/// The tokens come from the product's own chat-template rendering, a fresh cache is prefilled with
/// the longest common prefix of a (pair, length) group, and the remaining tokens are handed to
/// `generate(input:cache:state:...)`. No `ChatSession` turn is injected, so a warm item sees exactly
/// the same message sequence as the cold baseline.
struct PrefixCacheGroupResult: Codable {
    var group: String
    var sharedPrefixTokens: Int
    var cacheFileBytes: Int64
    var prefillSeconds: Double
}

enum PrefixCache {
    static func tokens(system: String,
                       user: String,
                       thinking: ThinkingControl,
                       context: ModelContext) async throws -> [Int32] {
        var messages: [Chat.Message] = []
        if !system.isEmpty { messages.append(.system(system)) }
        messages.append(.user(user))
        let input = UserInput(chat: messages,
                              additionalContext: thinking == .enableThinkingFalse
                                  ? ["enable_thinking": false]
                                  : nil)
        let prepared = try await context.processor.prepare(input: input)
        return prepared.text.tokens.asArray(Int32.self)
    }

    /// Longest common token prefix of a group; the group shares the system prompt, so this is
    /// normally the whole rendered system text plus the opening of the user turn.
    static func longestCommonPrefix(_ arrays: [[Int32]]) -> [Int32] {
        guard var prefix = arrays.first, !prefix.isEmpty else { return [] }
        for array in arrays.dropFirst() {
            var length = 0
            while length < prefix.count, length < array.count, prefix[length] == array[length] {
                length += 1
            }
            prefix = Array(prefix.prefix(length))
            if prefix.isEmpty { break }
        }
        return prefix
    }

    /// Prefills a fresh cache with `prefix` only. `TokenIterator` init does the prefill and one
    /// priming step; the cache objects we pass in are mutated in place, so they hold exactly the
    /// prefix afterwards and nothing is generated into the saved cache.
    static func prefill(prefix: [Int32],
                        context: ModelContext,
                        settings: GenerationSettings) throws -> ([KVCache], LMOutput.State?) {
        let cache = try context.model.newCache(parameters: settings.parameters)
        let input = LMInput(tokens: MLXArray(prefix))
        let iterator = try TokenIterator(input: input,
                                         model: context.model,
                                         cache: cache,
                                         state: nil,
                                         parameters: settings.parameters)
        return (cache, iterator.state)
    }

    /// Runs one generation. With `cache` the remaining tokens continue from the prefilled prefix;
    /// without it the same call sees the full token list (the cold baseline).
    static func run(tokens: [Int32],
                    cache: [KVCache]? = nil,
                    state: LMOutput.State? = nil,
                    context: ModelContext,
                    settings: GenerationSettings) async throws -> GenerationOutput {
        guard !tokens.isEmpty else {
            throw BackendError.unavailable("token 输入为空，无法生成")
        }
        let input = LMInput(tokens: MLXArray(tokens))
        let stream = try MLXLMCommon.generate(input: input,
                                             cache: cache,
                                             state: state,
                                             parameters: settings.parameters,
                                             context: context)
        let start = Date()
        var firstChunkAt: Date?
        var text = ""
        var info: GenerateCompletionInfo?

        for await event in stream {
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

        return GenerationOutput(text: text,
                                ttftSeconds: firstChunkAt.map { $0.timeIntervalSince(start) },
                                totalSeconds: Date().timeIntervalSince(start),
                                promptTokens: info?.promptTokenCount,
                                completionTokens: info?.generationTokenCount)
    }
}
