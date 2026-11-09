# Architecture — Native v0.2

## Runtime

```mermaid
flowchart TB
    A[SwiftUI macOS app] --> C[InterviewCoach state machine]
    B[SwiftUI iPhone app] --> D[InterviewCoach state machine]
    C --> E[LLMClient - Chat Completions]
    D --> E
    C --> F[Apple Speech and AVFoundation]
    D --> G[Apple Speech and AVFoundation]
    E --> H[LM Studio MLX server on Mac]
    C --> I[Mac JSON and CAF files]
    D --> J[iPhone JSON and CAF files]
```

The same Swift source folders compile into two application targets. Platform-dependent behaviors are isolated behind `#if os(iOS)` (audio session and default server URL). Speech recognition defaults to on-device only. If on-device en-AU is unavailable, an explicit settings toggle permits Apple online speech recognition (which may transmit audio to Apple).

## States

`idle -> connecting -> ready -> recording -> evaluating -> ready ... -> finished`

Failures retain pending recordings when feedback-generation fails, and offer retry. The per-answer `CoachReview` JSON includes four text-derived scores only. No acoustic pronunciation score is claimed. Session JSON saves after each successfully reviewed answer.

## Model API contract

`LLMClient` speaks the Chat Completions API against one of two providers, chosen in Settings:

- **Local**: LM Studio on the Mac (or its LAN address from an iPhone). `GET /v1/models`, `POST /v1/chat/completions` with `model`, `messages`, `temperature` (0.35), `max_tokens` (3000). Auth uses an optional Bearer token from Keychain (account `local-model-api-key`). If `modelID` is empty, the first server-advertised model is selected.
- **OpenAI**: fixed base URL `https://api.openai.com/v1`. `POST /v1/chat/completions` with `model`, `messages`, `max_completion_tokens` (3000); `temperature` and `max_tokens` are omitted because some models reject them. The key is read from Keychain (account `openai-api-key`), and the model ID is always entered by the user — an empty model ID is an error, never a silent fallback. `GET /v1/models` backs the connection check and reports whether the configured model exists.

Switching to OpenAI requires one-time consent, because the JD, resume and answer transcripts leave the device. A successful response whose `usage` is present appends one line to `Application Support/InterviewSpeakingCoach/usage-log.jsonl` (`time`, `provider`, `model`, `task`, `promptTokens`, `cachedTokens`, `completionTokens`); no request or response text and no key are logged. JSON response parsing allows content wrapped in ```json fences.

## On-device models (OD-1)

A third provider, **本机 / On device**, runs an MLX model inside the app and is chosen in Settings
→ 模型服务. It serves all six tasks (`firstQuestion`, `modelAnswer`, `evaluate`, `wordCard`,
`pronunciationFeedback`, `wordDrillFeedback`) and makes no network request for any of them; a
failure is reported, never silently retried against LM Studio or OpenAI.

```
OnDeviceCatalog  -> 13 fixed MLX repos at pinned revisions (+ file sizes for the UI)
OnDeviceStore    -> Application Support/InterviewSpeakingCoach/Models/<directory>/
                    manifest + https downloads from huggingface.co, SHA-256, .complete marker
OnDeviceEngine   -> mlx-swift-lm (MLXLLM/MLXLMCommon/MLXHuggingFace) actor: one loaded model,
                    one generation at a time, ChatSession per request
OnDeviceLog      -> Application Support/InterviewSpeakingCoach/ondevice-log.jsonl
OnDeviceModels   -> @MainActor UI state (download progress, errors, selection), owned by the app
LLMClient        -> calls OnDeviceHook.generator (installed by the app) when provider == .onDevice
```

`LLMClient.swift` and `AppSettings.swift` stay free of MLX imports and of the new types, because
`tools/ondevice-eval` compiles them directly. The hook is the seam:
`OnDeviceHook.generator` is a `@Sendable (modelID, task, system, user) async throws -> String`
that the app entry points at `OnDeviceEngine`.

Downloads are explicit: nothing is bundled, only one runs at a time, each file lands in a
temporary file and is moved into place only after its size and (when the API provides one)
SHA-256 match. `.complete` containing the pinned revision is the only definition of "downloaded",
so an interrupted download never looks finished. `Models/` is excluded from backups.

The log records every load, generate, download and delete, plus `memoryWarning`, `backgrounded`,
and a `terminated` event reconstructed from `ondevice-inflight.json` when the previous run was
killed mid-load or mid-generation. It stores prompts and outputs (output quality has to be
reviewable) but never the system prompt, only its character count.

iOS-only behaviour: `increased-memory-limit` entitlement (`Support/iOS.entitlements`), the
screen stays awake during downloads and generation, generation is cancelled when the app goes to
the background (GPU work cannot be submitted from there), and a memory warning frees an idle
model without interrupting a running one. Picking a model that does not fit the free space shows
「存储不足」 instead of starting the download.

## Future interface seams

- `LLMClient`: can be abstracted to a protocol for `mlx-swift-lm` in-process model or remote cloud provider.
- `SpeechInput`: can be replaced with Apple SpeechAnalyzer / custom MLX ASR and robust audio capture queue.
- `SpeechOutput`: can be replaced with on-device Kokoro or PCM streaming.
- `SessionStore`: can gain CloudKit syncing or export/import.
- `CoachReview`: can expand with acoustically measured pause timing and pronunciation if validated.
