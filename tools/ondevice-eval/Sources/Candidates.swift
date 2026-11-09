import Foundation

struct Candidate: Identifiable, Codable, Equatable {
    enum Kind: String, Codable {
        case mlx
        case appleFoundationModels
        case lmStudio
    }

    var id: String
    var displayName: String
    var kind: Kind
    var repoID: String?
    var revision: String?
    var directoryName: String?
    /// Qwen-style chat templates take `enable_thinking`; Gemma templates have no such flag.
    var supportsThinkingToggle: Bool

    static let all: [Candidate] = [
        Candidate(id: "gemma-4-e2b-it-4bit",
                  displayName: "Gemma 4 E2B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/gemma-4-e2b-it-4bit",
                  revision: "238767527555cb75a05732a84dff5d6ba0dd6809",
                  directoryName: "gemma-4-e2b-it-4bit",
                  supportsThinkingToggle: false),
        Candidate(id: "gemma-4-e4b-it-4bit",
                  displayName: "Gemma 4 E4B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/gemma-4-e4b-it-4bit",
                  revision: "475b9088d29754a3379866cf5aeb6b41acd313c2",
                  directoryName: "gemma-4-e4b-it-4bit",
                  supportsThinkingToggle: false),
        Candidate(id: "qwen3.5-4b-4bit",
                  displayName: "Qwen3.5 4B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/Qwen3.5-4B-4bit",
                  revision: "0e7ffd5c629ef7719d4cbc04069232580bfa9d9c",
                  directoryName: "Qwen3.5-4B-4bit",
                  supportsThinkingToggle: true),
        Candidate(id: "apple-foundation-models",
                  displayName: "Apple Foundation Models",
                  kind: .appleFoundationModels,
                  repoID: nil,
                  revision: nil,
                  directoryName: nil,
                  supportsThinkingToggle: false),
        Candidate(id: "reference",
                  displayName: "LM Studio google/gemma-4-26b-a4b-qat（对照）",
                  kind: .lmStudio,
                  repoID: "google/gemma-4-26b-a4b-qat",
                  revision: nil,
                  directoryName: nil,
                  supportsThinkingToggle: false)
    ]
}

enum EvalTask: String, Codable, CaseIterable {
    case wordCard
    case pronunciationFeedback
    case wordDrillFeedback

    var displayName: String {
        switch self {
        case .wordCard: return "wordCard"
        case .pronunciationFeedback: return "pronunciationFeedback"
        case .wordDrillFeedback: return "wordDrillFeedback"
        }
    }
}
