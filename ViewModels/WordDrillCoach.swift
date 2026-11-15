import Foundation
import Combine

@MainActor
final class WordDrillCoach: ObservableObject {
    @Published private(set) var list: PracticeWordList
    @Published var newWord = ""
    @Published private(set) var inputError: String?
    @Published private(set) var storageError: String?
    @Published private(set) var unreadableFilename: String?
    @Published var activeWordKey: String?
    @Published private(set) var queueKeys: [String] = []
    @Published private(set) var selectedTargetIndex = 0
    @Published private(set) var isStartingRecording = false
    @Published private(set) var isRecording = false
    @Published private(set) var isFinishingRecording = false
    @Published private(set) var recordingError: String?
    @Published private(set) var loadingCardKeys: Set<String> = []
    @Published private(set) var cardErrors: [String: String] = [:]
    @Published private(set) var isLoadingFeedback = false
    @Published private(set) var feedback: String?
    @Published private(set) var feedbackError: String?
    @Published private(set) var currentAttempt: DrillAttempt?
    @Published private(set) var needsRecordingRetry = false

    private let settings: AppSettings
    private let interviewCoach: InterviewCoach
    private let root: URL
    private var queueIndex = 0
    private var queuePassAttemptDate: Date?
    private var feedbackAttempt: DrillAttempt?
    private var questionSentences: [PronunciationSentence] = []

    var input: SpeechInput { interviewCoach.speech }
    var audio: SpeechOutput { interviewCoach.audio }
    var microphoneOwner: MicrophoneOwner? { interviewCoach.microphoneOwner }

    init(settings: AppSettings,
         interviewCoach: InterviewCoach,
         root: URL = PracticeWordStore.documentsDirectory()) {
        self.settings = settings
        self.interviewCoach = interviewCoach
        self.root = root
        do {
            let loaded = try PracticeWordStore.load(in: root)
            list = loaded.list
            unreadableFilename = loaded.unreadableFilename
        } catch {
            list = PracticeWordList()
            storageError = error.localizedDescription
        }
    }

    var dueCount: Int { list.words.filter { $0.isDue }.count }
    var isQueueMode: Bool { !queueKeys.isEmpty }
    var activeWord: PracticeWord? { activeWordKey.flatMap { word(for: $0) } }
    var isPassed: Bool { activeWord?.isPassed == true }
    var canAdvanceQueue: Bool { isQueueMode && isPassed && queuePassAttemptDate != nil }
    var nextActionTitle: String { canAdvanceQueue ? L("下一个") : L("再来一次") }
    var canStartRecording: Bool {
        !isStartingRecording && !isRecording && !isFinishingRecording &&
            interviewCoach.microphoneOwner == nil &&
            interviewCoach.phase != .recording && interviewCoach.phase != .evaluating
    }
    var activeSentences: [String] { activeWord.map { sentenceOptions(for: $0) } ?? [] }
    var activeTargetMode: DrillMode { selectedTargetIndex == 0 ? .word : .sentence }
    var activeTargetText: String? {
        guard let word = activeWord else { return nil }
        if selectedTargetIndex == 0 { return word.word }
        let sentences = sentenceOptions(for: word)
        let index = selectedTargetIndex - 1
        return sentences.indices.contains(index) ? sentences[index] : nil
    }

    func word(for key: String) -> PracticeWord? {
        let normalized = PracticeWordList.key(for: key)
        return list.words.first { $0.key == normalized }
    }

    func hasWord(_ word: String) -> Bool { self.word(for: word) != nil }

    func addManualWord() {
        do {
            guard try list.add(newWord, source: .manual) != nil else { return }
            newWord = ""
            inputError = nil
            save()
        } catch {
            inputError = error.localizedDescription
        }
    }

    func addMisheardWord(_ item: MisheardWord, from exchange: InterviewExchange) -> String? {
        let heard = item.heard.trimmingCharacters(in: .whitespacesAndNewlines)
        let intended = item.intended.trimmingCharacters(in: .whitespacesAndNewlines)
        guard PracticeWordList.containsWord(heard, in: exchange.transcript),
              intended.caseInsensitiveCompare(heard) != .orderedSame,
              PracticeWordList.validationError(for: intended) == nil else { return nil }
        let key = PracticeWordList.key(for: intended)
        if let existing = word(for: key) { return existing.key }
        guard let sentence = PronunciationPractice.splitSentences(exchange.transcript)
            .first(where: { PracticeWordList.containsWord(heard, in: $0) }) else { return nil }
        let origin = WordOrigin(sentence: sentence,
                                question: exchange.question,
                                recordingFilename: exchange.recordingFilename,
                                timestamp: nil,
                                duration: nil,
                                date: exchange.askedAt)
        guard let added = try? list.add(intended, origin: origin, source: .interview) else { return nil }
        save()
        return added
    }

    func addWeakPointWord(_ rawWord: String, origin: WordOrigin?) -> String? {
        if let existing = word(for: rawWord) { return existing.key }
        guard PracticeWordList.validationError(for: rawWord) == nil else { return nil }
        do {
            guard let key = try list.add(rawWord, origin: origin, source: .interview) else { return nil }
            save()
            return key
        } catch { return nil }
    }

    @discardableResult
    func addSentenceWords(_ rawWords: [String], sentence: String, question: String?) -> [String] {
        let origin = WordOrigin(sentence: sentence,
                               question: question,
                               recordingFilename: nil,
                               timestamp: nil,
                               duration: nil,
                               date: Date())
        var keys: [String] = []
        var seen = Set<String>()
        for rawWord in rawWords {
            let key = PracticeWordList.key(for: rawWord)
            guard seen.insert(key).inserted,
                  PracticeWordList.validationError(for: rawWord) == nil else { continue }
            if let added = try? list.add(rawWord, origin: origin, source: .sentence) { keys.append(added) }
        }
        if !keys.isEmpty { save() }
        return keys
    }

    func sentenceOptions(for word: PracticeWord) -> [String] {
        let fromBank = questionSentences
            .filter { PracticeWordList.containsWord(word.key, in: $0.text) }
            .map(\.text)
        let examples = word.card?.examples.filter { PracticeWordList.containsWord(word.key, in: $0) } ?? []
        var unique: [String] = []
        for sentence in fromBank + examples where !unique.contains(where: { $0.caseInsensitiveCompare(sentence) == .orderedSame }) {
            unique.append(sentence)
            if unique.count == 2 { break }
        }
        return unique
    }

    func openWord(_ key: String) {
        guard let word = word(for: key) else { return }
        audio.stopSpeaking()
        loadQuestionSentences()
        queueKeys = []
        queueIndex = 0
        queuePassAttemptDate = nil
        activeWordKey = word.key
        currentAttempt = nil
        needsRecordingRetry = false
        selectedTargetIndex = 0
        resetFeedback()
        recordingError = nil
        loadCard(for: word.key)
    }

    func startTraining() {
        queueKeys = list.words.filter(\.isDue).map(\.key)
        guard !queueKeys.isEmpty else { return }
        queueIndex = 0
        queuePassAttemptDate = nil
        showQueueWord(at: queueIndex)
    }

    func selectTarget(_ index: Int) {
        guard index == 0 || (1...activeSentences.count).contains(index) else { return }
        selectedTargetIndex = index
        needsRecordingRetry = false
        audio.stopSpeaking()
    }

    func playOriginRecording(for word: PracticeWord) throws {
        guard let origin = word.origins.first,
              let filename = origin.recordingFilename,
              let timestamp = origin.timestamp,
              Self.isSafeFilename(filename),
              FileManager.default.fileExists(atPath: recordingsDirectory.appendingPathComponent(filename).path) else { return }
        let from = max(0, timestamp - 0.7)
        let to = timestamp + max(origin.duration ?? 0.8, 0.5) + 0.7
        try audio.playRecordedSegment(filename, from: from, to: to)
    }

    var originRecordingAvailable: Bool {
        guard let origin = activeWord?.origins.first,
              let filename = origin.recordingFilename,
              origin.timestamp != nil,
              Self.isSafeFilename(filename) else { return false }
        return FileManager.default.fileExists(atPath: recordingsDirectory.appendingPathComponent(filename).path)
    }

    func loadCard(for key: String, retry: Bool = false) {
        guard let word = word(for: key), word.card == nil || retry,
              !loadingCardKeys.contains(key) else { return }
        loadingCardKeys.insert(key)
        cardErrors[key] = nil
        Task { [weak self] in
            guard let self else { return }
            defer { loadingCardKeys.remove(key) }
            do {
                let card = try await LLMClient(configuration: LLMConfiguration(from: settings))
                    .wordCard(word: word.word, context: word.origins.first?.sentence)
                guard list.setCard(card, for: key) else { return }
                save()
            } catch {
                cardErrors[key] = error.localizedDescription
            }
        }
    }

    func beginRecording() {
        guard canStartRecording,
              let key = activeWordKey,
              activeTargetText != nil,
              interviewCoach.acquireMicrophone(for: .wordDrill) else { return }
        isStartingRecording = true
        needsRecordingRetry = false
        recordingError = nil
        audio.stopSpeaking()
        Task {
            do {
                try await interviewCoach.speech.start(allowNetworkSpeech: settings.allowNetworkSpeech)
                isStartingRecording = false
                guard activeWordKey == key else {
                    _ = await interviewCoach.speech.stop()
                    interviewCoach.releaseMicrophone(for: .wordDrill)
                    return
                }
                isRecording = true
            } catch {
                recordingError = error.localizedDescription
                isStartingRecording = false
                interviewCoach.releaseMicrophone(for: .wordDrill)
            }
        }
    }

    func finishRecording() {
        guard isRecording, !isFinishingRecording,
              let key = activeWordKey,
              let target = activeTargetText else { return }
        let mode = activeTargetMode
        isFinishingRecording = true
        Task {
            let answer = await interviewCoach.speech.stop()
            interviewCoach.releaseMicrophone(for: .wordDrill)
            isRecording = false
            isFinishingRecording = false
            record(answer: answer, for: key, targetText: target, mode: mode)
        }
    }

    @discardableResult
    func record(answer: RecordedAnswer,
                for key: String,
                targetText: String,
                mode: DrillMode,
                date: Date = Date()) -> DrillAttempt? {
        let word = word(for: key)?.word ?? key
        let outcome = WordDrill.evaluate(word: word,
                                         targetText: targetText,
                                         transcript: answer.transcript,
                                         words: answer.words)
        guard outcome.isAssessable else {
            deletePracticeRecordings(answer.recordingFilename.map { [$0] } ?? [])
            if activeWordKey == key {
                currentAttempt = nil
                needsRecordingRetry = true
                resetFeedback()
            }
            return nil
        }
        let attempt = DrillAttempt(date: date,
                                   mode: mode,
                                   text: targetText,
                                   transcript: answer.transcript,
                                   result: outcome.result,
                                   confidence: outcome.confidence,
                                   heardAs: outcome.heardAs,
                                   recordingFilename: answer.recordingFilename)
        record(attempt, for: key)

        if activeWordKey == key {
            needsRecordingRetry = false
            resetFeedback()
            if mode == .word, outcome.result == .clear,
               let activeWord, !sentenceOptions(for: activeWord).isEmpty {
                selectedTargetIndex = 1
            }
        }
        if outcome.result != .clear {
            feedbackAlternatives = outcome.alternatives
            requestFeedback(for: key, attempt: attempt, outcome: outcome, transcript: answer.transcript)
        }
        return attempt
    }

    @discardableResult
    func record(_ attempt: DrillAttempt, for key: String) -> [String] {
        let deleted = list.record(attempt: attempt, for: key)
        save()
        deletePracticeRecordings(deleted)
        if activeWordKey == key {
            currentAttempt = attempt
            needsRecordingRetry = false
        }
        if isQueueMode, queueKeys.indices.contains(queueIndex), queueKeys[queueIndex] == key {
            queuePassAttemptDate = word(for: key)?.isPassed == true ? attempt.date : nil
        }
        return deleted
    }

    func retryFeedback() {
        guard let key = activeWordKey, let attempt = currentAttempt else { return }
        let outcome = DrillOutcome(result: attempt.result,
                                   confidence: attempt.confidence,
                                   heardAs: attempt.heardAs,
                                   alternatives: feedbackAlternatives)
        requestFeedback(for: key, attempt: attempt, outcome: outcome, transcript: attempt.transcript ?? "")
    }

    func repeatOrAdvance() {
        if canAdvanceQueue {
            advanceQueue()
        } else {
            beginRecording()
        }
    }

    func advanceQueue() {
        guard isQueueMode, canStartRecording else { return }
        queueIndex += 1
        showQueueWord(at: queueIndex)
    }

    func closeWord() {
        guard !isRecording && !isStartingRecording else { return }
        audio.stopSpeaking()
        activeWordKey = nil
        currentAttempt = nil
        needsRecordingRetry = false
        queueKeys = []
        queueIndex = 0
        queuePassAttemptDate = nil
        selectedTargetIndex = 0
        resetFeedback()
    }

    func deleteWord(_ key: String) {
        guard list.words.contains(where: { $0.key == key }) else { return }
        let removedFromQueue = queueKeys.firstIndex(of: key)
        let recordings = list.remove(key: key)
        deletePracticeRecordings(recordings)
        save()
        if let removedFromQueue {
            queueKeys.remove(at: removedFromQueue)
            if removedFromQueue < queueIndex { queueIndex -= 1 }
            if activeWordKey == key { showQueueWord(at: queueIndex) }
        } else if activeWordKey == key {
            closeWord()
        }
    }

    private func showQueueWord(at index: Int) {
        var next = index
        while queueKeys.indices.contains(next) {
            if let word = word(for: queueKeys[next]), word.isDue {
                loadQuestionSentences()
                queueIndex = next
                activeWordKey = word.key
                currentAttempt = nil
                needsRecordingRetry = false
                queuePassAttemptDate = nil
                selectedTargetIndex = 0
                resetFeedback()
                recordingError = nil
                audio.stopSpeaking()
                loadCard(for: word.key)
                return
            }
            next += 1
        }
        closeWord()
    }

    private func requestFeedback(for key: String,
                                 attempt: DrillAttempt,
                                 outcome: DrillOutcome,
                                 transcript: String) {
        guard outcome.result != .clear, let word = word(for: key) else { return }
        let recent = Array(word.attempts.prefix(5).map(\.result))
        let card = word.card
        feedbackAttempt = attempt
        isLoadingFeedback = true
        feedbackError = nil
        feedback = nil
        Task { [weak self] in
            guard let self else { return }
            do {
                let text = try await LLMClient(configuration: LLMConfiguration(from: settings))
                    .wordDrillFeedback(word: word.word,
                                       card: card,
                                       targetText: attempt.text,
                                       transcript: transcript,
                                       result: outcome.result,
                                       heardAs: outcome.heardAs,
                                       confidence: outcome.confidence,
                                       alternatives: outcome.alternatives,
                                       recentResults: recent)
                guard activeWordKey == key, feedbackAttempt == attempt else { return }
                feedback = text
                isLoadingFeedback = false
            } catch {
                guard activeWordKey == key, feedbackAttempt == attempt else { return }
                feedbackError = error.localizedDescription
                isLoadingFeedback = false
            }
        }
    }

    private func resetFeedback() {
        feedbackAttempt = nil
        feedbackAlternatives = []
        feedback = nil
        feedbackError = nil
        isLoadingFeedback = false
    }

    private func loadQuestionSentences() {
        questionSentences = PronunciationPractice.sentences(from: JobStore.loadPracticeQuestions(activeJobID: settings.activeJobID))
    }

    private var feedbackAlternatives: [String] = []

    private var recordingsDirectory: URL { root.appendingPathComponent("Recordings", isDirectory: true) }

    private func save() {
        do {
            try PracticeWordStore.save(list, in: root)
            storageError = nil
        } catch {
            storageError = error.localizedDescription
        }
    }

    private func deletePracticeRecordings(_ filenames: [String]) {
        for filename in Set(filenames) where Self.isSafeFilename(filename) {
            let url = recordingsDirectory.appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: url.path) { try? FileManager.default.removeItem(at: url) }
        }
    }

    private static func isSafeFilename(_ filename: String) -> Bool {
        let name = URL(fileURLWithPath: filename).lastPathComponent
        return name == filename && name != "." && name != ".."
    }
}
