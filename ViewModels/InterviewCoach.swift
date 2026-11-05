import Foundation
import Combine

@MainActor
final class InterviewCoach: ObservableObject {
    @Published private(set) var phase: CoachPhase = .idle
    @Published private(set) var question = ""
    @Published private(set) var session: InterviewSession?
    @Published var errorMessage: String?
    @Published var connectionStatus = "尚未检查"

    let speech = SpeechInput()
    let audio = SpeechOutput()
    private var pendingAnswer: RecordedAnswer?

    func checkConnection(settings: AppSettings) {
        let config = LLMConfiguration(from: settings)
        connectionStatus = "正在连接…"
        Task {
            do { connectionStatus = try await LLMClient(configuration: config).connectivityCheck() }
            catch { connectionStatus = error.localizedDescription }
        }
    }

    func start(settings: AppSettings) {
        guard phase == .idle || phase == .finished || phase == .failed else { return }
        errorMessage = nil
        question = ""
        phase = .connecting
        let config = LLMConfiguration(from: settings)
        session = InterviewSession(jobTitle: settings.jobTitle,
                                   strictMode: settings.strictMode,
                                   targetQuestions: settings.targetQuestions)
        Task {
            do {
                let opening = try await LLMClient(configuration: config).firstQuestion()
                guard !opening.isEmpty else { throw LLMError.emptyResponse }
                question = opening
                phase = .ready
                if settings.speakQuestions { audio.say(opening) }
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

    private func processPendingAnswer(settings: AppSettings) async {
        guard var session, let pendingAnswer else { return }
        let isFinal = session.exchanges.count + 1 >= session.targetQuestions
        let config = LLMConfiguration(from: settings)
        do {
            let review = try await LLMClient(configuration: config)
                .evaluate(question: question,
                          transcript: pendingAnswer.transcript,
                          earlier: session.exchanges,
                          hasNext: !isFinal,
                          metrics: pendingAnswer.metrics)
            let exchange = InterviewExchange(question: question,
                                             transcript: pendingAnswer.transcript,
                                             recordingFilename: pendingAnswer.recordingFilename,
                                             durationSeconds: pendingAnswer.durationSeconds,
                                             review: review,
                                             metrics: pendingAnswer.metrics)
            session.exchanges.append(exchange)
            self.pendingAnswer = nil
            if isFinal {
                session.finishedAt = Date()
                question = ""
                phase = .finished
            } else if let followup = review.nextQuestion?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !followup.isEmpty {
                question = followup
                phase = .ready
                if settings.speakQuestions { audio.say(followup) }
            } else {
                // If the model omitted nextQuestion, continue with a stable local fallback
                // instead of discarding a successfully evaluated answer.
                let fallback = [
                    "Tell me about a time you identified an inventory discrepancy. What did you do personally?",
                    "How do you prioritise replenishment decisions when supply is constrained?",
                    "Describe an ERP or systems change you supported and how you verified data quality.",
                    "Tell me about a difficult supplier or stakeholder discussion and how you handled it.",
                    "How do you balance inventory availability, working capital and service levels?"
                ]
                let next = fallback[session.exchanges.count % fallback.count]
                question = next
                phase = .ready
                if settings.speakQuestions { audio.say(next) }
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
        phase = .finished
        try? SessionStore.save(session)
    }

    func reset() {
        guard phase != .recording && phase != .evaluating else { return }
        audio.stopSpeaking()
        session = nil
        question = ""
        pendingAnswer = nil
        errorMessage = nil
        phase = .idle
    }
}
