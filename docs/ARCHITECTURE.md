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

`GET /v1/models`

`POST /v1/chat/completions` with `model`, `messages`, `temperature`, `max_tokens`.

Auth uses optional Bearer token from Keychain. If `modelID` is empty, the first server-advertised model is selected. JSON response parsing allows content wrapped in ```json fences.

## Future interface seams

- `LLMClient`: can be abstracted to a protocol for `mlx-swift-lm` in-process model or remote cloud provider.
- `SpeechInput`: can be replaced with Apple SpeechAnalyzer / custom MLX ASR and robust audio capture queue.
- `SpeechOutput`: can be replaced with on-device Kokoro or PCM streaming.
- `SessionStore`: can gain CloudKit syncing or export/import.
- `CoachReview`: can expand with acoustically measured pause timing and pronunciation if validated.
