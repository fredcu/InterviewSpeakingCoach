# Changelog

## Unreleased

- Renamed the app to Interview & Speaking Coach and added the new question-and-answer icon.
- Added a word pronunciation drill with saved practice history, recognition results, and audio comparison.
- Made word cards tolerate common response formats and automatically collect unclear interview words.

## 0.2.0 — Native source project

- Rebuilt UI in shared SwiftUI for macOS and iOS with two runnable Xcode targets.
- Uses native Speech/AVFoundation rather than web audio and Python Whisper.
- Uses an OpenAI-compatible local MLX server on Mac, directly or over trusted LAN from iPhone.
- Adds retryable state machine, strict-mode feedback, local audio and JSON history, and token Keychain storage.
- Adds declarative XcodeGen spec plus generated `.xcodeproj` schemes.
- Not yet tested in a real Xcode/macOS/iOS runtime.
