import AVFoundation
import Foundation
import Combine

@MainActor
final class SpeechOutput: NSObject, ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?

    func say(_ text: String) {
        stopSpeaking()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-AU")
        utterance.rate = 0.47
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    func playRecorded(_ filename: String) throws {
        stopSpeaking()
        let url = SessionStore.recordingsDirectory().appendingPathComponent(filename)
        let player = try AVAudioPlayer(contentsOf: url)
        self.player = player
        player.prepareToPlay()
        player.play()
    }
}
