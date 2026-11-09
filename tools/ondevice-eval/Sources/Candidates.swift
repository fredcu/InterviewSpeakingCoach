import Foundation

/// How a candidate's chat template turns thinking off, when it has a switch at all.
enum ThinkingControl: String, Codable {
    /// Qwen-style templates: pass `enable_thinking: false` through the additional chat context.
    case enableThinkingFalse
    /// SmolLM3-style templates: append the `/no_think` marker to the user turn.
    case noThinkSuffix
    /// No switch; the model is run as its template renders it.
    case none

    /// Templates are inspected on disk, because the candidates are not downloaded up front.
    /// A template that understands `enable_thinking` gets `false`; one that understands
    /// `/no_think` gets the suffix; anything else runs unchanged.
    static func resolve(directory: URL) -> ThinkingControl {
        let names = ["chat_template.jinja", "chat_template.json", "tokenizer_config.json"]
        var template = ""
        for name in names {
            let url = directory.appendingPathComponent(name)
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                template += text
            }
        }
        guard !template.isEmpty else { return .none }
        if template.contains("enable_thinking") { return .enableThinkingFalse }
        if template.contains("/no_think") { return .noThinkSuffix }
        return .none
    }
}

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
    /// Safetensors size recorded by the reviewer from the HF API, in GB; used for ranking ties.
    var approxGigabytes: Double
    var license: String
    var thinking: ThinkingControl
    /// 3.2: these run stage B even when stage A is below the entry threshold.
    var alwaysEntersStageB: Bool

    /// The 13 OD-3 candidates (3.2), fixed revisions, no `main`.
    static let all: [Candidate] = [
        Candidate(id: "gemma-4-e4b-it-qat-mobile",
                  displayName: "Gemma 4 E4B qat-mobile (MLX)",
                  kind: .mlx,
                  repoID: "mlx-community/gemma-4-E4B-it-qat-mobile",
                  revision: "659820526b0c35dc548eca973741b3efe8ae8a35",
                  directoryName: "gemma-4-E4B-it-qat-mobile",
                  approxGigabytes: 3.46,
                  license: "gemma（HF card 未标注 license，沿用 Gemma Terms of Use）",
                  thinking: .none,
                  alwaysEntersStageB: true),
        Candidate(id: "gemma-4-e2b-it-4bit",
                  displayName: "Gemma 4 E2B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/gemma-4-e2b-it-4bit",
                  revision: "238767527555cb75a05732a84dff5d6ba0dd6809",
                  directoryName: "gemma-4-e2b-it-4bit",
                  approxGigabytes: 3.55,
                  license: "gemma",
                  thinking: .none,
                  alwaysEntersStageB: false),
        Candidate(id: "gemma-4-e2b-it-qat-mobile",
                  displayName: "Gemma 4 E2B qat-mobile (MLX)",
                  kind: .mlx,
                  repoID: "mlx-community/gemma-4-E2B-it-qat-mobile",
                  revision: "0548ff6ddfb85b478bbb7d3294545e8974d47f1c",
                  directoryName: "gemma-4-E2B-it-qat-mobile",
                  approxGigabytes: 2.40,
                  license: "gemma（HF card 未标注 license，沿用 Gemma Terms of Use）",
                  thinking: .none,
                  alwaysEntersStageB: true),
        Candidate(id: "qwen3.5-4b-4bit",
                  displayName: "Qwen3.5 4B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/Qwen3.5-4B-4bit",
                  revision: "0e7ffd5c629ef7719d4cbc04069232580bfa9d9c",
                  directoryName: "Qwen3.5-4B-4bit",
                  approxGigabytes: 3.03,
                  license: "apache-2.0",
                  thinking: .enableThinkingFalse,
                  alwaysEntersStageB: true),
        Candidate(id: "qwen3-4b-2507-4bit",
                  displayName: "Qwen3 4B Instruct 2507 (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/Qwen3-4B-Instruct-2507-4bit",
                  revision: "50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b",
                  directoryName: "Qwen3-4B-Instruct-2507-4bit",
                  approxGigabytes: 2.26,
                  license: "apache-2.0",
                  thinking: .none,
                  alwaysEntersStageB: false),
        Candidate(id: "qwen3.5-2b-4bit",
                  displayName: "Qwen3.5 2B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/Qwen3.5-2B-4bit",
                  revision: "674aaa7240b91e8012fcad5d791b7dfe5ba90207",
                  directoryName: "Qwen3.5-2B-4bit",
                  approxGigabytes: 1.72,
                  license: "apache-2.0",
                  thinking: .enableThinkingFalse,
                  alwaysEntersStageB: false),
        Candidate(id: "lfm2.5-2.6b-4bit",
                  displayName: "LFM2.5 2.6B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/LFM2.5-2.6B-4bit",
                  revision: "72a08228cf703cd7dc0187abf4edbbd8e935f864",
                  directoryName: "LFM2.5-2.6B-4bit",
                  approxGigabytes: 1.52,
                  license: "lfm1.0（Liquid AI，不是 Apache/MIT）",
                  thinking: .none,
                  alwaysEntersStageB: false),
        Candidate(id: "ministral-3-3b-4bit",
                  displayName: "Ministral 3 3B Instruct 2512 (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/Ministral-3-3B-Instruct-2512-4bit",
                  revision: "a962dcb09eee4169c890e544c9eb938f1113fdee",
                  directoryName: "Ministral-3-3B-Instruct-2512-4bit",
                  approxGigabytes: 2.75,
                  license: "apache-2.0",
                  thinking: .none,
                  alwaysEntersStageB: false),
        Candidate(id: "phi-4-mini-4bit",
                  displayName: "Phi-4 mini instruct (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/Phi-4-mini-instruct-4bit",
                  revision: "ac1c269cb4222a4e136a3d09edad301056c1f36a",
                  directoryName: "Phi-4-mini-instruct-4bit",
                  approxGigabytes: 2.16,
                  license: "mit",
                  thinking: .none,
                  alwaysEntersStageB: false),
        Candidate(id: "granite-4.1-3b-4bit",
                  displayName: "Granite 4.1 3B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/granite-4.1-3b-4bit",
                  revision: "b1b476b5a17c46b7d6cd663b4a8ed44b66720aef",
                  directoryName: "granite-4.1-3b-4bit",
                  approxGigabytes: 2.13,
                  license: "apache-2.0",
                  thinking: .none,
                  alwaysEntersStageB: false),

        Candidate(id: "smollm3-3b-4bit",
                  displayName: "SmolLM3 3B (MLX 4-bit)",
                  kind: .mlx,
                  repoID: "mlx-community/SmolLM3-3B-4bit",
                  revision: "d3a7e0594d6642dbcfb7d149bed8b0bdf49f95ce",
                  directoryName: "SmolLM3-3B-4bit",
                  approxGigabytes: 1.73,
                  license: "apache-2.0",
                  thinking: .noThinkSuffix,
                  alwaysEntersStageB: false),
        Candidate(id: "ternary-bonsai-8b-2bit",
                  displayName: "Ternary Bonsai 8B (MLX 2-bit)",
                  kind: .mlx,
                  repoID: "prism-ml/Ternary-Bonsai-8B-mlx-2bit",
                  revision: "9260b24298e4211e804663e9f519962cf59f34be",
                  directoryName: "Ternary-Bonsai-8B-mlx-2bit",
                  approxGigabytes: 2.30,
                  license: "apache-2.0",
                  thinking: .enableThinkingFalse,
                  alwaysEntersStageB: false),
        Candidate(id: "ternary-bonsai-4b-2bit",
                  displayName: "Ternary Bonsai 4B (MLX 2-bit)",
                  kind: .mlx,
                  repoID: "prism-ml/Ternary-Bonsai-4B-mlx-2bit",
                  revision: "e1374ad6bf9b1b56afd743936b8faa33c409a75f",
                  directoryName: "Ternary-Bonsai-4B-mlx-2bit",
                  approxGigabytes: 1.13,
                  license: "apache-2.0",
                  thinking: .enableThinkingFalse,
                  alwaysEntersStageB: false)
    ]



    static func candidate(id: String) -> Candidate? {
        all.first { $0.id == id }
    }
}

enum EvalTask: String, Codable, CaseIterable {
    case wordCard
    case pronunciationFeedback
    case wordDrillFeedback
    case evaluate

    var displayName: String { rawValue }

    /// Stage A screens the three light tasks; `evaluate` is the expensive stage B task.
    static let lightTasks: [EvalTask] = [.wordCard, .pronunciationFeedback, .wordDrillFeedback]

    var isLight: Bool { Self.lightTasks.contains(self) }
}
