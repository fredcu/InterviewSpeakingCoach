import SwiftUI

struct WordDrillView: View {
    @ObservedObject var coach: WordDrillCoach
    @State private var showingPassed = false

    private var learningWords: [PracticeWord] {
        coach.list.words.filter { !$0.isPassed }.sorted(by: wordOrder)
    }

    private var passedWords: [PracticeWord] {
        coach.list.words.filter(\.isPassed).sorted(by: wordOrder)
    }

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("单词", text: $coach.newWord)
                        .onSubmit(coach.addManualWord)
                    Button("添加", action: coach.addManualWord)
                }
                if let error = coach.inputError {
                    Text(error).foregroundStyle(.orange)
                }
                Button {
                    coach.startTraining()
                } label: {
                    HStack {
                        Text("开始训练")
                        Spacer()
                        Text("\(coach.dueCount)").monospacedDigit()
                    }
                }
                .disabled(coach.dueCount == 0)
            }

            if let filename = coach.unreadableFilename {
                Text("词库文件已改名：\(filename)")
                    .foregroundStyle(.orange)
            }
            if let error = coach.storageError {
                Text(error).foregroundStyle(.orange)
            }

            if coach.list.words.isEmpty {
                Text("训练里识别不清的词会出现在这里")
                    .foregroundStyle(.secondary)
            } else {
                if !learningWords.isEmpty {
                    Section("学习中") {
                        ForEach(learningWords) { word in wordRow(word) }
                    }
                }
                if !passedWords.isEmpty {
                    DisclosureGroup("已过关", isExpanded: $showingPassed) {
                        ForEach(passedWords) { word in wordRow(word) }
                    }
                }
            }
        }
        .sheet(isPresented: Binding(get: { coach.activeWordKey != nil }, set: { if !$0 { coach.closeWord() } })) {
            if let key = coach.activeWordKey {
                WordDrillCardView(coach: coach, key: key)
                    .id(key)
                    .interactiveDismissDisabled(coach.isRecording || coach.isStartingRecording || coach.isFinishingRecording)
                    #if os(iOS)
                    .presentationDetents([.large])
                    #endif
            }
        }
    }

    private func wordRow(_ word: PracticeWord) -> some View {
        Button { coach.openWord(word.key) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(word.word).foregroundStyle(.primary)
                    attemptDots(word.attempts.prefix(5).map(\.result))
                }
                Spacer(minLength: 4)
                if word.interviewHitCount > 0 {
                    Text("\(word.interviewHitCount) 次识别不清")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { coach.deleteWord(word.key) } label: {
                Label("删除", systemImage: "trash")
            }
        }
        #if os(macOS)
        .contextMenu {
            Button(role: .destructive) { coach.deleteWord(word.key) } label: {
                Label("删除", systemImage: "trash")
            }
        }
        #endif
    }

    private func attemptDots(_ results: [DrillResult]) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                Text(result == .clear ? "●" : "○")
                    .foregroundStyle(result == .clear ? .green : .secondary)
                    .accessibilityLabel(result == .clear ? Text("认出来了") : Text("其他结果"))
            }
        }
        .font(.caption2)
    }

    private func wordOrder(_ lhs: PracticeWord, _ rhs: PracticeWord) -> Bool {
        if lhs.interviewHitCount != rhs.interviewHitCount { return lhs.interviewHitCount > rhs.interviewHitCount }
        let leftDate = lhs.attempts.first?.date ?? .distantPast
        let rightDate = rhs.attempts.first?.date ?? .distantPast
        return leftDate == rightDate ? lhs.word.localizedCaseInsensitiveCompare(rhs.word) == .orderedAscending : leftDate > rightDate
    }
}

private struct WordDrillCardView: View {
    @ObservedObject var coach: WordDrillCoach
    let key: String
    @State private var showingCardInfo = false
    @State private var playbackError: String?

    private var word: PracticeWord? { coach.word(for: key) }
    private var attempt: DrillAttempt? { coach.currentAttempt }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let word {
                    HStack(alignment: .top) {
                        wordHeading(word)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        #if os(macOS)
                        Button("关闭", action: coach.closeWord)
                            .disabled(coach.isRecording || coach.isStartingRecording || coach.isFinishingRecording)
                        #endif
                    }
                    listeningControls(word)
                    targetPicker
                    if coach.activeTargetMode == .sentence, let target = coach.activeTargetText {
                        HStack(alignment: .top, spacing: 12) {
                            Text(highlightedTarget(target, word: word.word))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                            Button("听标准") { coach.audio.say(target) }
                                .buttonStyle(.borderless)
                        }
                    }
                    recordingControls
                    if coach.needsRecordingRetry {
                        Text(L("没听清，再录一次")).foregroundStyle(.orange)
                    } else if let attempt {
                        resultPanel(attempt)
                    }
                    progress(word)
                }
            }
            .padding(20)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onDisappear { coach.audio.stopSpeaking() }
    }

    private func wordHeading(_ word: PracticeWord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.word).font(.largeTitle.bold())
                if word.isPassed {
                    Text("已过关")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.green.opacity(0.14), in: Capsule())
                }
            }
            if let card = word.card {
                HStack(spacing: 10) {
                    Text(card.ipa)
                    syllableText(card)
                    Button("ⓘ") { showingCardInfo = true }
                        .buttonStyle(.borderless)
                        .popover(isPresented: $showingCardInfo) {
                            Text("音标和提示由本地模型生成，可能有误，以标准音为准。")
                                .padding(14)
                                .frame(maxWidth: 280)
                        }
                }
                .font(.subheadline)
            } else if coach.loadingCardKeys.contains(key) {
                ProgressView()
            } else if let error = coach.cardErrors[key] {
                HStack {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                    Button("重试") { coach.loadCard(for: key, retry: true) }
                        .buttonStyle(.borderless)
                }
            }
        }
    }

    private func syllableText(_ card: WordCard) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(card.syllables.enumerated()), id: \.offset) { index, syllable in
                if index > 0 { Text("·").foregroundStyle(.secondary) }
                Text(index == card.stressIndex ? syllable.uppercased() : syllable)
                    .fontWeight(index == card.stressIndex ? .bold : .regular)
            }
        }
    }

    private func listeningControls(_ word: PracticeWord) -> some View {
        HStack(spacing: 10) {
            Button("标准音") { coach.audio.say(word.word) }
            Button("慢速") { coach.audio.say(word.word, rate: SpeechOutput.slowRate) }
            if coach.originRecordingAvailable {
                if let filename = word.origins.first?.recordingFilename,
                   coach.audio.playingFilename == filename {
                    PlaybackControls(audio: coach.audio)
                } else {
                    Button("当时的录音") {
                        do { try coach.playOriginRecording(for: word); playbackError = nil }
                        catch { playbackError = error.localizedDescription }
                    }
                }
            }
        }
        .buttonStyle(.bordered)
        .disabled(coach.microphoneOwner != nil)
    }

    private var targetPicker: some View {
        HStack(spacing: 8) {
            targetButton(L("单词"), index: 0)
            ForEach(Array(coach.activeSentences.enumerated()), id: \.offset) { index, _ in
                targetButton(L("句 \(index + 1)"), index: index + 1)
            }
        }
        .buttonStyle(.bordered)
    }

    private func targetButton(_ title: String, index: Int) -> some View {
        Button(title) { coach.selectTarget(index) }
            .tint(coach.selectedTargetIndex == index ? .accentColor : .gray)
    }

    @ViewBuilder
    private var recordingControls: some View {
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
            HStack(spacing: 10) {
                Button { coach.repeatOrAdvance() } label: {
                    Label(attempt == nil ? L("开始录音") : coach.nextActionTitle,
                          systemImage: attempt == nil ? "mic.fill" : "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!coach.canStartRecording)

                if coach.isQueueMode && !coach.canAdvanceQueue {
                    Button("下一个", action: coach.advanceQueue)
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .disabled(!coach.canStartRecording)
                }
            }
        }
        if coach.isStartingRecording || coach.isFinishingRecording { ProgressView() }
        if let error = coach.recordingError { Text(error).font(.subheadline).foregroundStyle(.orange) }
        if let error = playbackError { Text(error).font(.subheadline).foregroundStyle(.orange) }
    }

    @ViewBuilder
    private func resultPanel(_ attempt: DrillAttempt) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            switch attempt.result {
            case .clear: Text("认出来了").foregroundStyle(.green)
            case .unclear: Text("认出来了，但不太确定").foregroundStyle(.yellow)
            case .missed: (Text("没认出来") + Text(attempt.heardAs.map { L("，听成：\($0)") } ?? "")).foregroundStyle(.orange)
            }

            if attempt.mode == .sentence {
                Text(pronunciationComparisonText(for: PronunciationPractice.compare(target: attempt.text, transcript: attempt.transcript ?? "")))
                    .textSelection(.enabled)
            }

            if let filename = attempt.recordingFilename {
                HStack {
                    Button("对比") { coach.audio.compare(text: attempt.text, recordingFilename: filename) }
                    Button("回听") {
                        do { try coach.audio.playRecorded(filename); playbackError = nil }
                        catch { playbackError = error.localizedDescription }
                    }
                }
                .buttonStyle(.borderless)
                if coach.audio.playingFilename == filename { PlaybackControls(audio: coach.audio) }
            }

            if attempt.result != .clear {
                if coach.isLoadingFeedback {
                    ProgressView()
                } else if let error = coach.feedbackError {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error).font(.subheadline)
                        Button("重试", action: coach.retryFeedback).buttonStyle(.borderless)
                    }
                } else if let feedback = coach.feedback {
                    Text(feedback).font(.subheadline).textSelection(.enabled)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private func progress(_ word: PracticeWord) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(word.attempts.prefix(5).enumerated()), id: \.offset) { _, attempt in
                Text(attempt.result == .clear ? "●" : "○")
                    .foregroundStyle(attempt.result == .clear ? .green : .secondary)
                    .accessibilityLabel(attempt.result == .clear ? Text("认出来了") : Text("其他结果"))
            }
        }
        .font(.caption)
    }

    private func highlightedTarget(_ text: String, word: String) -> AttributedString {
        var result = AttributedString(text)
        let lowercased = text.lowercased()
        var searchStart = lowercased.startIndex
        while let range = lowercased.range(of: word.lowercased(), range: searchStart..<lowercased.endIndex) {
            let before = range.lowerBound > lowercased.startIndex ? lowercased[lowercased.index(before: range.lowerBound)] : nil
            let after = range.upperBound < lowercased.endIndex ? lowercased[range.upperBound] : nil
            let beforeIsWord = before.map { $0.isLetter || $0.isNumber || $0 == "'" || $0 == "-" } ?? false
            let afterIsWord = after.map { $0.isLetter || $0.isNumber || $0 == "'" || $0 == "-" } ?? false
            if !beforeIsWord && !afterIsWord, let attributedRange = Range(range, in: result) {
                result[attributedRange].foregroundColor = .orange
                break
            }
            searchStart = range.upperBound
            if searchStart == lowercased.endIndex { break }
        }
        return result
    }
}

