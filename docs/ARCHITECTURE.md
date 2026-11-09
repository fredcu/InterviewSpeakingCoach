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

## Future interface seams

- `LLMClient`: can be abstracted to a protocol for `mlx-swift-lm` in-process model or remote cloud provider.
- `SpeechInput`: can be replaced with Apple SpeechAnalyzer / custom MLX ASR and robust audio capture queue.
- `SpeechOutput`: can be replaced with on-device Kokoro or PCM streaming.
- `SessionStore`: can gain CloudKit syncing or export/import.
- `CoachReview`: can expand with acoustically measured pause timing and pronunciation if validated.
