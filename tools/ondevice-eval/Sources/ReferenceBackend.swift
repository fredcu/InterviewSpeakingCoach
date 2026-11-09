import Foundation

/// Reference run against the LM Studio model Fred already uses, for human comparison.
/// It never changes LM Studio settings; the token comes from the environment.
final class LMStudioBackend {
    static let defaultModelID = "google/gemma-4-26b-a4b-qat"

    private let baseURL = URL(string: "http://127.0.0.1:1234/v1")!
    private let token: String
    private let modelID: String
    private(set) var coldLoadSeconds: Double?

    init(token: String, modelID: String = LMStudioBackend.defaultModelID) {
        self.token = token
        self.modelID = modelID
    }

    func load() async throws -> Double {
        var request = URLRequest(url: baseURL.appendingPathComponent("models"))
        request.timeoutInterval = 30
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }

        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let detail = String(data: data.prefix(300), encoding: .utf8) ?? ""
            throw BackendError.unavailable("LM Studio HTTP \(http.statusCode): \(detail)")
        }
        let ids = (try? JSONDecoder().decode(Models.self, from: data))?.data.map(\.id) ?? []
        guard ids.contains(modelID) else {
            throw BackendError.unavailable("LM Studio 未加载模型 \(modelID)；可用：\(ids.joined(separator: ", "))")
        }
        let elapsed = Date().timeIntervalSince(start)
        coldLoadSeconds = elapsed
        return elapsed
    }

    func generate(system: String, user: String) async throws -> GenerationOutput {
        guard coldLoadSeconds != nil else { throw BackendError.notLoaded }

        var request = URLRequest(url: baseURL
            .appendingPathComponent("chat")
            .appendingPathComponent("completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONEncoder().encode(Request(
            model: modelID,
            messages: [.init(role: "system", content: system),
                       .init(role: "user", content: user)],
            temperature: 0.35,
            max_tokens: 600))

        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let total = Date().timeIntervalSince(start)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let detail = String(data: data.prefix(300), encoding: .utf8) ?? ""
            throw BackendError.unavailable("LM Studio HTTP \(http.statusCode): \(detail)")
        }
        let decoded = try JSONDecoder().decode(Completion.self, from: data)
        guard let content = decoded.choices.first?.message.content else {
            throw BackendError.unavailable("LM Studio 返回空内容")
        }
        return GenerationOutput(text: content,
                                ttftSeconds: nil,
                                totalSeconds: total,
                                promptTokens: decoded.usage?.prompt_tokens,
                                completionTokens: decoded.usage?.completion_tokens)
    }

    func tokensPerSecond(output: GenerationOutput) -> Double? {
        guard let tokens = output.completionTokens, output.totalSeconds > 0 else { return nil }
        return Double(tokens) / output.totalSeconds
    }

    private struct Models: Decodable {
        struct Item: Decodable { var id: String }
        var data: [Item]
    }

    private struct Request: Encodable {
        struct Message: Encodable {
            var role: String
            var content: String
        }
        var model: String
        var messages: [Message]
        var temperature: Double
        var max_tokens: Int
    }

    private struct Completion: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { var content: String? }
            var message: Message
        }
        struct Usage: Decodable {
            var prompt_tokens: Int?
            var completion_tokens: Int?
        }
        var choices: [Choice]
        var usage: Usage?
    }
}
