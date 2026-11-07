import AVFoundation
import Foundation
import Combine

@MainActor
final class SpeechOutput: NSObject, ObservableObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    @Published private(set) var playingFilename: String?
    @Published private(set) var isPaused = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0

    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var progressTask: Task<Void, Never>?
    private var playbackEndTime: TimeInterval?
    private var pendingComparison: (utterance: ObjectIdentifier, filename: String)?
    private lazy var australianVoice = Self.bestAustralianVoice()

    static let slowRate: Float = 0.32

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func say(_ text: String, rate: Float = 0.47) {
        stopSpeaking()
        speak(text, rate: rate)
    }

    func compare(text: String, recordingFilename: String) {
        stopSpeaking()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = australianVoice
        utterance.rate = 0.47
        pendingComparison = (ObjectIdentifier(utterance), recordingFilename)
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        pendingComparison = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        stopPlayback()
    }

    func stopPlayback() {
        stopProgressUpdates()
        player?.delegate = nil
        player?.stop()
        player = nil
        playbackEndTime = nil
        playingFilename = nil
        isPaused = false
        currentTime = 0
        duration = 0
    }

    func pausePlayback() {
        guard let player, player.isPlaying else { return }
        player.pause()
        currentTime = player.currentTime
        isPaused = true
        stopProgressUpdates()
    }

    func resumePlayback() {
        guard let player, isPaused else { return }
        guard player.play() else {
            stopPlayback()
            return
        }
        isPaused = false
        startProgressUpdates()
    }

    func seek(to time: TimeInterval) {
        guard let player else { return }
        let position = Self.clampedTime(time, duration: player.duration)
        player.currentTime = position
        currentTime = position
    }

    nonisolated static func clampedTime(_ time: TimeInterval, duration: TimeInterval) -> TimeInterval {
        guard time.isFinite, duration.isFinite else { return 0 }
        return min(max(time, 0), max(duration, 0))
    }

    nonisolated static func formattedTime(_ time: TimeInterval) -> String {
        let totalSeconds = time.isFinite ? max(0, Int(time)) : 0
        let seconds = totalSeconds % 60
        return "\(totalSeconds / 60):\(seconds < 10 ? "0" : "")\(seconds)"
    }

    nonisolated static func clampedSegment(from: TimeInterval, to: TimeInterval, duration: TimeInterval) -> ClosedRange<TimeInterval>? {
        guard from.isFinite, to.isFinite, duration.isFinite, duration > 0 else { return nil }
        let start = min(max(from, 0), duration)
        let end = min(max(to, 0), duration)
        guard end > start else { return nil }
        return start...end
    }

    nonisolated static func bestAustralianVoiceIndex(from candidates: [SpeechVoiceCandidate]) -> Int? {
        var bestIndex: Int?
        for index in candidates.indices where candidates[index].language == "en-AU" {
            if let currentIndex = bestIndex {
                if candidates[index].quality > candidates[currentIndex].quality { bestIndex = index }
            } else {
                bestIndex = index
            }
        }
        return bestIndex
    }

    func playRecorded(_ filename: String) throws {
        stopSpeaking()
        let url = SessionStore.recordingsDirectory().appendingPathComponent(filename)
        let player = try AVAudioPlayer(contentsOf: url)
        startPlayback(player, filename: filename, segment: nil)
    }

    func playRecordedSegment(_ filename: String, from: TimeInterval, to: TimeInterval) throws {
        stopSpeaking()
        let url = SessionStore.recordingsDirectory().appendingPathComponent(filename)
        let player = try AVAudioPlayer(contentsOf: url)
        guard let segment = Self.clampedSegment(from: from, to: to, duration: player.duration) else { return }
        startPlayback(player, filename: filename, segment: segment)
    }

    private func startPlayback(_ player: AVAudioPlayer,
                               filename: String,
                               segment: ClosedRange<TimeInterval>?) {
        self.player = player
        player.delegate = self
        player.prepareToPlay()
        playingFilename = filename
        isPaused = false
        currentTime = segment?.lowerBound ?? 0
        duration = player.duration
        playbackEndTime = segment?.upperBound
        player.currentTime = currentTime
        guard player.play() else {
            stopPlayback()
            return
        }
        if self.player === player { startProgressUpdates() }
    }

    private func speak(_ text: String, rate: Float) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = australianVoice
        utterance.rate = rate
        synthesizer.speak(utterance)
    }

    private static func bestAustralianVoice() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        let candidates = voices.map { SpeechVoiceCandidate(language: $0.language, quality: $0.quality.rawValue) }
        guard let index = bestAustralianVoiceIndex(from: candidates) else {
            return AVSpeechSynthesisVoice(language: "en-AU")
        }
        return voices[index]
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, let pending = self.pendingComparison, pending.utterance == utteranceID else { return }
            self.pendingComparison = nil
            do { try self.playRecorded(pending.filename) }
            catch { self.stopPlayback() }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let utteranceID = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, self.pendingComparison?.utterance == utteranceID else { return }
            self.pendingComparison = nil
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let playerID = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let currentPlayer = self.player,
                  ObjectIdentifier(currentPlayer) == playerID else { return }
            self.stopPlayback()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let playerID = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let currentPlayer = self.player,
                  ObjectIdentifier(currentPlayer) == playerID else { return }
            self.stopPlayback()
        }
    }

    private func startProgressUpdates() {
        stopProgressUpdates()
        progressTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 200_000_000) }
                catch { return }
                guard let self, let player = self.player, player.isPlaying else { return }
                self.currentTime = player.currentTime
                if let endTime = self.playbackEndTime, player.currentTime >= endTime {
                    self.stopPlayback()
                    return
                }
            }
        }
    }

    private func stopProgressUpdates() {
        progressTask?.cancel()
        progressTask = nil
    }
}

struct SpeechVoiceCandidate: Equatable {
    let language: String
    let quality: Int
}
