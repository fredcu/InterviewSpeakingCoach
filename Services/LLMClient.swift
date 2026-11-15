import Foundation

enum LLMError: LocalizedError {
    case invalidServerURL
    case serverError(String)
    case emptyResponse
    case malformedResponse

    var errorDescription: String? {
        switch self {
        case .invalidServerURL: return L("请在设置中填写模型 API 地址。iPhone 需要 Mac 的局域网 IP，不能用 localhost。")
        case .serverError(let reason): return L("模型服务错误：\(reason)")
        case .emptyResponse: return L("模型返回空内容。请加载 Instruct/非 Thinking 模型后重试。")
        case .malformedResponse: return L("无法解析模型返回的内容。")
        }
    }
}

enum LLMTask: String {
    case firstQuestion
    case modelAnswer
    case evaluate
    case wordCard
    case pronunciationFeedback
    case wordDrillFeedback
}

/// Runs one request on a model that lives in the app. Installed by the app at launch so
/// `LLMClient` (also compiled by `tools/ondevice-eval`) never references the MLX layer.
typealias OnDeviceGenerator = @Sendable (_ modelID: String,
                                         _ task: LLMTask,
                                         _ system: String,
                                         _ user: String) async throws -> String

enum OnDeviceHook {
    nonisolated(unsafe) static var generator: OnDeviceGenerator?
}

struct LLMConfiguration {
    static let openAIBaseURL = "https://api.openai.com/v1"

    let provider: ModelProvider
    let serverURL: String
    let modelID: String
    let token: String
    let jobTitle: String
    let jobDescription: String
    let resumeNotes: String

    init(provider: ModelProvider = .local,
         serverURL: String,
         modelID: String,
         token: String = "",
         jobTitle: String = "",
         jobDescription: String = "",
         resumeNotes: String = "") {
        self.provider = provider
        self.serverURL = serverURL
        self.modelID = modelID
        self.token = token
        self.jobTitle = jobTitle
        self.jobDescription = jobDescription
        self.resumeNotes = resumeNotes
    }

    @MainActor init(from settings: AppSettings) {
        provider = settings.provider
        switch settings.provider {
        case .local:
            serverURL = settings.serverURL
            modelID = settings.modelID
            token = settings.accessToken
        case .openAI:
            serverURL = Self.openAIBaseURL
            modelID = settings.openAIModelID
            token = settings.openAIKey
        case .onDevice:
            // No URL and no token: the model runs in-process and never touches the network.
            serverURL = ""
            modelID = settings.onDeviceModelID
            token = ""
        }
        jobTitle = settings.jobTitle
        jobDescription = settings.jobDescription
        resumeNotes = settings.resumeNotes
    }
}

struct LLMClient {
    let configuration: LLMConfiguration
    let session: URLSession
    let usageLogURL: URL?
    /// Non-nil only for `.onDevice`; nil means the MLX layer was never wired up.
    let onDevice: OnDeviceGenerator?

    init(configuration: LLMConfiguration,
         session: URLSession = .shared,
         usageLogURL: URL? = nil,
         onDevice: OnDeviceGenerator? = OnDeviceHook.generator) {
        self.configuration = configuration
        self.session = session
        self.usageLogURL = usageLogURL
        self.onDevice = onDevice
    }

    private var baseURL: URL? {
        let text = configuration.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = URL(string: text),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil else { return nil }
        return url
    }

    func connectivityCheck() async throws -> String {
        switch configuration.provider {
        case .onDevice:
            // Never touches the network: the "connection" is the selected local model.
            let model = configuration.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !model.isEmpty else { throw LLMError.serverError(L("请先在设置里选择一个本机模型")) }
            return L("已选择 \(model)")
        case .local:
            let items = try await availableModels()
            guard let first = items.first else { throw LLMError.serverError(L("未发现已加载/可用模型")) }
            return L("已连接：\(items.count) 个模型；首选 \(first)")
        case .openAI:
            let items = try await availableModels()
            var text = L("已连接 OpenAI")
            let model = configuration.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
            if !model.isEmpty {
                text += items.contains(model) ? L("；模型可用") : L("；未找到该模型")
            }
            return text
        }
    }

    func firstQuestion() async throws -> String {
        let system = PromptLibrary.system(job: configuration)
        let user = """
        Start a realistic in-person interview now. Ask ONE natural, spoken-English opening question.
        No markdown, no answer, no preamble. Under 35 words.
        """
        return try await complete(system: system, user: user, task: .firstQuestion)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func modelAnswer(question: String) async throws -> String {
        let user = """
        Write a natural spoken-English sample answer to this interview question:
        \(question)

        Write 120–180 words, in plain text with no markdown. Use only facts explicitly present in the candidate's resume and the job description. Do not invent numbers, responsibilities, or results. Make it sound natural when spoken aloud.
        """
        return try await complete(system: PromptLibrary.system(job: configuration), user: user, task: .modelAnswer)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func pronunciationFeedback(target: String,
                               transcript: String,
                               mismatchedWords: [String],
                               metrics: SpeechMetrics?) async throws -> String {
        try await complete(system: PromptLibrary.lightSystem(),
                           user: Self.pronunciationFeedbackPrompt(target: target,
                                                                 transcript: transcript,
                                                                 mismatchedWords: mismatchedWords,
                                                                 metrics: metrics),
                           task: .pronunciationFeedback)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func wordCard(word: String, context: String?) async throws -> WordCard {
        let system = PromptLibrary.lightSystem()
        let user = Self.wordCardPrompt(word: word, context: context)
        return try await Self.wordCard(word: word) {
            try await complete(system: system, user: user, task: .wordCard)
        }
    }

    static func wordCard(word: String, request: () async throws -> String) async throws -> WordCard {
        for attempt in 0..<2 {
            do {
                return try parseWordCard(await request(), for: word)
            } catch LLMError.malformedResponse where attempt == 0 {
                continue
            } catch LLMError.emptyResponse where attempt == 0 {
                continue
            }
        }
        throw LLMError.malformedResponse
    }

    func wordDrillFeedback(word: String,
                           card: WordCard?,
                           targetText: String,
                           transcript: String,
                           result: DrillResult,
                           heardAs: String?,
                           confidence: Double?,
                           alternatives: [String],
                           recentResults: [DrillResult]) async throws -> String {
        guard result != .clear else { return "" }
        return try await complete(system: PromptLibrary.lightSystem(),
                                  user: Self.wordDrillFeedbackPrompt(word: word,
                                                                     card: card,
                                                                     targetText: targetText,
                                                                     transcript: transcript,
                                                                     result: result,
                                                                     heardAs: heardAs,
                                                                     confidence: confidence,
                                                                     alternatives: alternatives,
                                                                     recentResults: recentResults),
                                  task: .wordDrillFeedback)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func wordCardPrompt(word: String, context: String?) -> String {
        let source = context?.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextText = source.flatMap { $0.isEmpty ? nil : $0 } ?? "(empty)"
        return """
        Create one cached study card for the English word: \(word)
        Context sentence (may be empty; use only to tailor examples): \(contextText)

        Follow these rules:
        - Output only one JSON object with exactly these fields: "ipa", "syllables", "stressIndex", "tip", "pitfall", "examples".
        - "syllables" must be an array of strings, e.g. ["re","plen","ish","ment"]; "stressIndex" is an integer.
        - Give the IPA for Australian English (en-AU).
        - Split the spelling into syllables; joining the syllables must reproduce the original word exactly. stressIndex is zero-based.
        - Write tip in English for a Mandarin-speaking learner, at most 15 words, about the most useful point such as stress, final consonants, or a syllable that may be omitted.
        - Write pitfall in English, at most 10 words, for the most likely mistake; omit it when there is none.
        - Give zero to two interview-context example sentences. Each must contain the word and have 8–16 words. Do not invent personal experience, numbers, or outcomes.
        - Do not assess or comment on the user's pronunciation.
        """
    }

    static func parseWordCard(_ response: String, for word: String) throws -> WordCard {
        guard let object = PromptLibrary.extractJSONObject(response),
              let data = object.data(using: .utf8),
              let card = try? JSONDecoder().decode(WordCard.self, from: data),
              let checked = WordCard.validated(card, for: word) else {
            throw LLMError.malformedResponse
        }
        return checked
    }

    static func wordDrillFeedbackPrompt(word: String,
                                        card: WordCard?,
                                        targetText: String,
                                        transcript: String,
                                        result: DrillResult,
                                        heardAs: String?,
                                        confidence: Double?,
                                        alternatives: [String],
                                        recentResults: [DrillResult]) -> String {
        let cardText = card.map {
            "IPA: \($0.ipa); syllables: \($0.syllables.joined(separator: "·")); stressIndex: \($0.stressIndex); tip: \($0.tip); pitfall: \($0.pitfall ?? "none")"
        } ?? "none"
        let confidenceText = confidence.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? "unavailable"
        let listen = L("标准音")
        let slow = L("慢速")
        let compare = L("对比")
        let missedSuggestion = recentResults.filter { $0 == .missed }.count >= 3
            ? "Suggest listening to the \"\(listen)\" a few times and using \"\(compare)\" before recording again.\n"
            : ""
        return """
        Target word: \(word)
        Word card: \(cardText)
        Target text: \(targetText)
        Speech recognition transcript: \(transcript.isEmpty ? "(empty)" : transcript)
        Recognition result: \(result.rawValue)
        Recogniser heard: \(heardAs ?? "none")
        Confidence: \(confidenceText)
        Recogniser alternatives: \(alternatives.isEmpty ? "none" : alternatives.joined(separator: ", "))
        Last five results: \(recentResults.isEmpty ? "none" : recentResults.map(\.rawValue).joined(separator: ", "))

        Only give advice when the result is unclear or missed. Use plain English, at most 3 sentences, and quote the specific English word. Use hedged wording such as "may" or "might". Give one thing to try right now and mention that the user can use the "\(listen)", "\(slow)" and "\(compare)" buttons. Do not give a score or make a definite judgement.
        You cannot judge phonemes or accent from this text; do not score accent and do not describe what the user's accent sounds like. The recogniser not catching a word only means it did not understand it; it is not necessarily a pronunciation error.
        \(missedSuggestion)
        Output plain English text only, no Markdown.
        """
    }

    static func pronunciationFeedbackPrompt(target: String,
                                            transcript: String,
                                            mismatchedWords: [String],
                                            metrics: SpeechMetrics?) -> String {
        let confidence: (Double) -> String = {
            String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0)
        }
        let unclearWords = metrics.map {
            $0.lowConfidenceWords.isEmpty
                ? "none"
                : $0.lowConfidenceWords.map { "\($0.word) (\(confidence($0.confidence)))" }.joined(separator: ", ")
        } ?? "unavailable"
        let pauses = metrics.map {
            $0.longPauses.isEmpty
                ? "none"
                : $0.longPauses.map { "\($0.afterWord): \(confidence($0.seconds))s" }.joined(separator: ", ")
        } ?? "unavailable"
        return """
        Target sentence: \(target)
        Speech recognition transcript (from ASR, may contain recognition errors): \(transcript.isEmpty ? "(empty)" : transcript)
        Target words that did not match: \(mismatchedWords.isEmpty ? "none" : mismatchedWords.joined(separator: ", "))
        Unclear words and confidence (0 to 1): \(unclearWords)
        Speaking rate: \(metrics.map { "\($0.wordsPerMinute) WPM" } ?? "unavailable")
        Long pauses: \(pauses)

        Give short feedback in plain English, at most 3 points; quote the specific English word in each point. Point out which words may be hard to hear and give one way to say them more clearly, such as stress placement, final consonants, linking, speaking rate, or where to pause. Use hedged wording such as "may" or "might"; do not state guesses as facts. You cannot judge phonemes or accent from these text metrics; do not score accent and do not describe what the user's accent sounds like.
        If all target words matched and no word was unclear, give brief praise, then one point about rhythm or stress that is most worth attention.
        Output plain text only, no Markdown.
        """
    }

    func evaluate(question: String,
                  transcript: String,
                  earlier: [InterviewExchange],
                  hasNext: Bool,
                  metrics: SpeechMetrics?) async throws -> CoachReview {
        let user = Self.evaluatePrompt(question: question,
                                       transcript: transcript,
                                       earlier: earlier,
                                       hasNext: hasNext,
                                       metrics: metrics)
        let system = PromptLibrary.system(job: configuration)
        let raw = try await complete(system: system, user: user, task: .evaluate)
        guard let object = PromptLibrary.extractJSONObject(raw),
              let data = object.data(using: .utf8),
              var review = try? JSONDecoder().decode(CoachReview.self, from: data) else {
            throw LLMError.malformedResponse
        }
        review.misheardWords = Self.validMisheardWords(review.misheardWords, in: transcript)
        return review
    }

    static func validMisheardWords(_ words: [MisheardWord], in transcript: String) -> [MisheardWord] {
        let transcriptWords = Set(PronunciationPractice.tokens(in: transcript).map(\.normalized))
        return words.prefix(5).compactMap { item in
            let heard = item.heard.trimmingCharacters(in: .whitespacesAndNewlines)
            let intended = item.intended.trimmingCharacters(in: .whitespacesAndNewlines)
            guard transcriptWords.contains(PracticeWordList.key(for: heard)),
                  !intended.isEmpty,
                  intended.caseInsensitiveCompare(heard) != .orderedSame else { return nil }
            return MisheardWord(heard: heard, intended: intended)
        }
    }

    static func evaluatePrompt(question: String,
                               transcript: String,
                               earlier: [InterviewExchange],
                               hasNext: Bool,
                               metrics: SpeechMetrics?) -> String {
        let history = earlier.suffix(5).map {
            "Question: \($0.question)\nCandidate answer: \($0.transcript)"
        }.joined(separator: "\n---\n")
        let metricsBlock: String
        if let metrics {
            let seconds: (Double) -> String = {
                String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), $0)
            }
            let confidence: (Double) -> String = {
                String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0)
            }
            let pauses = metrics.longPauses.isEmpty
                ? "none"
                : metrics.longPauses.map { "\($0.afterWord): \(seconds($0.seconds)) seconds" }.joined(separator: ", ")
            var lines = [
                "Speech metrics:",
                "- Speech start delay: \(seconds(metrics.speechStartSeconds)) seconds",
                "- Speaking rate: \(metrics.wordsPerMinute) words per minute",
                "- Average pause: \(metrics.averagePauseSeconds.map(seconds) ?? "unavailable") seconds",
                "- Long pauses: \(pauses)"
            ]
            if metrics.averageConfidence > 0 {
                lines.append("- Average recognition confidence: \(confidence(metrics.averageConfidence))")
                lines.append("- Low-confidence words: \(metrics.lowConfidenceWords.map { "\($0.word) (\(confidence($0.confidence)))" }.joined(separator: ", "))")
            } else {
                lines.append("- Recognition confidence: unavailable")
            }
            metricsBlock = lines.joined(separator: "\n")
        } else {
            metricsBlock = "Speech metrics: unavailable."
        }
        let user = """
        Evaluate this spontaneous spoken interview answer. The transcript may contain ASR errors.
        Earlier exchange context:\n\(history)
        Current question: \(question)
        Candidate answer transcript: \(transcript)
        \(metricsBlock)
        There will be another question: \(hasNext)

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
        """
        return user
    }

    private func availableModels() async throws -> [String] {
        guard let url = baseURL?.appendingPathComponent("models") else {
            throw LLMError.invalidServerURL
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        addToken(to: &request)
        let (data, response) = try await session.data(for: request)
        try validate(response, data: data)
        return try JSONDecoder().decode(ModelSummary.self, from: data).data.map(\.id)
    }

    private func complete(system: String, user: String, task: LLMTask) async throws -> String {
        // The on-device path never builds a URL, sends no request and writes no usage line.
        if configuration.provider == .onDevice {
            return try await completeOnDevice(system: system, user: user, task: task)
        }
        guard let url = baseURL?.appendingPathComponent("chat").appendingPathComponent("completions") else {
            throw LLMError.invalidServerURL
        }
        let model = configuration.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        let selected: String
        switch configuration.provider {
        case .local:
            if model.isEmpty {
                guard let first = try await availableModels().first, !first.isEmpty else {
                    throw LLMError.serverError(L("请先在 LM Studio 加载一个聊天模型"))
                }
                selected = first
            } else {
                selected = model
            }
        case .openAI:
            guard !model.isEmpty else {
                throw LLMError.serverError(L("请填写 OpenAI 模型 ID"))
            }
            selected = model
        case .onDevice:
            // Routed to `completeOnDevice` above; on-device work never reaches the network.
            throw LLMError.serverError(L("端侧模型不走网络请求"))
        }
        let messages: [ChatMessage] = [.init(role: "system", content: system),
                                      .init(role: "user", content: user)]
        let payload: ChatCompletionRequest
        switch configuration.provider {
        case .local:
            // thinking models spend ~600+ of these on reasoning
            payload = ChatCompletionRequest(model: selected, messages: messages,
                                            temperature: 0.35, max_tokens: 3000)
        case .openAI:
            // Some OpenAI models reject temperature and max_tokens.
            payload = ChatCompletionRequest(model: selected, messages: messages,
                                            max_completion_tokens: 3000)
        case .onDevice:
            throw LLMError.serverError(L("端侧模型不走网络请求"))
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300 // 27B thinking model took ~112s for one review
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        addToken(to: &request)
        request.httpBody = try JSONEncoder().encode(payload)
        let (data, response) = try await session.data(for: request)
        try validate(response, data: data)
        let decoded = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
        let content = decoded.choices.first?.message.content ?? ""
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if configuration.provider == .openAI, trimmed.isEmpty,
           decoded.choices.first?.finish_reason == "length" {
            throw LLMError.serverError(L("输出被长度上限截断，请换一个模型。"))
        }
        guard !trimmed.isEmpty else { throw LLMError.emptyResponse }
        recordUsage(decoded.usage, model: selected, task: task)
        return content
    }

    /// One request against the selected on-device model. Failures are reported, never papered over
    /// by falling back to LM Studio or OpenAI.
    private func completeOnDevice(system: String, user: String, task: LLMTask) async throws -> String {
        let modelID = configuration.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !modelID.isEmpty else {
            throw LLMError.serverError(L("请先在设置里选择一个本机模型"))
        }
        guard let onDevice else {
            throw LLMError.serverError(L("端侧模型不可用：未接线"))
        }
        do {
            let text = try await onDevice(modelID, task, system, user)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw LLMError.emptyResponse
            }
            return text
        } catch let error as LLMError {
            // Includes the background interruption, which the caller shows unchanged.
            throw error
        } catch {
            throw LLMError.serverError(L("端侧模型不可用：\(error.localizedDescription)"))
        }
    }

    private func recordUsage(_ usage: ChatCompletionResponse.Usage?, model: String, task: LLMTask) {
        guard let usage,
              let promptTokens = usage.prompt_tokens,
              let completionTokens = usage.completion_tokens else { return }
        let entry = UsageLog.entry(provider: configuration.provider,
                                   model: model,
                                   task: task,
                                   promptTokens: promptTokens,
                                   cachedTokens: usage.prompt_tokens_details?.cached_tokens,
                                   completionTokens: completionTokens)
        UsageLog.append(entry, to: usageLogURL ?? UsageLog.defaultFileURL)
    }

    private func addToken(to request: inout URLRequest) {
        let token = configuration.token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    }

    private func validate(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            if configuration.provider == .openAI, http.statusCode == 401 {
                throw LLMError.serverError(L("OpenAI API Key 无效或没填"))
            }
            let detail = String(data: data.prefix(600), encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw LLMError.serverError("HTTP \(http.statusCode): \(detail)")
        }
    }
}

private struct ChatCompletionRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    var temperature: Double?
    var max_tokens: Int?
    var max_completion_tokens: Int?
}

private struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable { var content: String? }
        var message: Message
        var finish_reason: String?
    }

    struct Usage: Decodable {
        struct PromptTokensDetails: Decodable { var cached_tokens: Int? }
        var prompt_tokens: Int?
        var completion_tokens: Int?
        var prompt_tokens_details: PromptTokensDetails?
    }

    var choices: [Choice]
    var usage: Usage?
}

private struct ChatMessage: Encodable {
    let role: String
    let content: String
}

enum PromptLibrary {
    static let sourceTextCharacterLimit = 9000

    /// Lightweight tasks (word cards and pronunciation feedback) never need the JD or the resume.
    static func lightSystem() -> String {
        "You are a concise English pronunciation and vocabulary coach for a Mandarin-speaking learner who is preparing for job interviews in Australia."
    }

    static func system(job: LLMConfiguration) -> String {
        """
        You are a realistic, professional Australian hiring manager interviewing a candidate in English.
        Role: \(job.jobTitle)
        Job description: \(job.jobDescription.prefix(sourceTextCharacterLimit))
        Candidate verified resume notes: \(job.resumeNotes.prefix(sourceTextCharacterLimit))
        Conduct rigorous but fair face-to-face interview practice.
        Ask about ownership, impact, supply chain, inventory, replenishment, ERP UAT, and collaboration only when relevant.
        Do not assume the candidate did something without supporting facts. Never manufacture measurements or achievements.
        Ask ONE question at a time; follow up on vague or unsupported answers.
        The interview questions must be in natural professional English.
        """
    }

    static func extractJSONObject(_ text: String) -> String? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end else {
            return nil
        }
        return String(text[start...end])
    }
}
