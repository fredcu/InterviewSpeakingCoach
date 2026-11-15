import XCTest
@testable import InterviewSpeakingCoach

final class WordDrillTests: XCTestCase {
    func testWordAlignmentOutcomes() {
        assert("think", "think", "think", .clear, heardAs: nil)
        assert("Think.", "think", "think", .clear, heardAs: nil)
        assert("think", "sink", "think", .missed, heardAs: "sink")
        assert("I think so", "I sink so", "think", .missed, heardAs: "sink")
        assert("I really think so", "I sink so", "think", .missed, heardAs: "sink")
        assert("think about it", "sink about it", "think", .missed, heardAs: "sink")
        assert("I think", "I sink", "think", .missed, heardAs: "sink")
        assert("I think so", "I so", "think", .missed, heardAs: nil)
        assert("I think so", "", "think", .missed, heardAs: nil)
        assert("I think about it", "I think a bout it", "think", .clear, heardAs: nil)
    }

    func testConfidenceAndAlternatives() {
        let uncertain = WordDrill.evaluate(word: "think",
                                           targetText: "think",
                                           transcript: "think",
                                           words: [.init(word: "think", timestamp: 0, duration: 0.4, confidence: 0.3, alternatives: ["sink"])])
        XCTAssertEqual(uncertain.result, .unclear)
        XCTAssertTrue(uncertain.isAssessable)
        XCTAssertEqual(uncertain.confidence, 0.3)
        XCTAssertEqual(uncertain.alternatives, ["sink"])

        let clear = WordDrill.evaluate(word: "think",
                                       targetText: "think",
                                       transcript: "think",
                                       words: [.init(word: "think", timestamp: 0, duration: 0.4, confidence: 0.9)])
        XCTAssertEqual(clear.result, .clear)
        XCTAssertTrue(clear.isAssessable)

        let unavailable = WordDrill.evaluate(word: "think",
                                             targetText: "think",
                                             transcript: "think",
                                             words: [.init(word: "think", timestamp: 0, duration: 0.4, confidence: 0)])
        XCTAssertFalse(unavailable.isAssessable)
        XCTAssertNil(unavailable.confidence)
    }

    func testZeroConfidenceOnTargetWordIsNotAssessableWhenOtherWordsHaveConfidence() {
        let outcome = WordDrill.evaluate(word: "think",
                                         targetText: "I think",
                                         transcript: "I think",
                                         words: [
                                            .init(word: "I", timestamp: 0, duration: 0.2, confidence: 0.9),
                                            .init(word: "think", timestamp: 0.3, duration: 0.4, confidence: 0)
                                         ])

        XCTAssertEqual(outcome.result, .clear)
        XCTAssertFalse(outcome.isAssessable)
        XCTAssertNil(outcome.confidence)
    }

    func testMissingOrUnmatchedASRWordsAreNotAssessable() {
        let empty = WordDrill.evaluate(word: "think", targetText: "think", transcript: "think", words: [])
        XCTAssertFalse(empty.isAssessable)

        let unmatched = WordDrill.evaluate(word: "stock",
                                           targetText: "stock",
                                           transcript: "I think stock",
                                           words: [.init(word: "think", timestamp: 1, duration: 0.4, confidence: 0.9)])
        XCTAssertFalse(unmatched.isAssessable)
    }

    func testTargetMissingIsAUsageMiss() {
        let outcome = WordDrill.evaluate(word: "think", targetText: "answer", transcript: "answer", words: [])
        XCTAssertEqual(outcome.result, .missed)
        XCTAssertTrue(outcome.isAssessable)
    }

    func testWordCardPromptIncludesRequiredRulesAndContext() {
        let prompt = LLMClient.wordCardPrompt(word: "supplier", context: "I worked with suppliers.")
        for text in ["supplier", "I worked with suppliers.", "Australian English (en-AU)", "stressIndex", "\"syllables\" must be an array of strings", "8–16 words", "Do not assess or comment on the user's pronunciation"] {
            XCTAssertTrue(prompt.contains(text))
        }
    }

    func testWordDrillPromptIncludesEveryInputAndLimit() {
        let card = WordCard(ipa: "/θɪŋk/", syllables: ["think"], stressIndex: 0, tip: "词尾轻收", pitfall: "吞掉 k", examples: [])
        let prompt = LLMClient.wordDrillFeedbackPrompt(word: "think",
                                                       card: card,
                                                       targetText: "I think so",
                                                       transcript: "I sink so",
                                                       result: .missed,
                                                       heardAs: "sink",
                                                       confidence: 0.3,
                                                       alternatives: ["sink", "thing"],
                                                       recentResults: [.clear, .missed, .missed, .missed])
        for text in ["think", "I think so", "I sink so", "missed", "sink", "0.30", "thing", "clear, missed, missed, missed", "\"\(L("标准音"))\", \"\(L("慢速"))\" and \"\(L("对比"))\""] {
            XCTAssertTrue(prompt.contains(text))
        }
        XCTAssertTrue(prompt.contains("You cannot judge phonemes or accent from this text; do not score accent and do not describe what the user's accent sounds like. The recogniser not catching a word only means it did not understand it; it is not necessarily a pronunciation error."))
        XCTAssertTrue(prompt.contains("Only give advice when the result is unclear or missed. Use plain English, at most 3 sentences, and quote the specific English word."))
        XCTAssertTrue(prompt.contains("Suggest listening to the \"\(L("标准音"))\" a few times and using \"\(L("对比"))\" before recording again."))

        let withoutSuggestion = LLMClient.wordDrillFeedbackPrompt(word: "think", card: nil,
                                                                  targetText: "think", transcript: "sink",
                                                                  result: .missed, heardAs: "sink", confidence: nil,
                                                                  alternatives: [], recentResults: [.clear, .missed, .clear, .missed, .clear])
        XCTAssertTrue(withoutSuggestion.contains("Last five results: clear, missed, clear, missed, clear"))
        XCTAssertFalse(withoutSuggestion.contains("Suggest listening to the"))
        XCTAssertTrue(withoutSuggestion.contains("Word card: none"))
        XCTAssertTrue(withoutSuggestion.contains("Confidence: unavailable"))
    }

    func testPromptsContainNoHanCharactersInEnglish() {
        UserDefaults.standard.set("en", forKey: "appLanguage")
        defer { UserDefaults.standard.removeObject(forKey: "appLanguage") }
        let card = WordCard(ipa: "/θɪŋk/", syllables: ["think"], stressIndex: 0, tip: "Final k is light.", pitfall: nil, examples: [])
        let prompts = [LLMClient.wordCardPrompt(word: "think", context: nil),
                       LLMClient.wordCardPrompt(word: "supplier", context: "I worked with suppliers."),
                       LLMClient.wordDrillFeedbackPrompt(word: "think",
                                                         card: card,
                                                         targetText: "I think so",
                                                         transcript: "I sink so",
                                                         result: .missed,
                                                         heardAs: "sink",
                                                         confidence: 0.3,
                                                         alternatives: ["sink"],
                                                         recentResults: [.missed, .missed, .missed]),
                       LLMClient.pronunciationFeedbackPrompt(target: "I worked with suppliers.",
                                                             transcript: "I worked with supplier.",
                                                             mismatchedWords: ["suppliers"],
                                                             metrics: nil)]
        for prompt in prompts {
            XCTAssertEqual(Self.unexpectedHanCharacters(in: prompt), [], prompt)
        }
    }

    func testPromptsUseTheOnScreenButtonNamesInChinese() {
        UserDefaults.standard.set("zh-Hans", forKey: "appLanguage")
        defer { UserDefaults.standard.removeObject(forKey: "appLanguage") }
        let prompt = LLMClient.wordDrillFeedbackPrompt(word: "think", card: nil,
                                                       targetText: "think", transcript: "sink",
                                                       result: .missed, heardAs: "sink", confidence: nil,
                                                       alternatives: [], recentResults: [.missed, .missed, .missed])
        XCTAssertTrue(prompt.contains("\"标准音\", \"慢速\" and \"对比\""))
        XCTAssertFalse(prompt.contains("Listen"))
    }

    func testDisplayedListsUseTheSeparatorOfTheInterfaceLanguage() {
        UserDefaults.standard.set("en", forKey: "appLanguage")
        XCTAssertEqual(joinedList(["sink (30%)", "thing (12%)"]), "sink (30%), thing (12%)")
        XCTAssertEqual(joinedList(["sink"]), "sink")
        XCTAssertEqual(joinedList([]), "")

        UserDefaults.standard.set("zh-Hans", forKey: "appLanguage")
        XCTAssertEqual(joinedList(["sink (30%)", "thing (12%)"]), "sink (30%)、thing (12%)")
        UserDefaults.standard.removeObject(forKey: "appLanguage")
    }

    func testWordCardTipKeepsLongEnglishAndTruncatesOnlyBeyond160() {
        let kept = WordCard(ipa: "/x/", syllables: ["supplier"], stressIndex: 0,
                            tip: String(repeating: "a", count: 150), pitfall: nil, examples: [])
        XCTAssertEqual(WordCard.validated(kept, for: "supplier")?.tip.count, 150)

        let cut = WordCard(ipa: "/x/", syllables: ["supplier"], stressIndex: 0,
                           tip: String(repeating: "b", count: 170), pitfall: nil, examples: [])
        XCTAssertEqual(WordCard.validated(cut, for: "supplier")?.tip.count, 160)
    }

    func testWordCardParsingAndValidation() throws {
        let valid = #"{"ipa":"/səˈplaɪər/","syllables":["sup","pli","er"],"stressIndex":1,"tip":"注意重音","pitfall":"吞掉词尾","examples":["I worked with a supplier to improve planning in my last role.","This sentence does not include the target word.","I worked with a supplier to improve stock planning across busy teams."]}"#
        let card = try LLMClient.parseWordCard("```json\n\(valid)\n```", for: "supplier")
        XCTAssertEqual(card.syllables, ["sup", "pli", "er"])
        XCTAssertEqual(card.stressIndex, 1)
        XCTAssertEqual(card.examples.count, 2)

        let mismatch = WordCard(ipa: "/x/", syllables: ["wrong"], stressIndex: 0, tip: String(repeating: "提", count: 200), pitfall: nil, examples: ["No target here."])
        let checked = try XCTUnwrap(WordCard.validated(mismatch, for: "supplier"))
        XCTAssertEqual(checked.syllables, [])
        XCTAssertEqual(checked.stressIndex, 0)
        XCTAssertEqual(checked.tip.count, 160)
        XCTAssertEqual(checked.examples, [])

        let badStress = WordCard(ipa: "/x/", syllables: ["supplier"], stressIndex: 2, tip: "", pitfall: nil, examples: [])
        XCTAssertEqual(WordCard.validated(badStress, for: "supplier")?.syllables, [])
        XCTAssertThrowsError(try LLMClient.parseWordCard(#"{"ipa":"","syllables":[],"stressIndex":0,"tip":"","examples":[]}"#, for: "supplier"))
    }

    func testWordCardParsesTheLoggedHealthResponse() throws {
        let response = """
        ```json
        {
          "ipa": "/helθ/",
          "syllables": "health",
          "stressIndex": 0,
          "tip": "注意结尾的 /θ/ 音，舌尖要轻轻抵住上齿背，并吹气。",
          "pitfall": "避免发成 'hell' 或 'helt'。",
          "examples": [
            "We need to maintain optimal stock health to ensure high product availability.",
            "Monitoring inventory health is crucial for our supply chain performance."
          ]
        }
        ```
        """
        let card = try LLMClient.parseWordCard(response, for: "health")
        XCTAssertEqual(card.ipa, "/helθ/")
        XCTAssertEqual(card.syllables, ["health"])
        XCTAssertEqual(card.stressIndex, 0)
        XCTAssertNotNil(card.pitfall)
        XCTAssertEqual(card.examples.count, 2)
    }

    func testWordCardAcceptsArraySyllablesStringStressAndMissingPitfall() throws {
        let response = #"{"ipa":"/ɹɪˈplenɪʃmənt/","syllables":["re","plen","ish","ment"],"stressIndex":"1","tip":"注意重音","examples":"I improved replenishment planning in my last role."}"#
        let card = try LLMClient.parseWordCard(response, for: "replenishment")
        XCTAssertEqual(card.syllables, ["re", "plen", "ish", "ment"])
        XCTAssertEqual(card.stressIndex, 1)
        XCTAssertNil(card.pitfall)
        XCTAssertEqual(card.examples, ["I improved replenishment planning in my last role."])
    }

    func testWordCardDefaultsOptionalFieldsAndKeepsEncodingFormat() throws {
        let card = try LLMClient.parseWordCard(#"{"ipa":"/helθ/","syllables":"health"}"#, for: "health")
        XCTAssertEqual(card.stressIndex, 0)
        XCTAssertEqual(card.tip, "")
        XCTAssertNil(card.pitfall)
        XCTAssertEqual(card.examples, [])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(card)) as? [String: Any])
        XCTAssertTrue(object["syllables"] is [String])
        XCTAssertEqual(object["stressIndex"] as? Int, 0)
    }

    func testWordCardSyllableStringSplitsOnSupportedSeparators() throws {
        for (value, expected) in [("re·plen·ish·ment", ["re", "plen", "ish", "ment"]),
                                  ("re-plen-ish-ment", ["re", "plen", "ish", "ment"]),
                                  ("re/plen/ish/ment", ["re", "plen", "ish", "ment"]),
                                  ("re plen ish ment", ["re", "plen", "ish", "ment"])] {
            let json = #"{"ipa":"/x/","syllables":"\#(value)","tip":""}"#
            XCTAssertEqual(try LLMClient.parseWordCard(json, for: "replenishment").syllables, expected)
        }
    }

    func testWordCardRequiresIPA() {
        XCTAssertThrowsError(try LLMClient.parseWordCard(#"{"syllables":"health"}"#, for: "health"))
    }

    func testWordCardRetriesMalformedOrEmptyResponseExactlyOnce() async throws {
        let valid = #"{"ipa":"/helθ/","syllables":"health"}"#
        for malformed in [false, true] {
            var calls = 0
            let card = try await LLMClient.wordCard(word: "health") {
                calls += 1
                if calls == 1 {
                    if malformed { throw LLMError.malformedResponse }
                    throw LLMError.emptyResponse
                }
                return valid
            }
            XCTAssertEqual(calls, 2)
            XCTAssertEqual(card.syllables, ["health"])
        }

        var calls = 0
        do {
            _ = try await LLMClient.wordCard(word: "health") {
                calls += 1
                if calls == 1 { throw LLMError.emptyResponse }
                throw LLMError.malformedResponse
            }
            XCTFail("Expected the second malformed response to fail")
        } catch LLMError.malformedResponse {
            XCTAssertEqual(calls, 2)
        }
    }

    func testWordCardDoesNotRetryOtherErrors() async {
        var calls = 0
        do {
            _ = try await LLMClient.wordCard(word: "health") {
                calls += 1
                throw LLMError.serverError("unavailable")
            }
            XCTFail("Expected server error")
        } catch LLMError.serverError {
            XCTAssertEqual(calls, 1)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private static func unexpectedHanCharacters(in text: String) -> [Character] {
        text.filter { character in
            guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else { return false }
            return (0x4E00...0x9FFF).contains(scalar.value)
        }
    }

    private func assert(_ target: String,
                        _ transcript: String,
                        _ word: String,
                        _ result: DrillResult,
                        heardAs: String?,
                        file: StaticString = #filePath,
                        line: UInt = #line) {
        let words = PronunciationPractice.tokens(in: transcript).enumerated().map { index, token in
            SpeechMetricWord(word: token.original,
                             timestamp: Double(index),
                             duration: 0.2,
                             confidence: 0.9)
        }
        let outcome = WordDrill.evaluate(word: word, targetText: target, transcript: transcript, words: words)
        XCTAssertEqual(outcome.result, result, file: file, line: line)
        XCTAssertEqual(outcome.heardAs, heardAs, file: file, line: line)
    }
}
