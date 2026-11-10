import Foundation

/// How a model's chat template turns thinking off, when it has a switch at all.
/// Mirrors `tools/ondevice-eval/Sources/Candidates.swift`; the values are copied, never imported.
enum OnDeviceThinking: String, Sendable {
    /// Qwen-style templates: pass `enable_thinking: false` through the additional chat context.
    case enableThinkingFalse
    /// SmolLM3-style templates: append the `/no_think` marker to the user turn.
    case noThinkSuffix
    /// No switch; the model runs as its template renders it.
    case none
}

/// One downloadable MLX model. The weights are never bundled; they are fetched on request.
struct OnDeviceModel: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let repoID: String
    let revision: String
    let directoryName: String
    let thinking: OnDeviceThinking
    /// Sum of the file sizes the downloader fetches, from the Hugging Face API at `revision`.
    let downloadBytes: Int64

    var author: String { String(repoID.prefix { $0 != "/" }) }
}

enum OnDeviceCatalog {
    /// Fixed order and fixed revisions: 11 of the 13 candidates the OD-3 evaluation tool uses, plus
    /// four ready-made small Gemma MLX builds. The two `qat-mobile` candidates are gone because
    /// mlx-swift-lm 3.32.3 cannot load them (Google's `quantization_config` format).
    static let all: [OnDeviceModel] = [
        OnDeviceModel(id: "gemma-4-e2b-it-4bit",
                      displayName: "Gemma 4 E2B",
                      repoID: "mlx-community/gemma-4-e2b-it-4bit",
                      revision: "238767527555cb75a05732a84dff5d6ba0dd6809",
                      directoryName: "gemma-4-e2b-it-4bit",
                      thinking: .none,
                      downloadBytes: 3_583_086_498),
        OnDeviceModel(id: "gemma-4-e4b-text-mixed-3.4bpw",
                      displayName: "Gemma 4 E4B 3.4-bit",
                      repoID: "maglun/Gemma-4-E4B-it-Text-MLX-Mixed-3.40bpw",
                      revision: "420d07cf551b6334f1f8b2cd2333d5c283add30b",
                      directoryName: "Gemma-4-E4B-it-Text-MLX-Mixed-3.40bpw",
                      thinking: .none,
                      downloadBytes: 3_204_936_947),
        OnDeviceModel(id: "gemma-4-e4b-qat-oq3e-text",
                      displayName: "Gemma 4 E4B QAT 3-bit",
                      repoID: "RepublicOfKorokke/gemma-4-E4B-it-qat-q4_0-unquantized-oQ3e-text-fp16",
                      revision: "9e155f30dcd1d948d0981a419be4a60d9e3b021a",
                      directoryName: "gemma-4-E4B-it-qat-q4_0-unquantized-oQ3e-text-fp16",
                      thinking: .none,
                      downloadBytes: 3_484_881_934),
        OnDeviceModel(id: "gemma-4-e4b-it-3bit",
                      displayName: "Gemma 4 E4B 3-bit",
                      repoID: "salohcin714/gemma-4-E4B-it-3bit-mlx",
                      revision: "4e36ab66c9ef31a66c1a60af891354ca074bebfe",
                      directoryName: "gemma-4-E4B-it-3bit-mlx",
                      thinking: .none,
                      downloadBytes: 3_298_445_510),
        OnDeviceModel(id: "gemma-4-e2b-qat-phone",
                      displayName: "Gemma 4 E2B QAT phone",
                      repoID: "roman220220/gemma-4-E2B-it-qat-phone-mlx",
                      revision: "d7cdd65ea09c97c55856b8fcc238ef99e130ba19",
                      directoryName: "gemma-4-E2B-it-qat-phone-mlx",
                      thinking: .none,
                      downloadBytes: 3_246_488_896),
        OnDeviceModel(id: "qwen3.5-4b-4bit",
                      displayName: "Qwen3.5 4B",
                      repoID: "mlx-community/Qwen3.5-4B-4bit",
                      revision: "0e7ffd5c629ef7719d4cbc04069232580bfa9d9c",
                      directoryName: "Qwen3.5-4B-4bit",
                      thinking: .enableThinkingFalse,
                      downloadBytes: 3_061_129_077),
        OnDeviceModel(id: "qwen3-4b-2507-4bit",
                      displayName: "Qwen3 4B Instruct 2507",
                      repoID: "mlx-community/Qwen3-4B-Instruct-2507-4bit",
                      revision: "50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b",
                      directoryName: "Qwen3-4B-Instruct-2507-4bit",
                      thinking: .none,
                      downloadBytes: 2_278_969_697),
        OnDeviceModel(id: "qwen3.5-2b-4bit",
                      displayName: "Qwen3.5 2B",
                      repoID: "mlx-community/Qwen3.5-2B-4bit",
                      revision: "674aaa7240b91e8012fcad5d791b7dfe5ba90207",
                      directoryName: "Qwen3.5-2B-4bit",
                      thinking: .enableThinkingFalse,
                      downloadBytes: 1_749_079_691),
        OnDeviceModel(id: "lfm2.5-2.6b-4bit",
                      displayName: "LFM2.5 2.6B",
                      repoID: "mlx-community/LFM2.5-2.6B-4bit",
                      revision: "72a08228cf703cd7dc0187abf4edbbd8e935f864",
                      directoryName: "LFM2.5-2.6B-4bit",
                      thinking: .none,
                      downloadBytes: 1_535_590_933),
        OnDeviceModel(id: "ministral-3-3b-4bit",
                      displayName: "Ministral 3 3B",
                      repoID: "mlx-community/Ministral-3-3B-Instruct-2512-4bit",
                      revision: "a962dcb09eee4169c890e544c9eb938f1113fdee",
                      directoryName: "Ministral-3-3B-Instruct-2512-4bit",
                      thinking: .none,
                      downloadBytes: 2_779_150_244),
        OnDeviceModel(id: "phi-4-mini-4bit",
                      displayName: "Phi-4 mini",
                      repoID: "mlx-community/Phi-4-mini-instruct-4bit",
                      revision: "ac1c269cb4222a4e136a3d09edad301056c1f36a",
                      directoryName: "Phi-4-mini-instruct-4bit",
                      thinking: .none,
                      downloadBytes: 2_180_064_510),
        OnDeviceModel(id: "granite-4.1-3b-4bit",
                      displayName: "Granite 4.1 3B",
                      repoID: "mlx-community/granite-4.1-3b-4bit",
                      revision: "b1b476b5a17c46b7d6cd663b4a8ed44b66720aef",
                      directoryName: "granite-4.1-3b-4bit",
                      thinking: .none,
                      downloadBytes: 2_134_388_914),
        OnDeviceModel(id: "smollm3-3b-4bit",
                      displayName: "SmolLM3 3B",
                      repoID: "mlx-community/SmolLM3-3B-4bit",
                      revision: "d3a7e0594d6642dbcfb7d149bed8b0bdf49f95ce",
                      directoryName: "SmolLM3-3B-4bit",
                      thinking: .noThinkSuffix,
                      downloadBytes: 1_747_378_363),
        OnDeviceModel(id: "ternary-bonsai-8b-2bit",
                      displayName: "Ternary Bonsai 8B",
                      repoID: "prism-ml/Ternary-Bonsai-8B-mlx-2bit",
                      revision: "9260b24298e4211e804663e9f519962cf59f34be",
                      directoryName: "Ternary-Bonsai-8B-mlx-2bit",
                      thinking: .enableThinkingFalse,
                      downloadBytes: 2_315_255_306),
        OnDeviceModel(id: "ternary-bonsai-4b-2bit",
                      displayName: "Ternary Bonsai 4B",
                      repoID: "prism-ml/Ternary-Bonsai-4B-mlx-2bit",
                      revision: "e1374ad6bf9b1b56afd743936b8faa33c409a75f",
                      directoryName: "Ternary-Bonsai-4B-mlx-2bit",
                      thinking: .enableThinkingFalse,
                      downloadBytes: 1_143_159_402)
    ]

    /// Hugging Face is the only source; every request is https and pins a revision.
    static let baseURL = "https://huggingface.co"

    static func model(id: String) -> OnDeviceModel? {
        all.first { $0.id == id }
    }

    static func model(directoryName: String) -> OnDeviceModel? {
        all.first { $0.directoryName == directoryName }
    }

    /// Hidden files, the repo's git attributes and its readme are not weights.
    static func isDownloadable(fileName: String) -> Bool {
        !fileName.hasPrefix(".") && fileName != "README.md"
    }
}
