# Development Roadmap

## Current review: WD-4 pronunciation intelligibility (pending multi-model review)

Fred's reported priority is that individual word pronunciation, sentence clarity and speech under interview pressure may cause misunderstanding; the desired outcome is **first-pass comprehension, not an Australian accent**. Independent technical review is required before development.

- Review brief: [WD-4 pronunciation / intelligibility multi-model review](research/WD-4-pronunciation-intelligibility-multimodel-review.md)
- Status: **review only**; no approved WD-4 implementation task, no phoneme scorer integration, no changes to `next-execute-prompt.md`.
- First audit item: inspect `WordDrill.evaluate` handling of missing/zero confidence; distinguish ASR recognition from proven pronunciation accuracy; preserve existing practice data.
- Decision gate: collect at least two independent reviews and obtain Fred's approval before writing work into the project's sole execution handoff file.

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
