import Foundation
import Combine

@MainActor
final class PronunciationCoach: ObservableObject {
    @Published private(set) var sentence: PronunciationSentence
    @Published private(set) var attempts: [PronunciationAttempt] = []
    @Published private(set) var isRecording = false
    @Published private(set) var isFinishingRecording = false
    @Published var recordingError: String?

    let input: SpeechInput
    let audio: SpeechOutput
    private let interviewCoach: InterviewCoach
    private let settings: AppSettings

    init(input: SpeechInput, audio: SpeechOutput, interviewCoach: InterviewCoach, settings: AppSettings) {
        self.input = input
        self.audio = audio
        self.interviewCoach = interviewCoach
        self.settings = settings
        let sentences = PronunciationPractice.sentences(from: JobStore.loadPracticeQuestions(activeJobID: settings.activeJobID))
        sentence = sentences.randomElement() ?? PronunciationPractice.fallbackSentences[0]
    }

    var canStartRecording: Bool {
        !isRecording && !isInterviewRecording && interviewCoach.microphoneOwner == nil
    }

    private var isInterviewRecording: Bool {
        interviewCoach.phase == .recording || interviewCoach.phase == .evaluating
    }

    func changeSentence() {
        guard !isRecording else { return }
        let sentences = PronunciationPractice.sentences(from: JobStore.loadPracticeQuestions(activeJobID: settings.activeJobID))
        let choices = PronunciationPractice.choices(from: sentences, excluding: sentence.text)
        guard let next = choices.randomElement() else { return }
        guard next.text != sentence.text else { return }
        audio.stopSpeaking()
        sentence = next
        attempts = []
        recordingError = nil
    }

    func refreshSentenceIfNeeded() {
        guard !isRecording else { return }
        let sentences = PronunciationPractice.sentences(from: JobStore.loadPracticeQuestions(activeJobID: settings.activeJobID))
        let next = PronunciationPractice.refreshedSentence(current: sentence,
                                                          from: sentences,
                                                          at: Int.random(in: 0..<sentences.count))
        guard next.text != sentence.text else { return }
        audio.stopSpeaking()
        sentence = next
        attempts = []
        recordingError = nil
    }

    func speakSentence() {
        audio.say(sentence.text)
    }

    func beginRecording() {
        guard canStartRecording, interviewCoach.acquireMicrophone(for: .pronunciation) else { return }
        recordingError = nil
        audio.stopSpeaking()
        Task {
            do {
                try await input.start(allowNetworkSpeech: settings.allowNetworkSpeech)
                isRecording = true
            } catch {
                recordingError = error.localizedDescription
                interviewCoach.releaseMicrophone(for: .pronunciation)
            }
        }
    }

    func finishRecording() {
        guard isRecording, !isFinishingRecording else { return }
        isFinishingRecording = true
        let target = sentence.text
        Task {
            let answer = await input.stop()
            let wordMatches = PronunciationPractice.compare(target: target, transcript: answer.transcript)
            let attempt = PronunciationAttempt(target: target,
                                               transcript: answer.transcript,
                                               mismatchedWords: wordMatches.filter { !$0.matches }.map(\.word),
                                               recordingFilename: answer.recordingFilename,
                                               metrics: answer.metrics,
                                               wordMatches: wordMatches)
            attempts.insert(attempt, at: 0)
            isRecording = false
            isFinishingRecording = false
            interviewCoach.releaseMicrophone(for: .pronunciation)
            await requestFeedback(for: attempt.id, request: PronunciationPractice.feedbackRequest(for: attempt))
        }
    }

    func retryFeedback(for id: UUID) {
        guard let index = attempts.firstIndex(where: { $0.id == id }), !attempts[index].isLoadingFeedback else { return }
        let request = PronunciationPractice.feedbackRequest(for: attempts[index])
        attempts[index].feedback = nil
        attempts[index].feedbackError = nil
        attempts[index].isLoadingFeedback = true
        Task { await requestFeedback(for: id, request: request) }
    }

    private func requestFeedback(for id: UUID, request: PronunciationFeedbackRequest) async {
        do {
            let feedback = try await LLMClient(configuration: LLMConfiguration(from: settings))
                .pronunciationFeedback(target: request.target,
                                      transcript: request.transcript,
                                      mismatchedWords: request.mismatchedWords,
                                      metrics: request.metrics)
            updateAttempt(id) {
                $0.feedback = feedback
                $0.isLoadingFeedback = false
            }
        } catch {
            updateAttempt(id) {
                $0.feedbackError = error.localizedDescription
                $0.isLoadingFeedback = false
            }
        }
    }

    private func updateAttempt(_ id: UUID, update: (inout PronunciationAttempt) -> Void) {
        guard let index = attempts.firstIndex(where: { $0.id == id }) else { return }
        update(&attempts[index])
    }
}
