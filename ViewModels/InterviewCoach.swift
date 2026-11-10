import Foundation
import Combine

enum MicrophoneOwner: Equatable {
    case interview
    case pronunciation
    case wordDrill
}

@MainActor
final class InterviewCoach: ObservableObject {
    @Published private(set) var phase: CoachPhase = .idle
    @Published private(set) var question = ""
    @Published private(set) var session: InterviewSession?
    @Published private(set) var currentModelAnswer: String?
    @Published private(set) var currentModelAnswerSource: ModelAnswerSource?
    @Published private(set) var isGeneratingModelAnswer = false
    @Published private(set) var modelAnswerError: String?
    @Published private(set) var modelAnswerWasShown = false
    @Published private(set) var microphoneOwner: MicrophoneOwner?
    @Published var errorMessage: String?
    @Published var connectionStatus = L("尚未检查")

    let speech = SpeechInput()
    let audio = SpeechOutput()
    private var pendingAnswer: RecordedAnswer?
    private var remainingBankQuestions: [QuestionBankItem] = []
    private var currentBankItem: QuestionBankItem?
    private var modelAnswerCache: [String: String] = [:]
    private var generatingAnswerFor: String?
    private var answerGeneration = 0
    private var pendingNextQuestion: PendingNextQuestion?
    private var isPickedMode = false
    @Published private(set) var isRetrying = false

    var hasPendingNextQuestion: Bool { pendingNextQuestion != nil }

    func acquireMicrophone(for owner: MicrophoneOwner) -> Bool {
        guard microphoneOwner == nil else { return false }
        microphoneOwner = owner
        return true
    }

    func releaseMicrophone(for owner: MicrophoneOwner) {
        guard microphoneOwner == owner else { return }
        microphoneOwner = nil
    }

    static func nextStep(isRetry: Bool,
                         pendingNextQuestion: PendingNextQuestion?,
                         isLastQuestion: Bool,
                         review: CoachReview,
                         bankQuestions: [QuestionBankItem],
                         fallback: String,
                         isPickedMode: Bool = false) -> PendingNextQuestion? {
        guard !isRetry else { return pendingNextQuestion }
        guard !isLastQuestion else { return nil }
        if isPickedMode {
            // Picked questions run in bank order; the model's nextQuestion / isFollowUp are ignored.
            return bankQuestions.first.map { PendingNextQuestion(question: $0.question, bankItem: $0) }
        }
        switch selectNextQuestion(review: review, bankQuestions: bankQuestions, fallback: fallback) {
        case .followUp(let question), .model(let question), .fallback(let question):
            return PendingNextQuestion(question: question, bankItem: nil)
        case .bank(let item):
            return PendingNextQuestion(question: item.question, bankItem: item)
        }
    }

    static func selectNextQuestion(review: CoachReview,
                                   bankQuestions: [QuestionBankItem],
                                   fallback: String) -> InterviewQuestionSource {
        let next = review.nextQuestion?.trimmingCharacters(in: .whitespacesAndNewlines)
        if review.isFollowUp == true, let next, !next.isEmpty { return .followUp(next) }
        if let bankQuestion = bankQuestions.first { return .bank(bankQuestion) }
        if let next, !next.isEmpty { return .model(next) }
        return .fallback(fallback)
    }

    static func selectInitialQuestion(firstQuestion: String?,
                                      bankQuestions: [QuestionBankItem]) -> InitialQuestionSelection {
        var remaining = bankQuestions
        guard let firstQuestion else {
            guard !remaining.isEmpty else {
                return InitialQuestionSelection(question: nil, bankItem: nil, remainingBankQuestions: [])
            }
            let item = remaining.removeFirst()
            return InitialQuestionSelection(question: item.question,
                                            bankItem: item,
                                            remainingBankQuestions: remaining)
        }

        let key = firstQuestion.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matchingItem = remaining.first {
            $0.question.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
        }
        remaining.removeAll {
            $0.question.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
        }
        return InitialQuestionSelection(question: firstQuestion,
                                        bankItem: matchingItem,
                                        remainingBankQuestions: remaining)
    }

    func checkConnection(settings: AppSettings) {
        let config = LLMConfiguration(from: settings)
        connectionStatus = L("正在连接…")
        Task {
            do { connectionStatus = try await LLMClient(configuration: config).connectivityCheck() }
            catch { connectionStatus = error.localizedDescription }
        }
    }

    func start(settings: AppSettings, firstQuestion: String? = nil, selectedQuestions: [QuestionBankItem]? = nil) {
        guard phase == .idle || phase == .finished || phase == .failed else { return }
        errorMessage = nil
        pendingAnswer = nil
        question = ""
        isPickedMode = !(selectedQuestions ?? []).isEmpty
        let initialQuestion: InitialQuestionSelection
        if let picked = selectedQuestions, let first = picked.first {
            initialQuestion = InitialQuestionSelection(question: first.question, bankItem: first,
                                                       remainingBankQuestions: Array(picked.dropFirst()))
        } else {
            initialQuestion = Self.selectInitialQuestion(firstQuestion: firstQuestion,
                                                         bankQuestions: JobStore.loadPracticeQuestions(activeJobID: settings.activeJobID).shuffled())
        }
        remainingBankQuestions = initialQuestion.remainingBankQuestions
        currentBankItem = nil
        currentModelAnswer = nil
        currentModelAnswerSource = nil
        modelAnswerError = nil
        modelAnswerWasShown = false
        isGeneratingModelAnswer = false
        modelAnswerCache = [:]
        generatingAnswerFor = nil
        pendingNextQuestion = nil
        isRetrying = false
        phase = .connecting
        let config = LLMConfiguration(from: settings)
        session = InterviewSession(jobTitle: settings.jobTitle,
                                   jobID: UUID(uuidString: settings.activeJobID),
                                   strictMode: settings.strictMode,
                                   targetQuestions: isPickedMode ? (selectedQuestions?.count ?? 0) : settings.targetQuestions)
        Task {
            do {
                if let opening = initialQuestion.question {
                    setQuestion(opening, bankItem: initialQuestion.bankItem, settings: settings)
                } else {
                    let opening = try await LLMClient(configuration: config).firstQuestion()
                    guard !opening.isEmpty else { throw LLMError.emptyResponse }
                    setQuestion(opening, bankItem: nil, settings: settings)
                }
                phase = .ready
                if settings.speakQuestions { audio.say(question) }
            } catch {
                errorMessage = error.localizedDescription
                phase = .failed
            }
        }
    }

    func beginAnswer(settings: AppSettings) {
        guard phase == .ready, acquireMicrophone(for: .interview) else { return }
        audio.stopSpeaking()
        errorMessage = nil
        Task {
            do {
                try await speech.start(allowNetworkSpeech: settings.allowNetworkSpeech)
                phase = .recording
            } catch {
                errorMessage = error.localizedDescription
                releaseMicrophone(for: .interview)
                phase = .ready
            }
        }
    }

    func finishAnswer(settings: AppSettings) {
        guard phase == .recording else { return }
        phase = .evaluating
        Task {
            let answer = await speech.stop()
            releaseMicrophone(for: .interview)
            guard !answer.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = L("没有识别到英文回答。录音仍保存在设备中，可重录这道题。")
                phase = .ready
                return
            }
            pendingAnswer = answer
            await processPendingAnswer(settings: settings)
        }
    }

    func retryEvaluation(settings: AppSettings) {
        guard phase == .failed && pendingAnswer != nil else { return }
        phase = .evaluating
        errorMessage = nil
        Task { await processPendingAnswer(settings: settings) }
    }

    func retryReviewedQuestion(settings: AppSettings) {
        guard phase == .reviewed else { return }
        audio.stopSpeaking()
        errorMessage = nil
        isRetrying = true
        phase = .ready
        if settings.speakQuestions { audio.say(question) }
    }

    func advanceAfterQuestion(settings: AppSettings) {
        guard phase == .reviewed || (phase == .ready && isRetrying) else { return }
        audio.stopSpeaking()
        errorMessage = nil
        isRetrying = false
        if let next = pendingNextQuestion {
            pendingNextQuestion = nil
            setQuestion(next.question, bankItem: next.bankItem, settings: settings)
            phase = .ready
            if settings.speakQuestions { audio.say(question) }
        } else {
            finishInterview(settings: settings)
        }
    }

    private func finishInterview(settings: AppSettings) {
        guard var session else { return }
        session.finishedAt = Date()
        self.session = session
        pendingNextQuestion = nil
        isRetrying = false
        setQuestion("", bankItem: nil, settings: settings)
        phase = .finished
        do { try SessionStore.save(session) }
        catch { errorMessage = L("本地记录保存失败：\(error.localizedDescription)") }
    }

    func prepareModelAnswer(settings: AppSettings) {
        guard !settings.strictMode, !question.isEmpty else { return }
        modelAnswerWasShown = true
        if let currentBankItem {
            currentModelAnswer = currentBankItem.modelAnswer
            currentModelAnswerSource = .bank
            modelAnswerError = nil
            return
        }
        if let cached = modelAnswerCache[question] {
            currentModelAnswer = cached
            currentModelAnswerSource = .generated
            modelAnswerError = nil
            return
        }
        guard generatingAnswerFor != question else { return }

        let requestedQuestion = question
        let client = LLMClient(configuration: LLMConfiguration(from: settings))
        let generation = answerGeneration
        generatingAnswerFor = requestedQuestion
        isGeneratingModelAnswer = true
        modelAnswerError = nil
        Task {
            do {
                let answer = try await client.modelAnswer(question: requestedQuestion)
                guard answerGeneration == generation else { return }
                modelAnswerCache[requestedQuestion] = answer
                if question == requestedQuestion {
                    currentModelAnswer = answer
                    currentModelAnswerSource = .generated
                    isGeneratingModelAnswer = false
                }
            } catch {
                guard answerGeneration == generation else { return }
                if question == requestedQuestion {
                    modelAnswerError = error.localizedDescription
                    isGeneratingModelAnswer = false
                }
            }
            if answerGeneration == generation, generatingAnswerFor == requestedQuestion {
                generatingAnswerFor = nil
            }
        }
    }

    private func processPendingAnswer(settings: AppSettings) async {
        guard var session, let pendingAnswer else { return }
        let retry = isRetrying
        let answered = session.answeredQuestionCount
        let isLast = answered + 1 >= session.targetQuestions
        let hasNext = retry ? pendingNextQuestion != nil : !isLast
        let config = LLMConfiguration(from: settings)
        do {
            let review = try await LLMClient(configuration: config)
                .evaluate(question: question,
                          transcript: pendingAnswer.transcript,
                          earlier: session.exchanges,
                          hasNext: hasNext,
                          metrics: pendingAnswer.metrics)
            let exchange = InterviewExchange(question: question,
                                             transcript: pendingAnswer.transcript,
                                             recordingFilename: pendingAnswer.recordingFilename,
                                             durationSeconds: pendingAnswer.durationSeconds,
                                             review: review,
                                             metrics: pendingAnswer.metrics,
                                             modelAnswer: currentModelAnswer,
                                             modelAnswerSource: currentModelAnswerSource,
                                             modelAnswerShown: modelAnswerWasShown,
                                             isRetry: retry ? true : nil)
            session.exchanges.append(exchange)
            self.pendingAnswer = nil
            let next = Self.nextStep(isRetry: retry,
                                     pendingNextQuestion: pendingNextQuestion,
                                     isLastQuestion: isLast,
                                     review: review,
                                     bankQuestions: remainingBankQuestions,
                                     fallback: Self.fallbackQuestion(after: answered + 1),
                                     isPickedMode: isPickedMode)
            if !retry, let bankItem = next?.bankItem,
               remainingBankQuestions.first?.id == bankItem.id {
                remainingBankQuestions.removeFirst()
            }
            pendingNextQuestion = next
            isRetrying = false
            if session.strictMode {
                pendingNextQuestion = nil
                if let next {
                    setQuestion(next.question, bankItem: next.bankItem, settings: settings)
                    phase = .ready
                    if settings.speakQuestions { audio.say(question) }
                } else {
                    session.finishedAt = Date()
                    setQuestion("", bankItem: nil, settings: settings)
                    phase = .finished
                }
            } else {
                phase = .reviewed
            }
            self.session = session
            do { try SessionStore.save(session) }
            catch { errorMessage = L("本地记录保存失败：\(error.localizedDescription)") }
        } catch {
            errorMessage = error.localizedDescription
            phase = .failed
            // Preserve the pending answer so the user can retry without recording again.
        }
    }

    func replayQuestion() { if !question.isEmpty { audio.say(question) } }

    /// The same question has a different answer under another job, so the cache is dropped on switching.
    func clearModelAnswerCache() {
        answerGeneration += 1
        modelAnswerCache = [:]
        generatingAnswerFor = nil
        currentModelAnswer = nil
        currentModelAnswerSource = nil
        modelAnswerError = nil
        isGeneratingModelAnswer = false
    }

    private func setQuestion(_ text: String, bankItem: QuestionBankItem?, settings: AppSettings) {
        question = text
        currentBankItem = bankItem
        currentModelAnswer = bankItem?.modelAnswer
        currentModelAnswerSource = bankItem == nil ? nil : .bank
        modelAnswerError = nil
        modelAnswerWasShown = false
        isGeneratingModelAnswer = false
        if settings.showModelAnswer && !settings.strictMode { prepareModelAnswer(settings: settings) }
    }

    private static func fallbackQuestion(after exchangeCount: Int) -> String {
        let fallback = [
            "Tell me about a time you identified an inventory discrepancy. What did you do personally?",
            "How do you prioritise replenishment decisions when supply is constrained?",
            "Describe an ERP or systems change you supported and how you verified data quality.",
            "Tell me about a difficult supplier or stakeholder discussion and how you handled it.",
            "How do you balance inventory availability, working capital and service levels?"
        ]
        return fallback[exchangeCount % fallback.count]
    }

    func replay(_ exchange: InterviewExchange) {
        guard let filename = exchange.recordingFilename else { return }
        do { try audio.playRecorded(filename) }
        catch { errorMessage = L("播放录音失败：\(error.localizedDescription)") }
    }

    func endEarly() {
        guard var session else { return }
        if phase == .recording {
            errorMessage = L("请先结束当前录音。")
            return
        }
        audio.stopSpeaking()
        session.finishedAt = Date()
        self.session = session
        pendingNextQuestion = nil
        isRetrying = false
        phase = .finished
        try? SessionStore.save(session)
    }

    func reset() {
        guard phase != .recording && phase != .evaluating else { return }
        answerGeneration += 1
        audio.stopSpeaking()
        session = nil
        question = ""
        pendingAnswer = nil
        remainingBankQuestions = []
        isPickedMode = false
        currentBankItem = nil
        currentModelAnswer = nil
        currentModelAnswerSource = nil
        modelAnswerError = nil
        modelAnswerWasShown = false
        isGeneratingModelAnswer = false
        generatingAnswerFor = nil
        modelAnswerCache = [:]
        pendingNextQuestion = nil
        isRetrying = false
        errorMessage = nil
        phase = .idle
    }
}
