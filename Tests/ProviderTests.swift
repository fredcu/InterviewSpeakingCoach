import XCTest
@testable import InterviewSpeakingCoach

final class StubURLProtocol: URLProtocol {
    struct Reply {
        var statusCode = 200
        var body = Data()
    }

    private static let lock = NSLock()
    private static var storedHandler: ((URLRequest) throws -> Reply)?
    private static var storedRequests: [URLRequest] = []
    private static var storedBodies: [Data] = []

    static func reset(handler: ((URLRequest) throws -> Reply)? = nil) {
        lock.lock()
        storedHandler = handler
        storedRequests = []
        storedBodies = []
        lock.unlock()
    }

    static var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return storedRequests
    }

    static var bodies: [Data] {
        lock.lock()
        defer { lock.unlock() }
        return storedBodies
    }

    static var lastRequest: URLRequest? { requests.last }
    static var lastBody: Data? { bodies.last }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let handler = Self.storedHandler
        Self.storedRequests.append(request)
        Self.storedBodies.append(Self.bodyData(of: request) ?? Data())
        Self.lock.unlock()

        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let reply = try handler(request)
            let http = HTTPURLResponse(url: request.url ?? URL(string: "https://stub.invalid")!,
                                       statusCode: reply.statusCode,
                                       httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: reply.body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    /// URLSession moves `httpBody` into `httpBodyStream` before URLProtocol sees it.
    private static func bodyData(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let size = 4096
        var buffer = [UInt8](repeating: 0, count: size)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: size)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

@MainActor
final class ProviderTests: XCTestCase {
    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func temporaryLogURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("PV1-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent(UsageLog.fileName)
    }

    private func openAIConfiguration(model: String = "gpt-test",
                                     key: String = "sk-test") -> LLMConfiguration {
        LLMConfiguration(provider: .openAI,
                         serverURL: LLMConfiguration.openAIBaseURL,
                         modelID: model,
                         token: key)
    }

    private func localConfiguration(model: String = "google/gemma-4-26b-a4b-qat") -> LLMConfiguration {
        LLMConfiguration(provider: .local, serverURL: "http://127.0.0.1:1234/v1", modelID: model)
    }

    private func makeClient(_ configuration: LLMConfiguration, logURL: URL? = nil) -> LLMClient {
        LLMClient(configuration: configuration, session: makeSession(), usageLogURL: logURL)
    }

    private func requestBody() throws -> [String: Any] {
        let data = try XCTUnwrap(StubURLProtocol.lastBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func completion(content: String,
                                   finish: String = "stop",
                                   usage: String? = nil) -> Data {
        var object: [String: Any] = [
            "choices": [
                [
                    "message": ["role": "assistant", "content": content],
                    "finish_reason": finish
                ]
            ]
        ]
        if let usage,
           let usageObject = try? JSONSerialization.jsonObject(with: Data(usage.utf8)) {
            object["usage"] = usageObject
        }
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    func testOpenAIRequestUsesCompletionTokenLimit() async throws {
        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "Tell me about yourself."))
        })
        let client = makeClient(openAIConfiguration())

        _ = try await client.firstQuestion()

        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        let body = try requestBody()
        XCTAssertEqual(body["model"] as? String, "gpt-test")
        XCTAssertEqual(body["max_completion_tokens"] as? Int, 3000)
        XCTAssertNil(body["temperature"])
        XCTAssertNil(body["max_tokens"])
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages.first?["role"] as? String, "system")
    }

    func testLocalRequestKeepsTemperatureAndMaxTokens() async throws {
        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "Tell me about yourself."))
        })
        let client = makeClient(localConfiguration())

        _ = try await client.firstQuestion()

        let request = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:1234/v1/chat/completions")
        let body = try requestBody()
        XCTAssertEqual(body["temperature"] as? Double, 0.35)
        XCTAssertEqual(body["max_tokens"] as? Int, 3000)
        XCTAssertNil(body["max_completion_tokens"])
        XCTAssertEqual(body["model"] as? String, "google/gemma-4-26b-a4b-qat")
    }

    func testOpenAIWithoutModelIDFailsBeforeNetwork() async throws {
        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Data(#"{"data":[]}"#.utf8))
        })
        let client = makeClient(openAIConfiguration(model: ""))

        do {
            _ = try await client.firstQuestion()
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(L("请填写 OpenAI 模型 ID")),
                          error.localizedDescription)
        }
        XCTAssertEqual(StubURLProtocol.requests.count, 0)
    }

    func testOpenAIUnauthorizedMessage() async throws {
        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(statusCode: 401,
                                  body: Data(#"{"error":{"message":"Incorrect API key"}}"#.utf8))
        })
        let client = makeClient(openAIConfiguration())

        do {
            _ = try await client.firstQuestion()
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(L("OpenAI API Key 无效或没填")),
                          error.localizedDescription)
        }
    }

    func testOpenAITruncatedOutputMessage() async throws {
        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "", finish: "length"))
        })
        let client = makeClient(openAIConfiguration())

        do {
            _ = try await client.firstQuestion()
            XCTFail("expected an error")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(L("输出被长度上限截断，请换一个模型。")),
                          error.localizedDescription)
        }
    }

    func testUsageIsRecordedOnlyWhenPresent() async throws {
        let logURL = temporaryLogURL()
        defer { try? FileManager.default.removeItem(at: logURL.deletingLastPathComponent()) }

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "ok",
                                                        usage: #"{"prompt_tokens":120,"completion_tokens":30,"prompt_tokens_details":{"cached_tokens":64}}"#))
        })
        _ = try await makeClient(openAIConfiguration(), logURL: logURL).firstQuestion()

        var entries = UsageLog.entries(at: logURL)
        XCTAssertEqual(entries.count, 1)
        let entry = try XCTUnwrap(entries.first)
        XCTAssertEqual(entry.provider, "openAI")
        XCTAssertEqual(entry.model, "gpt-test")
        XCTAssertEqual(entry.task, "firstQuestion")
        XCTAssertEqual(entry.promptTokens, 120)
        XCTAssertEqual(entry.cachedTokens, 64)
        XCTAssertEqual(entry.completionTokens, 30)

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "ok",
                                                        usage: #"{"prompt_tokens":10,"completion_tokens":5}"#))
        })
        _ = try await makeClient(openAIConfiguration(), logURL: logURL).firstQuestion()

        entries = UsageLog.entries(at: logURL)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries.last?.cachedTokens, 0)

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "ok"))
        })
        _ = try await makeClient(openAIConfiguration(), logURL: logURL).firstQuestion()

        XCTAssertEqual(UsageLog.entries(at: logURL).count, 2)
    }

    func testUsageLogDayTotalsSkipCorruptLines() throws {
        let logURL = temporaryLogURL()
        defer { try? FileManager.default.removeItem(at: logURL.deletingLastPathComponent()) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Australia/Sydney"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 9,
                                                                  hour: 0, minute: 5)))
        let beforeMidnight = try XCTUnwrap(calendar.date(byAdding: .minute, value: -6, to: now))

        UsageLog.append(UsageLog.entry(provider: .openAI, model: "gpt-test", task: .wordCard,
                                       promptTokens: 10, cachedTokens: 2, completionTokens: 3,
                                       now: beforeMidnight), to: logURL)
        UsageLog.append(UsageLog.entry(provider: .openAI, model: "gpt-test", task: .wordCard,
                                       promptTokens: 100, cachedTokens: 20, completionTokens: 30,
                                       now: now), to: logURL)
        UsageLog.append(UsageLog.entry(provider: .local, model: "gemma", task: .evaluate,
                                       promptTokens: 7, cachedTokens: 0, completionTokens: 1,
                                       now: now), to: logURL)
        let handle = try FileHandle(forWritingTo: logURL)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("not json\n".utf8))
        try handle.close()

        XCTAssertEqual(UsageLog.entries(at: logURL).count, 3)
        XCTAssertEqual(UsageLog.today(provider: .openAI, fileURL: logURL, calendar: calendar, now: now),
                       UsageLog.Totals(promptTokens: 100, cachedTokens: 20, completionTokens: 30))
        XCTAssertEqual(UsageLog.today(provider: .local, fileURL: logURL, calendar: calendar, now: now),
                       UsageLog.Totals(promptTokens: 7, cachedTokens: 0, completionTokens: 1))
    }

    func testConfigurationFollowsProvider() throws {
        let suiteName = "PV1Tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = AppSettings(defaults: defaults)
        settings.serverURL = "http://10.0.0.2:1234/v1"
        settings.modelID = "local-id"
        settings.openAIModelID = "gpt-5-mini"

        settings.provider = .local
        var configuration = LLMConfiguration(from: settings)
        XCTAssertEqual(configuration.provider, .local)
        XCTAssertEqual(configuration.serverURL, "http://10.0.0.2:1234/v1")
        XCTAssertEqual(configuration.modelID, "local-id")
        XCTAssertEqual(configuration.token, settings.accessToken)

        settings.provider = .openAI
        configuration = LLMConfiguration(from: settings)
        XCTAssertEqual(configuration.provider, .openAI)
        XCTAssertEqual(configuration.serverURL, "https://api.openai.com/v1")
        XCTAssertEqual(configuration.modelID, "gpt-5-mini")
        XCTAssertEqual(configuration.token, settings.openAIKey)
    }

    func testConsentIsRequiredBeforeSwitching() {
        XCTAssertEqual(ProviderSwitch.decide(current: .local, requested: .openAI, consent: false),
                       .needsConsent(.openAI))
        XCTAssertEqual(ProviderSwitch.decide(current: .local, requested: .openAI, consent: true),
                       .switchTo(.openAI))
        XCTAssertEqual(ProviderSwitch.decide(current: .openAI, requested: .local, consent: false),
                       .switchTo(.local))
    }

    func testOpenAIConnectivityMentionsModelAvailability() async throws {
        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Data(#"{"data":[{"id":"gpt-test"},{"id":"other"}]}"#.utf8))
        })
        var text = try await makeClient(openAIConfiguration()).connectivityCheck()
        XCTAssertEqual(text, L("已连接 OpenAI") + L("；模型可用"))

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Data(#"{"data":[{"id":"other"}]}"#.utf8))
        })
        text = try await makeClient(openAIConfiguration()).connectivityCheck()
        XCTAssertEqual(text, L("已连接 OpenAI") + L("；未找到该模型"))

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Data(#"{"data":[{"id":"other"}]}"#.utf8))
        })
        text = try await makeClient(openAIConfiguration(model: "")).connectivityCheck()
        XCTAssertEqual(text, L("已连接 OpenAI"))
    }

    // MARK: - TK-1 light prompts

    private static let jobMarker = "JOB-DESCRIPTION-MARKER-1234"
    private static let resumeMarker = "RESUME-NOTES-MARKER-5678"

    private static let validWordCardJSON = """
    {"ipa":"/rɪˈplɛnɪʃmənt/","syllables":["re","plen","ish","ment"],"stressIndex":2,"tip":"重音在第二音节","examples":[]}
    """

    private static let validReviewJSON = """
    {"relevance":4,"specificity":3,"structure":4,"grammar":3,"notes":"ok","suggestedAnswer":"x","nextQuestion":"","isFollowUp":false}
    """

    private func configurationWithJobSources() -> LLMConfiguration {
        LLMConfiguration(provider: .openAI,
                         serverURL: LLMConfiguration.openAIBaseURL,
                         modelID: "gpt-test",
                         token: "sk-test",
                         jobTitle: "Country Replenishment Leader",
                         jobDescription: "\(Self.jobMarker) inventory and stock accuracy",
                         resumeNotes: "\(Self.resumeMarker) led a replenishment team")
    }

    private func systemMessage() throws -> String {
        let body = try requestBody()
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        return try XCTUnwrap(messages.first?["content"] as? String)
    }

    func testEvaluateUserPromptIsEnglish() async throws {
        let metrics = SpeechMetrics(speechStartSeconds: 0.2,
                                    wordsPerMinute: 120,
                                    averagePauseSeconds: 0.3,
                                    longPauses: [LongPause(afterWord: "stock", seconds: 1.8)],
                                    lowConfidenceWords: [LowConfidenceWord(word: "supplier", confidence: 0.31, timestamp: 1)],
                                    averageConfidence: 0.7)
        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: Self.validReviewJSON))
        })
        _ = try await makeClient(configurationWithJobSources()).evaluate(question: "Tell me about your work.",
                                                                         transcript: "I led a team.",
                                                                         earlier: [InterviewExchange(question: "What did you do?",
                                                                                                     transcript: "I planned stock.",
                                                                                                     recordingFilename: nil,
                                                                                                     durationSeconds: 10,
                                                                                                     review: nil)],
                                                                         hasNext: true,
                                                                         metrics: metrics)

        let user = try userMessage()
        let strays = user.filter { character in
            guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else { return false }
            return (0x4E00...0x9FFF).contains(scalar.value)
        }
        XCTAssertTrue(strays.isEmpty, String(strays))
        XCTAssertTrue(user.contains("\"notes\": \"Brief English feedback on the 2 most important issues; quote English fragments for grammar issues. Do not judge accent.\""))
    }

    private func userMessage() throws -> String {
        let body = try requestBody()
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        return try XCTUnwrap(messages.last?["content"] as? String)
    }

    func testLightTasksUseLightSystemWithoutJobContext() async throws {
        let configuration = configurationWithJobSources()

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: Self.validWordCardJSON))
        })
        _ = try await makeClient(configuration).wordCard(word: "replenishment", context: "Stock levels matter.")
        var system = try systemMessage()
        XCTAssertEqual(system, PromptLibrary.lightSystem())
        XCTAssertFalse(system.contains(Self.jobMarker))
        XCTAssertFalse(system.contains(Self.resumeMarker))

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "Slow down on stock."))
        })
        _ = try await makeClient(configuration).pronunciationFeedback(target: "We keep enough stock.",
                                                                      transcript: "We keep enough stock.",
                                                                      mismatchedWords: [],
                                                                      metrics: nil)
        system = try systemMessage()
        XCTAssertEqual(system, PromptLibrary.lightSystem())
        XCTAssertFalse(system.contains(Self.jobMarker))
        XCTAssertFalse(system.contains(Self.resumeMarker))

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "Try the word replenishment again."))
        })
        _ = try await makeClient(configuration).wordDrillFeedback(word: "replenishment",
                                                                  card: nil,
                                                                  targetText: "replenishment",
                                                                  transcript: "replenish",
                                                                  result: .unclear,
                                                                  heardAs: "replenish",
                                                                  confidence: 0.4,
                                                                  alternatives: [],
                                                                  recentResults: [.unclear])
        system = try systemMessage()
        XCTAssertEqual(system, PromptLibrary.lightSystem())
        XCTAssertFalse(system.contains(Self.jobMarker))
        XCTAssertFalse(system.contains(Self.resumeMarker))
    }

    func testHeavyTasksKeepJobContext() async throws {
        let configuration = configurationWithJobSources()

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "Tell me about your work."))
        })
        _ = try await makeClient(configuration).firstQuestion()
        var system = try systemMessage()
        XCTAssertTrue(system.contains(Self.jobMarker))
        XCTAssertTrue(system.contains(Self.resumeMarker))

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: "I led a team."))
        })
        _ = try await makeClient(configuration).modelAnswer(question: "Tell me about your work.")
        system = try systemMessage()
        XCTAssertTrue(system.contains(Self.jobMarker))
        XCTAssertTrue(system.contains(Self.resumeMarker))

        StubURLProtocol.reset(handler: { _ in
            StubURLProtocol.Reply(body: Self.completion(content: Self.validReviewJSON))
        })
        _ = try await makeClient(configuration).evaluate(question: "Tell me about your work.",
                                                         transcript: "I led a team.",
                                                         earlier: [],
                                                         hasNext: false,
                                                         metrics: nil)
        system = try systemMessage()
        XCTAssertTrue(system.contains(Self.jobMarker))
        XCTAssertTrue(system.contains(Self.resumeMarker))
    }

    func testEvaluateSystemPromptIsByteIdenticalAcrossCalls() async throws {
        let configuration = configurationWithJobSources()
        var systems: [String] = []

        for _ in 0..<2 {
            StubURLProtocol.reset(handler: { _ in
                StubURLProtocol.Reply(body: Self.completion(content: Self.validReviewJSON))
            })
            _ = try await makeClient(configuration).evaluate(question: "Tell me about your work.",
                                                             transcript: "I led a team.",
                                                             earlier: [],
                                                             hasNext: false,
                                                             metrics: nil)
            systems.append(try systemMessage())
        }

        XCTAssertEqual(systems.count, 2)
        XCTAssertTrue(systems[0].utf8.elementsEqual(systems[1].utf8))
        XCTAssertTrue(systems[0].contains(Self.jobMarker))
    }
}
