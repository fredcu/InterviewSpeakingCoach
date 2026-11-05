import Foundation
import Combine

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
    @Published var errorMessage: String?
    @Published var connectionStatus = "尚未检查"

    let speech = SpeechInput()
    let audio = SpeechOutput()
    private var pendingAnswer: RecordedAnswer?
    private var remainingBankQuestions: [QuestionBankItem] = []
    private var currentBankItem: QuestionBankItem?
    private var modelAnswerCache: [String: String] = [:]
    private var generatingAnswerFor: String?
    /// Next question (nil question = the interview had finished) parked while the previous one is re-answered.
    private var stashedNext: StashedNext?
    private var lastAnsweredBankItem: QuestionBankItem?
    @Published private(set) var isRetrying = false
    @Published private(set) var endedEarly = false

    private struct StashedNext {
        var question: String?
        var bankItem: QuestionBankItem?
        var finishedAt: Date?
    }

    enum NextStep: Equatable {
        case stashed
        case question(InterviewQuestionSource)
        case finish
    }

    static func nextStep(isRetry: Bool,
                         hasStashedNext: Bool,
                         isLastQuestion: Bool,
                         review: CoachReview,
                         bankQuestions: [QuestionBankItem],
                         fallback: String) -> NextStep {
        if isRetry { return hasStashedNext ? .stashed : .finish }
        if isLastQuestion { return .finish }
        return .question(selectNextQuestion(review: review, bankQuestions: bankQuestions, fallback: fallback))
    }

    var canRetryPrevious: Bool {
        guard let session, !session.strictMode, !isRetrying, !session.exchanges.isEmpty else { return false }
        switch phase {
        case .ready: return true
        case .finished: return !endedEarly
        default: return false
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
        connectionStatus = "正在连接…"
        Task {
            do { connectionStatus = try await LLMClient(configuration: config).connectivityCheck() }
            catch { connectionStatus = error.localizedDescription }
        }
    }

    func start(settings: AppSettings, firstQuestion: String? = nil) {
        guard phase == .idle || phase == .finished || phase == .failed else { return }
        errorMessage = nil
        pendingAnswer = nil
        question = ""
        let initialQuestion = Self.selectInitialQuestion(firstQuestion: firstQuestion,
                                                         bankQuestions: SessionStore.loadQuestionBank().shuffled())
        remainingBankQuestions = initialQuestion.remainingBankQuestions
        currentBankItem = nil
        currentModelAnswer = nil
        currentModelAnswerSource = nil
        modelAnswerError = nil
        modelAnswerWasShown = false
        isGeneratingModelAnswer = false
        modelAnswerCache = [:]
        generatingAnswerFor = nil
        stashedNext = nil
        lastAnsweredBankItem = nil
        isRetrying = false
        endedEarly = false
        phase = .connecting
        let config = LLMConfiguration(from: settings)
        session = InterviewSession(jobTitle: settings.jobTitle,
                                   strictMode: settings.strictMode,
                                   targetQuestions: settings.targetQuestions)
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
        guard phase == .ready else { return }
        audio.stopSpeaking()
        errorMessage = nil
        Task {
            do {
                try await speech.start(allowNetworkSpeech: settings.allowNetworkSpeech)
                phase = .recording
            } catch {
                errorMessage = error.localizedDescription
                phase = .ready
            }
        }
    }

    func finishAnswer(settings: AppSettings) {
        guard phase == .recording else { return }
        phase = .evaluating
        Task {
            let answer = await speech.stop()
            guard !answer.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                errorMessage = "没有识别到英文回答。录音仍保存在设备中，可重录这道题。"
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

    func retryPrevious(settings: AppSettings) {
        guard canRetryPrevious, var session, let last = session.exchanges.last else { return }
        audio.stopSpeaking()
        errorMessage = nil
        let wasFinished = phase == .finished
        stashedNext = StashedNext(question: wasFinished ? nil : question,
                                  bankItem: wasFinished ? nil : currentBankItem,
                                  finishedAt: session.finishedAt)
        session.finishedAt = nil
        self.session = session
        isRetrying = true
        setQuestion(last.question, bankItem: lastAnsweredBankItem, settings: settings)
        phase = .ready
        if settings.speakQuestions { audio.say(question) }
    }

    func backToNext(settings: AppSettings) {
        guard phase == .ready, isRetrying, let stash = stashedNext else { return }
        audio.stopSpeaking()
        errorMessage = nil
        stashedNext = nil
        isRetrying = false
        if let next = stash.question {
            setQuestion(next, bankItem: stash.bankItem, settings: settings)
            phase = .ready
            if settings.speakQuestions { audio.say(question) }
        } else {
            session?.finishedAt = stash.finishedAt
            setQuestion("", bankItem: nil, settings: settings)
            phase = .finished
        }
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
        generatingAnswerFor = requestedQuestion
        isGeneratingModelAnswer = true
        modelAnswerError = nil
        Task {
            do {
                let answer = try await client.modelAnswer(question: requestedQuestion)
                modelAnswerCache[requestedQuestion] = answer
                if question == requestedQuestion {
                    currentModelAnswer = answer
                    currentModelAnswerSource = .generated
                    isGeneratingModelAnswer = false
                }
            } catch {
                if question == requestedQuestion {
                    modelAnswerError = error.localizedDescription
                    isGeneratingModelAnswer = false
                }
            }
            if generatingAnswerFor == requestedQuestion { generatingAnswerFor = nil }
        }
    }

    private func processPendingAnswer(settings: AppSettings) async {
        guard var session, let pendingAnswer else { return }
        let retry = isRetrying
        let answered = session.answeredQuestionCount
        let hasStashedNext = stashedNext?.question != nil
        let isLast = answered + 1 >= session.targetQuestions
        let hasNext = retry ? hasStashedNext : !isLast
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
            lastAnsweredBankItem = currentBankItem
            let step = Self.nextStep(isRetry: retry,
                                     hasStashedNext: hasStashedNext,
                                     isLastQuestion: isLast,
                                     review: review,
                                     bankQuestions: remainingBankQuestions,
                                     fallback: Self.fallbackQuestion(after: answered + 1))
            let stash = stashedNext
            stashedNext = nil
            isRetrying = false
            switch step {
            case .finish:
                session.finishedAt = Date()
                setQuestion("", bankItem: nil, settings: settings)
                phase = .finished
            case .stashed:
                setQuestion(stash?.question ?? "", bankItem: stash?.bankItem, settings: settings)
                phase = .ready
                if settings.speakQuestions { audio.say(question) }
            case .question(let source):
                switch source {
                case .followUp(let text), .model(let text), .fallback(let text):
                    setQuestion(text, bankItem: nil, settings: settings)
                case .bank(let item):
                    remainingBankQuestions.removeFirst()
                    setQuestion(item.question, bankItem: item, settings: settings)
                }
                phase = .ready
                if settings.speakQuestions { audio.say(question) }
            }
            self.session = session
            do { try SessionStore.save(session) }
            catch { errorMessage = "本地记录保存失败：\(error.localizedDescription)" }
        } catch {
            errorMessage = error.localizedDescription
            phase = .failed
            // Preserve the pending answer so the user can retry without recording again.
        }
    }

    func replayQuestion() { if !question.isEmpty { audio.say(question) } }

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
        catch { errorMessage = "播放录音失败：\(error.localizedDescription)" }
    }

    func endEarly() {
        guard var session else { return }
        if phase == .recording {
            errorMessage = "请先结束当前录音。"
            return
        }
        audio.stopSpeaking()
        session.finishedAt = Date()
        self.session = session
        stashedNext = nil
        isRetrying = false
        endedEarly = true
        phase = .finished
        try? SessionStore.save(session)
    }

    func reset() {
        guard phase != .recording && phase != .evaluating else { return }
        audio.stopSpeaking()
        session = nil
        question = ""
        pendingAnswer = nil
        remainingBankQuestions = []
        currentBankItem = nil
        currentModelAnswer = nil
        currentModelAnswerSource = nil
        modelAnswerError = nil
        modelAnswerWasShown = false
        isGeneratingModelAnswer = false
        generatingAnswerFor = nil
        modelAnswerCache = [:]
        stashedNext = nil
        lastAnsweredBankItem = nil
        isRetrying = false
        endedEarly = false
        errorMessage = nil
        phase = .idle
    }
}
