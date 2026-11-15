import SwiftUI

struct InterviewView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var coach: InterviewCoach
    var onPracticeMisheardWord: ((MisheardWord, InterviewExchange) -> Void)? = nil
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var jobs: JobsModel
    @State private var showingPicker = false
    @State private var bank: [QuestionBankItem] = []
    @State private var jobQuestions: [QuestionBankItem] = []
    @State private var generalQuestions: [QuestionBankItem] = []
    @State private var storedQuestion: String?
    @State private var bankAlert: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if let session = coach.session {
                    progress(session)
                }
                if let message = coach.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                }
                questionPanel
                if coach.phase == .recording {
                    SpeechRecordingPanel(input: coach.speech)
                }
                actionPanel
                if let session = coach.session, !session.exchanges.isEmpty {
                    exchangesPanel(session)
                }
                Text("清晰度基于语音识别置信度，不是音素级发音评分。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Interview Speaking Coach")
        .onAppear { reloadQuestions() }
        .onChange(of: coach.phase) { _, _ in reloadQuestions() }
        .onChange(of: coach.question) { _, _ in storedQuestion = nil }
        .onChange(of: settings.activeJobID) { _, _ in
            // The same question gets a different answer under another job.
            coach.clearModelAnswerCache()
            reloadQuestions()
        }
        .sheet(isPresented: $showingPicker) {
            QuestionPickerView(jobItems: jobQuestions, generalItems: generalQuestions) { picked in
                if coach.phase == .finished { coach.reset() }
                coach.start(settings: settings, selectedQuestions: picked)
            }
        }
        .onDisappear { coach.audio.stopSpeaking() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { coach.audio.stopSpeaking() }
        }
        .alert("无法保存题目", isPresented: Binding(
            get: { bankAlert != nil },
            set: { if !$0 { bankAlert = nil } }
        )) {
            Button("确定", role: .cancel) { bankAlert = nil }
        } message: {
            Text(bankAlert ?? "")
        }
    }

    @MainActor
    private func saveToBank() {
        guard let answer = coach.currentModelAnswer else { return }
        do {
            if try jobs.addToActiveJobQuestions(QuestionBankItem(question: coach.question,
                                                                 modelAnswer: answer)) == nil {
                bankAlert = L("未知错误")
                return
            }
            reloadQuestions()
            storedQuestion = coach.question
        } catch {
            bankAlert = error.localizedDescription
        }
    }

    @MainActor
    private func reloadQuestions() {
        generalQuestions = SessionStore.loadQuestionBank()
        jobQuestions = jobs.activeJob?.questions ?? []
        bank = JobStore.combinedQuestions(job: jobQuestions, general: generalQuestions)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("FACE-TO-FACE PRACTICE")
                .font(.caption.weight(.bold))
                .tracking(1.7)
                .foregroundStyle(.secondary)
            jobTitleView
            HStack(spacing: 8) {
                Label(settings.strictMode ? L("严格模拟") : L("逐题反馈"), systemImage: "person.fill.questionmark")
                Text("·")
                Text("\(settings.targetQuestions) 道题")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One job: plain text. Several jobs: a menu, locked while an interview is running.
    @ViewBuilder
    private var jobTitleView: some View {
        if jobs.jobs.count > 1 {
            Menu {
                ForEach(jobs.jobs) { job in
                    Button {
                        jobs.select(job.id)
                    } label: {
                        if job.id.uuidString == settings.activeJobID {
                            Label(job.title, systemImage: "checkmark")
                        } else {
                            Text(verbatim: job.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(settings.jobTitle)
                        .font(.title2.bold())
                    Image(systemName: "chevron.down")
                        .font(.title3)
                }
            }
            .disabled(coach.phase != .idle && coach.phase != .finished)
        } else {
            Text(settings.jobTitle)
                .font(.title2.bold())
        }
    }

    private func progress(_ session: InterviewSession) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("面试进度")
                Spacer()
                Text("\(session.answeredQuestionCount) / \(session.targetQuestions)")
                    .monospacedDigit()
            }
            .font(.caption)
            ProgressView(value: Double(session.answeredQuestionCount),
                         total: Double(max(1, session.targetQuestions)))
        }
    }

    private var questionPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("AI INTERVIEWER", systemImage: "person.crop.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                if coach.phase == .connecting || coach.phase == .evaluating {
                    ProgressView().controlSize(.small)
                }
            }
            if !coach.question.isEmpty {
                Text(coach.question)
                    .font(.title3.weight(.medium))
                    .textSelection(.enabled)
                HStack(spacing: 14) {
                    Button {
                        coach.replayQuestion()
                    } label: {
                        Label("重听面试官提问", systemImage: "speaker.wave.2")
                    }
                    .buttonStyle(.borderless)
                    .disabled(coach.phase == .recording)

                    if !settings.strictMode {
                        Button {
                            settings.showModelAnswer.toggle()
                            if settings.showModelAnswer { coach.prepareModelAnswer(settings: settings) }
                        } label: {
                            Label("示范回答", systemImage: "text.book.closed")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                if !settings.strictMode && settings.showModelAnswer {
                    modelAnswerPanel
                }
            } else {
                Text(statusText)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 135, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var modelAnswerPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            if coach.currentModelAnswerSource == .generated {
                Text("模型生成")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            if coach.isGeneratingModelAnswer {
                ProgressView()
            } else if let error = coach.modelAnswerError {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error).font(.subheadline)
                    Button("重试") { coach.prepareModelAnswer(settings: settings) }
                        .buttonStyle(.borderless)
                }
            } else if let answer = coach.currentModelAnswer {
                ScrollView {
                    Text(answer)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 220)
                if coach.currentModelAnswerSource == .generated {
                    if storedQuestion == coach.question {
                        Button("已存入题库") {}
                            .buttonStyle(.borderless)
                            .disabled(true)
                    } else {
                        Button("存入题库") { saveToBank() }
                            .buttonStyle(.borderless)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: 220, alignment: .topLeading)
        .padding(10)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
    }

    private var statusText: String {
        switch coach.phase {
        case .idle: return L("准备好后点击「开始面试」。面试官将用英语逐题提问。")
        case .connecting: return L("正在生成面试问题…")
        case .evaluating: return L("正在分析回答并准备下一道问题…")
        case .finished: return L("面试结束。可查看下方复盘或进入训练历史。")
        case .failed: return L("发生问题。请检查提示和模型设置。")
        case .ready, .recording, .reviewed: return ""
        }
    }

    @ViewBuilder
    private var actionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch coach.phase {
            case .idle:
                Button { coach.start(settings: settings) } label: {
                    Label("开始模拟面试", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                pickButton
            case .ready:
                Button { coach.beginAnswer(settings: settings) } label: {
                    Label("开始说话", systemImage: "mic.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(coach.microphoneOwner != nil)
                if coach.isRetrying {
                    advanceQuestionButton
                        .buttonStyle(.bordered)
                }
                Button("提前结束整场面试") { coach.endEarly() }
                    .font(.caption)
            case .recording:
                Button { coach.finishAnswer(settings: settings) } label: {
                    Label("结束回答并提交", systemImage: "stop.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.red)
            case .connecting, .evaluating:
                ProgressView("本地模型处理中…")
                    .frame(maxWidth: .infinity)
            case .reviewed:
                advanceQuestionButton
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                Button {
                    coach.retryReviewedQuestion(settings: settings)
                } label: {
                    Label("重答这一题", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.bordered)
                Button("提前结束整场面试") { coach.endEarly() }
            case .failed:
                if coach.session != nil && coach.question != "" {
                    Button("重试分析这段录音") { coach.retryEvaluation(settings: settings) }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("重新尝试开始面试") { coach.reset(); coach.start(settings: settings) }
                        .buttonStyle(.borderedProminent)
                }
                Button("退出当前面试") { coach.reset() }
                    .buttonStyle(.bordered)
            case .finished:
                Button("开始新一轮") { coach.reset(); coach.start(settings: settings) }
                    .buttonStyle(.borderedProminent)
                pickButton
                Button("返回首页") { coach.reset() }
                    .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private var pickButton: some View {
        if !settings.strictMode && !bank.isEmpty {
            Button { showingPicker = true } label: {
                Label("从题库选题", systemImage: "checklist")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private var advanceQuestionButton: some View {
        Button { coach.advanceAfterQuestion(settings: settings) } label: {
            Label(coach.hasPendingNextQuestion ? L("下一题") : L("完成面试"),
                  systemImage: coach.hasPendingNextQuestion ? "arrow.right" : "checkmark")
                .frame(maxWidth: .infinity)
        }
    }

    private func exchangesPanel(_ session: InterviewSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("回答记录")
                .font(.headline)
            if session.strictMode && coach.phase != .finished {
                Label("严格模拟中：已保存 \(session.exchanges.count) 段回答。结束后展示评分和纠正。",
                      systemImage: "lock.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                let prefixes = InterviewAnswerNumbering.prefixes(for: session.exchanges)
                ForEach(Array(session.exchanges.indices.reversed()), id: \.self) { index in
                    let exchange = session.exchanges[index]
                    ExchangeCard(titlePrefix: prefixes[index],
                                 exchange: exchange,
                                 audio: coach.audio,
                                 replay: { coach.replay(exchange) },
                                 onPracticeMisheardWord: { item in onPracticeMisheardWord?(item, exchange) })
                }
            }
        }
    }
}

struct SpeechRecordingPanel: View {
    @ObservedObject var input: SpeechInput
    var showsTurnBasedHint = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("正在录音", systemImage: "record.circle.fill")
                .font(.headline)
                .foregroundStyle(.red)
            Text(input.transcript.isEmpty ? L("现在用英文回答。自动转写会显示在这里…") : input.transcript)
                .textSelection(.enabled)
                .foregroundStyle(input.transcript.isEmpty ? .secondary : .primary)
                .frame(maxWidth: .infinity, minHeight: 65, alignment: .topLeading)
            if showsTurnBasedHint {
                Text("当前为按回合录制；不会自动打断你。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(15)
        .background(.red.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct ExchangeCard: View {
    let titlePrefix: String
    let exchange: InterviewExchange
    @ObservedObject var audio: SpeechOutput
    let replay: () -> Void
    var onPracticeMisheardWord: ((MisheardWord) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(titlePrefix). \(exchange.question)")
                .font(.headline)
            Text(exchange.transcript)
                .textSelection(.enabled)
            HStack {
                Text("\(Int(exchange.durationSeconds)) 秒")
                Text("·")
                Text(exchange.metrics == nil ? L("\(exchange.wordsPerMinute) WPM（估算）") : L("\(exchange.wordsPerMinute) WPM"))
                Spacer()
                if let filename = exchange.recordingFilename {
                    if audio.playingFilename != filename {
                        Button(action: replay) { Label("回听", systemImage: "play.circle") }
                            .buttonStyle(.borderless)
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if let filename = exchange.recordingFilename, audio.playingFilename == filename {
                PlaybackControls(audio: audio)
            }
            if let review = exchange.review {
                HStack(spacing: 8) {
                    ForEach(review.dimensions.indices, id: \.self) { index in
                        let item = review.dimensions[index]
                        VStack(spacing: 3) {
                            Text("\(item.1)/5").font(.caption.weight(.bold))
                            Text(item.0).font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(7)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                if !review.misheardWords.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("可能听错："))
                            .font(.subheadline)
                        ForEach(review.misheardWords.indices, id: \.self) { index in
                            let item = review.misheardWords[index]
                            let label = "\(item.heard) → \(item.intended)"
                            if PracticeWordList.validationError(for: item.intended) == nil,
                               let onPracticeMisheardWord {
                                Button(label) { onPracticeMisheardWord(item) }
                                    .buttonStyle(.borderless)
                                    .font(.subheadline)
                            } else {
                                Text(label)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if let metrics = exchange.metrics, !metrics.longPauses.isEmpty {
                    Text("长停顿：\(metrics.longPauses.count) 次")
                        .font(.subheadline)
                }
                if let grammarIssues = review.grammarIssues, !grammarIssues.isEmpty {
                    Text(grammarIssues.map { "\($0.quote) → \($0.correction)" }.joined(separator: "\n"))
                        .font(.subheadline)
                }
                if let notes = review.notes, !notes.isEmpty {
                    Text(notes).font(.subheadline)
                }
                if let modelAnswer = exchange.modelAnswer {
                    DisclosureGroup("示范回答") {
                        VStack(alignment: .leading, spacing: 6) {
                            if exchange.modelAnswerSource == .generated {
                                Text("模型生成")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            Text(modelAnswer).font(.subheadline).textSelection(.enabled)
                        }
                    }
                }
                if let answer = review.suggestedAnswer, !answer.isEmpty {
                    Text("改进示范（不应背诵）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(answer).font(.subheadline).italic().textSelection(.enabled)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

}

struct PlaybackControls: View {
    @ObservedObject var audio: SpeechOutput
    @State private var isEditingProgress = false
    @State private var editedProgress: TimeInterval = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button {
                    if audio.isPaused { audio.resumePlayback() }
                    else { audio.pausePlayback() }
                } label: {
                    Image(systemName: audio.isPaused ? "play.circle" : "pause.circle")
                        .font(.title2)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(audio.isPaused ? Text("播放") : Text("暂停"))
                .buttonStyle(.borderless)

                Button { audio.stopPlayback() } label: {
                    Image(systemName: "stop.circle")
                        .font(.title2)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("停止"))
                .buttonStyle(.borderless)
                Spacer(minLength: 8)
                Text("\(SpeechOutput.formattedTime(isEditingProgress ? editedProgress : audio.currentTime)) / \(SpeechOutput.formattedTime(audio.duration))")
                    .font(.caption)
                    .monospacedDigit()
            }
            PlaybackProgressTrack(audio: audio,
                                  isEditing: $isEditingProgress,
                                  editedTime: $editedProgress)
        }
    }
}

struct PlaybackProgressTrack: View {
    @ObservedObject var audio: SpeechOutput
    @Binding var isEditing: Bool
    @Binding var editedTime: TimeInterval

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let time = isEditing ? editedTime : audio.currentTime
            let fraction = audio.duration > 0 ? min(max(time / audio.duration, 0), 1) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.25)).frame(height: 4)
                Capsule().fill(Color.accentColor).frame(width: width * fraction, height: 4)
                Circle().fill(Color.accentColor).frame(width: 12, height: 12)
                    .offset(x: min(max(width * fraction - 6, 0), max(width - 12, 0)))
            }
            .frame(height: 44)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                isEditing = true
                editedTime = audio.duration * min(max(value.location.x / max(width, 1), 0), 1)
            }.onEnded { value in
                editedTime = audio.duration * min(max(value.location.x / max(width, 1), 0), 1)
                audio.seek(to: editedTime)
                isEditing = false
            })
            .accessibilityElement()
            .accessibilityLabel(Text("回放进度"))
            .accessibilityValue(SpeechOutput.formattedTime(time))
            .accessibilityAdjustableAction { direction in
                let delta: TimeInterval = direction == .increment ? 5 : -5
                let current = isEditing ? editedTime : audio.currentTime
                let next = SpeechOutput.clampedTime(current + delta, duration: audio.duration)
                editedTime = next
                audio.seek(to: next)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .accessibilityHidden(audio.duration <= 0)
    }
}
