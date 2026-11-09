import SwiftUI

struct PronunciationView: View {
    @ObservedObject var coach: PronunciationCoach
    @ObservedObject var interviewCoach: InterviewCoach
    @ObservedObject var wordDrillCoach: WordDrillCoach
    @Binding var selectedSection: Int
    @State private var playbackError: String?
    @State private var addedSentenceAttempts: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            Picker("发音练习", selection: $selectedSection) {
                Text("单词").tag(0)
                Text("句子").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.top, 12)

            if selectedSection == 0 {
                WordDrillView(coach: wordDrillCoach)
            } else {
                sentenceContent
            }
        }
        .navigationTitle("发音练习")
        .onAppear { coach.refreshSentenceIfNeeded() }
        .onChange(of: selectedSection) { _, _ in coach.audio.stopSpeaking() }
        .onDisappear { coach.audio.stopSpeaking() }
    }

    private var sentenceContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(coach.sentence.text)
                    .font(.title3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let sourceQuestion = coach.sentence.sourceQuestion {
                    Text(sourceQuestion)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Button {
                        coach.changeSentence()
                    } label: {
                        Label("换一句", systemImage: "shuffle")
                    }
                    .disabled(coach.isRecording)

                    Button {
                        coach.speakSentence()
                    } label: {
                        Label("听标准读音", systemImage: "speaker.wave.2")
                    }
                    .disabled(interviewCoach.microphoneOwner != nil)
                }
                .buttonStyle(.bordered)

                if coach.isRecording {
                    Button { coach.finishRecording() } label: {
                        Label("结束", systemImage: "stop.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.red)
                    .disabled(coach.isFinishingRecording)
                    SpeechRecordingPanel(input: coach.input, showsTurnBasedHint: false)
                } else {
                    Button { coach.beginRecording() } label: {
                        Label("开始录音", systemImage: "mic.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!coach.canStartRecording)
                }

                if let error = coach.recordingError {
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                if let error = playbackError {
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }

                if !coach.attempts.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("尝试记录").font(.headline)
                        ForEach(Array(coach.attempts.enumerated()), id: \.element.id) { index, attempt in
                            attemptCard(attempt, number: coach.attempts.count - index)
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
    }

    private func attemptCard(_ attempt: PronunciationAttempt, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("尝试 \(number)")
                .font(.headline)
            Text(attempt.transcript.isEmpty ? L("（没有识别到语音）") : attempt.transcript)
                .textSelection(.enabled)
            Text("目标词对比")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(pronunciationComparisonText(for: attempt.wordMatches))
                .textSelection(.enabled)

            if !attempt.mismatchedWords.isEmpty {
                Button("练习没对上的词") {
                    wordDrillCoach.addSentenceWords(attempt.mismatchedWords,
                                                    sentence: attempt.target,
                                                    question: coach.sentence.sourceQuestion)
                    addedSentenceAttempts.insert(attempt.id)
                }
                .buttonStyle(.borderless)
                .disabled(addedSentenceAttempts.contains(attempt.id))
            }

            HStack(spacing: 10) {
                Text(attempt.metrics.map { L("\($0.wordsPerMinute) WPM") } ?? L("WPM 不可用"))
                Text("·")
                Text(unclearWordsText(for: attempt))
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if let filename = attempt.recordingFilename {
                if coach.audio.playingFilename == filename {
                    PlaybackControls(audio: coach.audio)
                } else {
                    Button {
                        do {
                            try coach.audio.playRecorded(filename)
                            playbackError = nil
                        } catch {
                            playbackError = error.localizedDescription
                        }
                    } label: {
                        Label("回听", systemImage: "play.circle")
                    }
                    .buttonStyle(.borderless)
                }
            }

            if attempt.isLoadingFeedback {
                ProgressView()
            } else if let error = attempt.feedbackError {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error).font(.subheadline)
                    Button("重试") { coach.retryFeedback(for: attempt.id) }
                        .buttonStyle(.borderless)
                        .disabled(!coach.canStartRecording)
                }
            } else if let feedback = attempt.feedback {
                Text(feedback)
                    .font(.subheadline)
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private func unclearWordsText(for attempt: PronunciationAttempt) -> String {
        guard let metrics = attempt.metrics else { return L("识别不清不可用") }
        if metrics.lowConfidenceWords.isEmpty {
            return metrics.averageConfidence == 0 ? L("识别不清不可用") : L("识别不清：无")
        }
        let words = metrics.lowConfidenceWords.map {
            "\($0.word) \(Int(($0.confidence * 100).rounded()))%"
        }.joined(separator: "、")
        return L("识别不清：\(words)")
    }
}

func pronunciationComparisonText(for matches: [PronunciationWordMatch]) -> AttributedString {
    var result = AttributedString()
    for (index, match) in matches.enumerated() {
        var word = AttributedString(match.word + (index == matches.count - 1 ? "" : " "))
        if !match.matches { word.foregroundColor = .orange }
        result += word
    }
    return result
}
