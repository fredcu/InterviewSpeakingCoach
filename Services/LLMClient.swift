import Foundation

enum LLMError: LocalizedError {
    case invalidServerURL
    case serverError(String)
    case emptyResponse
    case malformedResponse

    var errorDescription: String? {
        switch self {
        case .invalidServerURL: return "请在设置中填写模型 API 地址。iPhone 需要 Mac 的局域网 IP，不能用 localhost。"
        case .serverError(let reason): return "模型服务错误：\(reason)"
        case .emptyResponse: return "模型返回空内容。请加载 Instruct/非 Thinking 模型后重试。"
        case .malformedResponse: return "无法解析模型返回的内容。"
        }
    }
}

struct LLMConfiguration {
    let serverURL: String
    let modelID: String
    let token: String
    let jobTitle: String
    let jobDescription: String
    let resumeNotes: String

    @MainActor init(from settings: AppSettings) {
        serverURL = settings.serverURL
        modelID = settings.modelID
        token = settings.accessToken
        jobTitle = settings.jobTitle
        jobDescription = settings.jobDescription
        resumeNotes = settings.resumeNotes
    }
}

struct LLMClient {
    let configuration: LLMConfiguration

    private var baseURL: URL? {
        let text = configuration.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = URL(string: text),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil else { return nil }
        return url
    }

    func connectivityCheck() async throws -> String {
        let items = try await availableModels()
        guard let first = items.first else { throw LLMError.serverError("未发现已加载/可用模型") }
        return "已连接：\(items.count) 个模型；首选 \(first)"
    }

    func firstQuestion() async throws -> String {
        let system = PromptLibrary.system(job: configuration)
        let user = """
        Start a realistic in-person interview now. Ask ONE natural, spoken-English opening question.
        No markdown, no answer, no preamble. Under 35 words.
        """
        return try await complete(system: system, user: user)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func modelAnswer(question: String) async throws -> String {
        let user = """
        Write a natural spoken-English sample answer to this interview question:
        \(question)

        Write 120–180 words, in plain text with no markdown. Use only facts explicitly present in the candidate's resume and the job description. Do not invent numbers, responsibilities, or results. Make it sound natural when spoken aloud.
        """
        return try await complete(system: PromptLibrary.system(job: configuration), user: user)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func pronunciationFeedback(target: String,
                               transcript: String,
                               mismatchedWords: [String],
                               metrics: SpeechMetrics?) async throws -> String {
        try await complete(system: PromptLibrary.system(job: configuration),
                           user: Self.pronunciationFeedbackPrompt(target: target,
                                                                 transcript: transcript,
                                                                 mismatchedWords: mismatchedWords,
                                                                 metrics: metrics))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func wordCard(word: String, context: String?) async throws -> WordCard {
        let system = PromptLibrary.system(job: configuration)
        let user = Self.wordCardPrompt(word: word, context: context)
        return try await Self.wordCard(word: word) {
            try await complete(system: system, user: user)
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
        return try await complete(system: PromptLibrary.system(job: configuration),
                                  user: Self.wordDrillFeedbackPrompt(word: word,
                                                                     card: card,
                                                                     targetText: targetText,
                                                                     transcript: transcript,
                                                                     result: result,
                                                                     heardAs: heardAs,
                                                                     confidence: confidence,
                                                                     alternatives: alternatives,
                                                                     recentResults: recentResults))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func wordCardPrompt(word: String, context: String?) -> String {
        let source = context?.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextText = source.flatMap { $0.isEmpty ? nil : $0 } ?? "（空）"
        return """
        Create one cached study card for the English word: \(word)
        Context sentence (may be empty; use only to tailor examples): \(contextText)

        Follow these rules:
        - Output only one JSON object with exactly these fields: "ipa", "syllables", "stressIndex", "tip", "pitfall", "examples".
        - "syllables" must be an array of strings, e.g. ["re","plen","ish","ment"]; "stressIndex" is an integer.
        - Give the IPA for Australian English (en-AU).
        - Split the spelling into syllables; joining the syllables must reproduce the original word exactly. stressIndex is zero-based.
        - Write tip in Chinese for a Mandarin-speaking learner, at most 40 Chinese characters, about the most useful point such as stress, final consonants, or a syllable that may be omitted.
        - Write pitfall in Chinese, at most 25 Chinese characters, for the most likely mistake; omit it when there is none.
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
            "IPA: \($0.ipa); syllables: \($0.syllables.joined(separator: "·")); stressIndex: \($0.stressIndex); tip: \($0.tip); pitfall: \($0.pitfall ?? "无")"
        } ?? "无"
        let confidenceText = confidence.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? "不可用"
        let missedSuggestion = recentResults.filter { $0 == .missed }.count >= 3
            ? "建议先听几遍标准音和对比，再录。\n"
            : ""
        return """
        目标词：\(word)
        词卡：\(cardText)
        目标文本：\(targetText)
        语音识别转写：\(transcript.isEmpty ? "（空）" : transcript)
        识别结果：\(result.rawValue)
        识别器听成：\(heardAs ?? "无")
        置信度：\(confidenceText)
        识别器备选：\(alternatives.isEmpty ? "无" : alternatives.joined(separator: ", "))
        最近五次结果：\(recentResults.isEmpty ? "无" : recentResults.map(\.rawValue).joined(separator: ", "))

        只在 unclear 或 missed 时提供建议。用中文纯文本，最多 3 句，必须引用具体英文词。措辞用“可能”。给一条可马上尝试的做法，并提示可以使用「标准音」「慢速」「对比」。不要给分数或作出确定判断。
        你不能根据这些文字信息判断音素或口音；不要给口音打分，也不要描述用户的口音像什么。识别器没认出来只说明它没听懂，不一定是发音错误。
        \(missedSuggestion)
        只输出中文纯文本，不用 Markdown。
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
                ? "无"
                : $0.lowConfidenceWords.map { "\($0.word) (\(confidence($0.confidence)))" }.joined(separator: ", ")
        } ?? "不可用"
        let pauses = metrics.map {
            $0.longPauses.isEmpty
                ? "无"
                : $0.longPauses.map { "\($0.afterWord): \(confidence($0.seconds)) 秒" }.joined(separator: ", ")
        } ?? "不可用"
        return """
        目标句：\(target)
        语音识别转写（来自 ASR，可能包含识别错误）：\(transcript.isEmpty ? "（空）" : transcript)
        没对上的目标词：\(mismatchedWords.isEmpty ? "无" : mismatchedWords.joined(separator: ", "))
        识别不清的词及置信度（0 到 1）：\(unclearWords)
        语速：\(metrics.map { "\($0.wordsPerMinute) WPM" } ?? "不可用")
        长停顿：\(pauses)

        请用简短中文反馈，最多 3 条；每条都引用具体的英文词。重点指出哪些词可能不容易被听清，并给出说得更清楚的做法，例如重音位置、词尾辅音、连读、语速或停顿位置。措辞使用“可能”，不要把推测说成确定结论。你不能根据这些文字指标判断音素或口音；不要给口音打分，也不要描述用户的口音像什么。
        如果所有目标词都对上，且没有识别不清的词，请简短肯定，再给一条最值得注意的节奏或重音建议。
        只输出纯文本，不要 Markdown。
        """
    }

    func evaluate(question: String,
                  transcript: String,
                  earlier: [InterviewExchange],
                  hasNext: Bool,
                  metrics: SpeechMetrics?) async throws -> CoachReview {
        let history = earlier.suffix(5).map {
            "Question: \($0.question)\nCandidate answer: \($0.transcript)"
        }.joined(separator: "\n---\n")
        let system = PromptLibrary.system(job: configuration)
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
          "notes": "简短中文反馈，指出最重要的2个问题；如有语法问题引用英文片段。不要对口音进行判断。",
          "suggestedAnswer": "A concise, natural English improvement that stays strictly within the candidate's stated facts and does NOT invent metrics, responsibilities, or results.",
          "nextQuestion": "An English follow-up that probes the candidate's last answer, or a new relevant question. Empty string if no next question.",
          "isFollowUp": true
        }
        Relevance, specificity, structure, and grammar scores (1-5) assess only the TRANSCRIPT.
        Fluency is a 1-5 score based on available speech timing metrics; return null if those metrics are unavailable.
        Clarity is a 1-5 score based only on recognition confidence and means how easy the words were to recognize. It is not phoneme or accent scoring. Return null if confidence data is unavailable or all confidence values are zero.
        Each grammarIssues quote MUST be an exact original substring of the candidate answer transcript. Return an empty array when there are no grammar issues. Types must be past_tense, agreement, article, preposition, or other.
        Never score phoneme pronunciation or accent from text. If the transcript is incomplete, note uncertainty.
        If there will be another question, prefer a short probing follow-up if the answer allows it.
        If there is not another question, nextQuestion MUST be empty.
        JSON only, no markdown or reasoning tags.
        """
        let raw = try await complete(system: system, user: user)
        guard let object = PromptLibrary.extractJSONObject(raw),
              let data = object.data(using: .utf8),
              let review = try? JSONDecoder().decode(CoachReview.self, from: data) else {
            throw LLMError.malformedResponse
        }
        return review
    }

    private func availableModels() async throws -> [String] {
        guard let url = baseURL?.appendingPathComponent("models") else {
            throw LLMError.invalidServerURL
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        addToken(to: &request)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
        return try JSONDecoder().decode(ModelSummary.self, from: data).data.map(\.id)
    }

    private func complete(system: String, user: String) async throws -> String {
        guard let url = baseURL?.appendingPathComponent("chat").appendingPathComponent("completions") else {
            throw LLMError.invalidServerURL
        }
        let model = configuration.modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        let selected: String?
        if model.isEmpty {
            selected = try await availableModels().first
        } else {
            selected = model
        }
        guard let selected, !selected.isEmpty else {
            throw LLMError.serverError("请先在 LM Studio 加载一个聊天模型")
        }
        let payload = ChatCompletionRequest(model: selected,
                                            messages: [.init(role: "system", content: system),
                                                       .init(role: "user", content: user)],
                                            temperature: 0.35,
                                            max_tokens: 3000) // thinking models spend ~600+ of these on reasoning
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 300 // 27B thinking model took ~112s for one review
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        addToken(to: &request)
        request.httpBody = try JSONEncoder().encode(payload)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
        let decoded = try JSONDecoder().decode(CompletionResult.self, from: data)
        guard let content = decoded.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LLMError.emptyResponse
        }
        return content
    }

    private func addToken(to request: inout URLRequest) {
        let token = configuration.token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    }

    private func validate(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let detail = String(data: data.prefix(600), encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw LLMError.serverError("HTTP \(http.statusCode): \(detail)")
        }
    }
}

private struct ChatCompletionRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double
    let max_tokens: Int
}

private struct ChatMessage: Encodable {
    let role: String
    let content: String
}

enum PromptLibrary {
    static let sourceTextCharacterLimit = 9000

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
