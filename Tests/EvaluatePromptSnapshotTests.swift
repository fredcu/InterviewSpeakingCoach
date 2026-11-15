import XCTest
@testable import InterviewSpeakingCoach

/// OD-3 3.4: pins the exact user message `evaluate` sends, so extracting the prompt into
/// `LLMClient.evaluatePrompt(...)` cannot change behaviour.
@MainActor
final class EvaluatePromptSnapshotTests: XCTestCase {
    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private var configuration: LLMConfiguration {
        LLMConfiguration(provider: .openAI,
                         serverURL: LLMConfiguration.openAIBaseURL,
                         modelID: "gpt-test",
                         token: "sk-test",
                         jobTitle: "Country Replenishment Leader",
                         jobDescription: "Own inventory accuracy and replenishment planning.",
                         resumeNotes: "Led stock accuracy projects across stores.")
    }

    private var earlier: [InterviewExchange] {
        [InterviewExchange(question: "What did you own?",
                           transcript: "i owned inventory accuracy for three stores and we improved it",
                           recordingFilename: nil,
                           durationSeconds: 18,
                           review: nil),
         InterviewExchange(question: "How did you measure it?",
                           transcript: "weekly cycle counts and the gap report",
                           recordingFilename: nil,
                           durationSeconds: 11,
                           review: nil)]
    }

    private var metrics: SpeechMetrics {
        SpeechMetrics(speechStartSeconds: 0.4,
                      wordsPerMinute: 128,
                      averagePauseSeconds: 0.6,
                      longPauses: [LongPause(afterWord: "stock", seconds: 1.9)],
                      lowConfidenceWords: [LowConfidenceWord(word: "replenishment", confidence: 0.42, timestamp: 3.1)],
                      averageConfidence: 0.81)
    }

    private func sentUserMessage(earlier: [InterviewExchange], hasNext: Bool, metrics: SpeechMetrics?) async throws -> String {
        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Data(#"{"choices":[{"message":{"content":"{\"relevance\":3,\"specificity\":3,\"structure\":3,\"grammar\":3,\"fluency\":null,\"clarity\":null,\"grammarIssues\":[],\"misheardWords\":[],\"notes\":\"ok\",\"suggestedAnswer\":\"x\",\"nextQuestion\":\"q\",\"isFollowUp\":true}"}}]}"#.utf8))
        })
        let client = LLMClient(configuration: configuration, session: makeSession())
        _ = try await client.evaluate(question: "Tell me about inventory accuracy.",
                                      transcript: "we improved inventory accuracy by twelve percent in two quarters",
                                      earlier: earlier,
                                      hasNext: hasNext,
                                      metrics: metrics)
        let body = try XCTUnwrap(StubURLProtocol.lastBody)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try XCTUnwrap(object["messages"] as? [[String: Any]])
        return try XCTUnwrap(messages.last?["content"] as? String)
    }

    func testPinnedPromptA() async throws {
        let user = try await sentUserMessage(earlier: earlier, hasNext: true, metrics: metrics)
        XCTAssertEqual(user, #"""
Evaluate this spontaneous spoken interview answer. The transcript may contain ASR errors.
Earlier exchange context:
Question: What did you own?
Candidate answer: i owned inventory accuracy for three stores and we improved it
---
Question: How did you measure it?
Candidate answer: weekly cycle counts and the gap report
Current question: Tell me about inventory accuracy.
Candidate answer transcript: we improved inventory accuracy by twelve percent in two quarters
Speech metrics:
- Speech start delay: 0.4 seconds
- Speaking rate: 128 words per minute
- Average pause: 0.6 seconds
- Long pauses: stock: 1.9 seconds
- Average recognition confidence: 0.81
- Low-confidence words: replenishment (0.42)
There will be another question: true

Return ONLY one JSON object with these exact keys:
{
  "relevance": 1,
  "specificity": 1,
  "structure": 1,
  "grammar": 1,
  "fluency": 1,
  "clarity": 1,
  "grammarIssues": [{"quote":"exact transcript text","correction":"corrected text","type":"past_tense"}],
  "misheardWords": [{"heard":"exact transcript word","intended":"word or phrase"}],
  "notes": "Brief English feedback on the 2 most important issues; quote English fragments for grammar issues. Do not judge accent.",
  "suggestedAnswer": "A concise, natural English improvement that stays strictly within the candidate's stated facts and does NOT invent metrics, responsibilities, or results.",
  "nextQuestion": "An English follow-up that probes the candidate's last answer, or a new relevant question. Empty string if no next question.",
  "isFollowUp": true
}
Relevance, specificity, structure, and grammar scores (1-5) assess only the TRANSCRIPT.
Fluency is a 1-5 score based on available speech timing metrics; return null if those metrics are unavailable.
Clarity is a 1-5 score based only on recognition confidence and means how easy the words were to recognize. It is not phoneme or accent scoring. Return null if confidence data is unavailable or all confidence values are zero.
Each grammarIssues quote MUST be an exact original substring of the candidate answer transcript. Return an empty array when there are no grammar issues. Types must be past_tense, agreement, article, preposition, or other.
Only list a misheardWords item when the transcript word is clearly unreasonable after considering the question, job description, resume, and context, and you can identify the candidate's likely intended word. The heard value MUST be an exact word from the transcript; intended must be an English word or fixed phrase of no more than 3 words. Do not guess. Return at most 5 items, or an empty array when unsure or when there are none.
Never score phoneme pronunciation or accent from text. If the transcript is incomplete, note uncertainty.
If there will be another question, prefer a short probing follow-up if the answer allows it.
If there is not another question, nextQuestion MUST be empty.
JSON only, no markdown or reasoning tags.
"""#)
    }

    func testPinnedPromptB() async throws {
        let user = try await sentUserMessage(earlier: earlier, hasNext: false, metrics: nil)
        XCTAssertEqual(user, #"""
Evaluate this spontaneous spoken interview answer. The transcript may contain ASR errors.
Earlier exchange context:
Question: What did you own?
Candidate answer: i owned inventory accuracy for three stores and we improved it
---
Question: How did you measure it?
Candidate answer: weekly cycle counts and the gap report
Current question: Tell me about inventory accuracy.
Candidate answer transcript: we improved inventory accuracy by twelve percent in two quarters
Speech metrics: unavailable.
There will be another question: false

Return ONLY one JSON object with these exact keys:
{
  "relevance": 1,
  "specificity": 1,
  "structure": 1,
  "grammar": 1,
  "fluency": 1,
  "clarity": 1,
  "grammarIssues": [{"quote":"exact transcript text","correction":"corrected text","type":"past_tense"}],
  "misheardWords": [{"heard":"exact transcript word","intended":"word or phrase"}],
  "notes": "Brief English feedback on the 2 most important issues; quote English fragments for grammar issues. Do not judge accent.",
  "suggestedAnswer": "A concise, natural English improvement that stays strictly within the candidate's stated facts and does NOT invent metrics, responsibilities, or results.",
  "nextQuestion": "An English follow-up that probes the candidate's last answer, or a new relevant question. Empty string if no next question.",
  "isFollowUp": true
}
Relevance, specificity, structure, and grammar scores (1-5) assess only the TRANSCRIPT.
Fluency is a 1-5 score based on available speech timing metrics; return null if those metrics are unavailable.
Clarity is a 1-5 score based only on recognition confidence and means how easy the words were to recognize. It is not phoneme or accent scoring. Return null if confidence data is unavailable or all confidence values are zero.
Each grammarIssues quote MUST be an exact original substring of the candidate answer transcript. Return an empty array when there are no grammar issues. Types must be past_tense, agreement, article, preposition, or other.
Only list a misheardWords item when the transcript word is clearly unreasonable after considering the question, job description, resume, and context, and you can identify the candidate's likely intended word. The heard value MUST be an exact word from the transcript; intended must be an English word or fixed phrase of no more than 3 words. Do not guess. Return at most 5 items, or an empty array when unsure or when there are none.
Never score phoneme pronunciation or accent from text. If the transcript is incomplete, note uncertainty.
If there will be another question, prefer a short probing follow-up if the answer allows it.
If there is not another question, nextQuestion MUST be empty.
JSON only, no markdown or reasoning tags.
"""#)
    }

    func testPinnedPromptC() async throws {
        let user = try await sentUserMessage(earlier: [], hasNext: true, metrics: nil)
        XCTAssertEqual(user, #"""
Evaluate this spontaneous spoken interview answer. The transcript may contain ASR errors.
Earlier exchange context:

Current question: Tell me about inventory accuracy.
Candidate answer transcript: we improved inventory accuracy by twelve percent in two quarters
Speech metrics: unavailable.
There will be another question: true

Return ONLY one JSON object with these exact keys:
{
  "relevance": 1,
  "specificity": 1,
  "structure": 1,
  "grammar": 1,
  "fluency": 1,
  "clarity": 1,
  "grammarIssues": [{"quote":"exact transcript text","correction":"corrected text","type":"past_tense"}],
  "misheardWords": [{"heard":"exact transcript word","intended":"word or phrase"}],
  "notes": "Brief English feedback on the 2 most important issues; quote English fragments for grammar issues. Do not judge accent.",
  "suggestedAnswer": "A concise, natural English improvement that stays strictly within the candidate's stated facts and does NOT invent metrics, responsibilities, or results.",
  "nextQuestion": "An English follow-up that probes the candidate's last answer, or a new relevant question. Empty string if no next question.",
  "isFollowUp": true
}
Relevance, specificity, structure, and grammar scores (1-5) assess only the TRANSCRIPT.
Fluency is a 1-5 score based on available speech timing metrics; return null if those metrics are unavailable.
Clarity is a 1-5 score based only on recognition confidence and means how easy the words were to recognize. It is not phoneme or accent scoring. Return null if confidence data is unavailable or all confidence values are zero.
Each grammarIssues quote MUST be an exact original substring of the candidate answer transcript. Return an empty array when there are no grammar issues. Types must be past_tense, agreement, article, preposition, or other.
Only list a misheardWords item when the transcript word is clearly unreasonable after considering the question, job description, resume, and context, and you can identify the candidate's likely intended word. The heard value MUST be an exact word from the transcript; intended must be an English word or fixed phrase of no more than 3 words. Do not guess. Return at most 5 items, or an empty array when unsure or when there are none.
Never score phoneme pronunciation or accent from text. If the transcript is incomplete, note uncertainty.
If there will be another question, prefer a short probing follow-up if the answer allows it.
If there is not another question, nextQuestion MUST be empty.
JSON only, no markdown or reasoning tags.
"""#)
    }
}
@MainActor
final class MisheardWordsParsingTests: XCTestCase {
    func testKeepsOnlyTranscriptWordsWithARealIntendedWord() async throws {
        let review = try await evaluate(["misheardWords": [
            ["heard": "obtuse", "intended": "Optus"],
            ["heard": "missing", "intended": "supply"],
            ["heard": "parts", "intended": ""],
            ["heard": "pass", "intended": "PASS"],
            ["heard": "appearance", "intended": "experience"]
        ]], transcript: "The obtuse result and appearance were unexpected.")

        XCTAssertEqual(review.misheardWords, [
            MisheardWord(heard: "obtuse", intended: "Optus"),
            MisheardWord(heard: "appearance", intended: "experience")
        ])
    }

    func testOldResponseWithoutMisheardWordsDecodesEmpty() async throws {
        let review = try await evaluate(["relevance": 4], transcript: "I planned stock.")

        XCTAssertEqual(review.misheardWords, [])
    }

    func testOnlyFirstFiveItemsAreKept() async throws {
        let words = ["alpha", "beta", "gamma", "delta", "epsilon", "zeta"]
        let items = words.map { ["heard": $0, "intended": "new\($0)"] }
        let review = try await evaluate(["misheardWords": items], transcript: words.joined(separator: " "))

        XCTAssertEqual(review.misheardWords.map(\.heard), Array(words.prefix(5)))
        XCTAssertEqual(review.misheardWords.count, 5)
    }

    private func evaluate(_ fields: [String: Any], transcript: String) async throws -> CoachReview {
        let content = String(data: try JSONSerialization.data(withJSONObject: fields), encoding: .utf8)!
        let body = try JSONSerialization.data(withJSONObject: [
            "choices": [["message": ["content": content]]]
        ])
        StubURLProtocol.reset { _ in StubURLProtocol.Reply(body: body) }
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [StubURLProtocol.self]
        let configuration = LLMConfiguration(provider: .local,
                                             serverURL: "http://127.0.0.1:1234/v1",
                                             modelID: "google/gemma-4-26b-a4b-qat",
                                             jobTitle: "Spares Planner",
                                             jobDescription: "Optus, SAP ERP, inventory and lead times")
        return try await LLMClient(configuration: configuration,
                                   session: URLSession(configuration: sessionConfiguration))
            .evaluate(question: "Tell me about your planning experience.",
                      transcript: transcript,
                      earlier: [],
                      hasNext: false,
                      metrics: nil)
    }

}
