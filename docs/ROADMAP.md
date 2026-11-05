# Development Roadmap

## P0 — Device verification (before adding features)

- [ ] Build and run macOS target in Xcode on Apple Silicon.
- [ ] Run tests (⌘U) for macOS and iOS.
- [ ] LM Studio connectivity, first question, 6-question feedback, local JSON save.
- [ ] Microphone permission and on-device Speech recognition accuracy with Australian English on Mac.
- [ ] Run iOS target on real iPhone, local network permission and server reachability.
- [ ] Audio playback and records on both platforms.
- [ ] Validate VoiceOver/dynamic text and microphone revocation behavior.

## P1 — Highest-value speaking upgrades

- [ ] Voice activity detection / automatic answer-finished detection.
- [ ] Dedicated past tense and sentence-level correction with time-aligned excerpts.
- [ ] Better probing questions based on factual case bank; no invented achievements.
- [ ] Separate coach mode (immediate feedback) and strict interviewer mode (end-of-session report).
- [ ] Silence / words-per-minute / filler word analytics from audio timestamps.
- [ ] Resume/JD DOCX importing using an appropriately licensed text extraction library.

## P2 — Natural conversation

- [ ] Low latency TTS + token streaming; optional interruptibility.
- [ ] Double-talk, audio focus, and VAD; move audio file writing off audio callback thread.
- [ ] Interviewer personas: HR, hiring manager, supply chain technical panel.
- [ ] Realistic 30-minute uninterrupted panel interview.

## P3 — Native MLX mobile and distribution

- [ ] Experiment with `mlx-swift-lm` on iPhone hardware; add download/storage/memory gates.
- [ ] macOS native in-process MLX backend as an alternative to LM Studio.
- [ ] CloudKit opt-in sync; privacy settings and deletion/export controls.
- [ ] App Store compliance: secure network transport, strict ATS, consent, sandbox validation.
- [ ] CI on macOS runners, signing, TestFlight and notarized macOS builds.
