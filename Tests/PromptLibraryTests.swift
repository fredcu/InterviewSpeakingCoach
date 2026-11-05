import XCTest
@testable import InterviewSpeakingCoach

final class PromptLibraryTests: XCTestCase {
    func testExtractWrappedJSON() {
        let response = "```json\n{\"grammar\":4,\"notes\":\"ok\"}\n```"
        XCTAssertEqual(PromptLibrary.extractJSONObject(response), "{\"grammar\":4,\"notes\":\"ok\"}")
    }

    func testNoJSON() {
        XCTAssertNil(PromptLibrary.extractJSONObject("No answer"))
    }

    func testWordsPerMinute() {
        let exchange = InterviewExchange(question: "Test", transcript: "I improved inventory accuracy",
                                         recordingFilename: nil, durationSeconds: 15, review: nil)
        XCTAssertEqual(exchange.wordsPerMinute, 16)
    }

    func testScoreBounds() {
        let review = CoachReview(relevance: 10, specificity: 0, structure: 3, grammar: nil,
                                 notes: nil, suggestedAnswer: nil, nextQuestion: nil, isFollowUp: nil)
        XCTAssertEqual(review.dimensions.map(\.1), [5, 1, 3])
    }
}
