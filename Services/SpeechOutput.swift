import AVFoundation
import Foundation
import Combine

@MainActor
final class SpeechOutput: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var playingFilename: String?
    @Published private(set) var isPaused = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0

    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var progressTask: Task<Void, Never>?

    func say(_ text: String) {
        stopSpeaking()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-AU")
        utterance.rate = 0.47
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        stopPlayback()
    }

    func stopPlayback() {
        stopProgressUpdates()
        player?.delegate = nil
        player?.stop()
        player = nil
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

    func playRecorded(_ filename: String) throws {
        stopSpeaking()
        let url = SessionStore.recordingsDirectory().appendingPathComponent(filename)
        let player = try AVAudioPlayer(contentsOf: url)
        self.player = player
        player.delegate = self
        player.prepareToPlay()
        playingFilename = filename
        isPaused = false
        currentTime = 0
        duration = player.duration
        guard player.play() else {
            stopPlayback()
            return
        }
        if self.player === player { startProgressUpdates() }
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
            }
        }
    }

    private func stopProgressUpdates() {
        progressTask?.cancel()
        progressTask = nil
    }
}
