import XCTest
@testable import InterviewSpeakingCoach

final class SpeechTranscriptAssemblyTests: XCTestCase {
    func testSentenceRestartPreservesPreviousSentence() {
        var state = SpeechTranscriptAssembly()
        state = state.updating(text: "I checked the stock", isFinal: false, segments: [
            word("I", at: 0), word("checked", at: 0.4), word("the", at: 0.8), word("stock", at: 1.2)
        ])
        state = state.updating(text: "Then", isFinal: false, segments: [
            word("Then", at: 0)
        ])
        state = state.updating(text: "Then I called suppliers", isFinal: false, segments: [
            word("Then", at: 0), word("I", at: 0.4), word("called", at: 0.8), word("suppliers", at: 1.2)
        ])

        XCTAssertEqual(state.transcript, "I checked the stock Then I called suppliers")
        XCTAssertEqual(state.finalWords.map(\.word), ["I", "checked", "the", "stock"])
    }

    func testRestartWithSameFirstWordAndZeroTimestampsPreservesPreviousSentence() {
        var state = SpeechTranscriptAssembly()
        state = state.updating(text: "I worked across the national supply chain team",
                               isFinal: false,
                               segments: ["I", "worked", "across", "the", "national", "supply", "chain", "team"].map {
                                   word($0, at: 0)
                               })
        state = state.updating(text: "I improved", isFinal: false, segments: [
            word("I", at: 0), word("improved", at: 0)
        ])

        XCTAssertEqual(state.transcript, "I worked across the national supply chain team I improved")
        XCTAssertEqual(state.finalWords.map(\.word), ["I", "worked", "across", "the", "national", "supply", "chain", "team"])
    }

    func testMidRecordingFinalDoesNotPreventLaterSentence() {
        var state = SpeechTranscriptAssembly()
        state = state.updating(text: "I checked the stock", isFinal: true, segments: [
            word("I", at: 0), word("checked", at: 0.4), word("the", at: 0.8), word("stock", at: 1.2)
        ])
        state = state.updating(text: "Then I called suppliers", isFinal: true, segments: [
            word("Then", at: 2), word("I", at: 2.4), word("called", at: 2.8), word("suppliers", at: 3.2)
        ])

        XCTAssertEqual(state.transcript, "I checked the stock Then I called suppliers")
        XCTAssertEqual(state.finalWords.map(\.word), ["I", "checked", "the", "stock", "Then", "I", "called", "suppliers"])
    }

    func testPartialRestartKeepsOnlyFinalWords() {
        var state = SpeechTranscriptAssembly()
        state = state.updating(text: "I checked the stock", isFinal: false, segments: [
            word("I", at: 0), word("checked", at: 0.4), word("the", at: 0.8), word("stock", at: 1.2)
        ])
        state = state.updating(text: "Then", isFinal: false, segments: [
            word("Then", at: 0)
        ])
        state = state.updating(text: "Then I called", isFinal: false, segments: [
            word("Then", at: 0), word("I", at: 0.4), word("called", at: 0.8)
        ])

        XCTAssertEqual(state.transcript, "I checked the stock Then I called")
        XCTAssertEqual(state.finalWords.map(\.word), ["I", "checked", "the", "stock"])
    }

    func testGrowingPartialsReplaceCurrentSentence() {
        var state = SpeechTranscriptAssembly()
        state = state.updating(text: "I checked", isFinal: false, segments: [
            word("I", at: 0), word("checked", at: 0.4)
        ])
        state = state.updating(text: "I checked stock", isFinal: false, segments: [
            word("I", at: 0), word("checked", at: 0.4), word("stock", at: 0.8)
        ])

        XCTAssertEqual(state.transcript, "I checked stock")
        XCTAssertTrue(state.finalWords.isEmpty)
    }

    func testEmptyCallbackLeavesAssemblyUnchanged() {
        let state = SpeechTranscriptAssembly()
        XCTAssertEqual(state.updating(text: "", isFinal: false, segments: []), state)
    }

    private func word(_ text: String, at timestamp: Double) -> SpeechMetricWord {
        SpeechMetricWord(word: text, timestamp: timestamp, duration: 0.2, confidence: 0.9)
    }
}
