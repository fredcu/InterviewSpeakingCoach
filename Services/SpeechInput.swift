import AVFoundation
import Foundation
import Combine
import Speech

// Uses Apple's Speech.framework; on-device recognition is requested when supported.
// The audio recording is retained as a local CAF file for replay and future acoustic analysis.
@MainActor
final class SpeechInput: ObservableObject {
    @Published private(set) var transcript = ""
    @Published private(set) var isRecording = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-AU"))
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var startedAt: Date?
    private var audioURL: URL?
    private var finalMetrics: SpeechMetrics?
    private var recognitionFinished = false
    private var finalResultContinuation: CheckedContinuation<SpeechMetrics?, Never>?
    private var finalResultTimeout: Task<Void, Never>?

    func start(allowNetworkSpeech: Bool) async throws {
        guard !isRecording else { return }
        let speechAllowed = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
        guard speechAllowed else { throw SpeechInputError.speechDenied }
        let micAllowed = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                continuation.resume(returning: granted)
            }
        }
        guard micAllowed else { throw SpeechInputError.microphoneDenied }
        guard let recognizer, recognizer.isAvailable else { throw SpeechInputError.notAvailable }
        if !recognizer.supportsOnDeviceRecognition && !allowNetworkSpeech {
            throw SpeechInputError.onDeviceUnavailable
        }

        transcript = ""
        finalMetrics = nil
        recognitionFinished = false
        recognitionTask?.cancel()
        recognitionTask = nil

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
        #endif

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw SpeechInputError.invalidAudioFormat
        }
        let url = try SessionStore.newRecordingURL()
        let audioFile = try AVAudioFile(forWriting: url, settings: format.settings)
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal == true
            let failed = error != nil
            let words = isFinal ? result?.bestTranscription.segments.map {
                SpeechMetricWord(word: $0.substring,
                                 timestamp: $0.timestamp,
                                 duration: $0.duration,
                                 confidence: Double($0.confidence))
            } : nil
            let metadata = isFinal ? result?.speechRecognitionMetadata : nil
            let speechDuration = metadata?.speechDuration
            let averagePauseDuration = metadata?.averagePauseDuration
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let text { self.transcript = text }
                if let words {
                    self.finalMetrics = SpeechMetrics.calculate(words: words,
                                                                speechDuration: speechDuration,
                                                                averagePauseDuration: averagePauseDuration)
                    self.finishRecognitionWait()
                } else if failed {
                    self.finishRecognitionWait()
                }
            }
        }

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
            // MVP: small synchronous write in the audio tap. Move writing to a serial audio
            // queue before introducing always-on/full-duplex recording.
            try? audioFile.write(from: buffer)
        }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            request.endAudio()
            recognitionTask?.cancel()
            recognitionTask = nil
            throw error
        }
        self.engine = engine
        self.request = request
        self.startedAt = Date()
        self.audioURL = url
        isRecording = true
    }

    func stop() async -> RecordedAnswer {
        let duration = Date().timeIntervalSince(startedAt ?? Date())
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        engine = nil
        request = nil
        isRecording = false
        let metrics = await withCheckedContinuation { continuation in
            if recognitionFinished {
                continuation.resume(returning: finalMetrics)
            } else {
                finalResultContinuation = continuation
                finalResultTimeout = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    guard !Task.isCancelled else { return }
                    self?.finishRecognitionWait()
                }
            }
        }
        recognitionTask?.cancel()
        recognitionTask = nil
        let result = RecordedAnswer(transcript: transcript,
                                    recordingFilename: audioURL?.lastPathComponent,
                                    durationSeconds: max(0, duration),
                                    metrics: metrics)
        startedAt = nil
        audioURL = nil
        return result
    }

    private func finishRecognitionWait() {
        recognitionFinished = true
        finalResultTimeout?.cancel()
        finalResultTimeout = nil
        guard let continuation = finalResultContinuation else { return }
        finalResultContinuation = nil
        continuation.resume(returning: finalMetrics)
    }
}

enum SpeechInputError: LocalizedError {
    case speechDenied, microphoneDenied, notAvailable, invalidAudioFormat, onDeviceUnavailable

    var errorDescription: String? {
        switch self {
        case .speechDenied: return "请在系统隐私设置中允许语音识别（Speech Recognition）。"
        case .microphoneDenied: return "请在系统隐私设置中允许麦克风。"
        case .notAvailable: return "英语语音识别暂不可用。请检查语言包与网络/设备支持情况。"
        case .invalidAudioFormat: return "麦克风音频格式无效。请重新连接输入设备。"
        case .onDeviceUnavailable: return "此设备暂不支持本地 en-AU 语音识别。请检查语音包，或在设置中明确允许系统在线语音识别。"
        }
    }
}
