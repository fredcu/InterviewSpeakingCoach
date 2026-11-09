import Foundation

// MARK: - fixtures/evaluate.json

struct EvaluateFixtures: Codable {
    var pairs: [SourcePair]
    var items: [EvaluateItem]
}

struct SourcePair: Codable {
    struct Version: Codable {
        var jobDescription: String
        var resumeNotes: String
    }

    var id: String
    var company: String
    var jobTitle: String
    var ordinary: Version
    var longest: Version
}

struct EvaluateItem: Codable, Identifiable {
    struct Turn: Codable {
        var question: String
        var transcript: String
    }

    struct MetricsFixture: Codable {
        struct LowConfidence: Codable {
            var word: String
            var confidence: Double
        }

        struct Pause: Codable {
            var afterWord: String
            var seconds: Double
        }

        var speechStartSeconds: Double
        var wordsPerMinute: Int
        var averagePauseSeconds: Double?
        var longPauses: [Pause]
        var lowConfidenceWords: [LowConfidence]
        var averageConfidence: Double
    }

    var id: Int
    var pair: String
    /// "ordinary" or "longest".
    var length: String
    /// strong / mid / weak, fixed when the fixture was written.
    var tier: String
    var question: String
    var transcript: String
    var earlier: [Turn]
    var metrics: MetricsFixture?
    var hasNext: Bool
    /// The 15 items 3.10 runs its variants on (10 longest + 5 ordinary).
    var costStudy: Bool?
}

enum EvaluateFixtureLoader {
    static func load() throws -> EvaluateFixtures {
        guard let url = Bundle.main.url(forResource: "evaluate", withExtension: "json") else {
            throw FixtureLoader.FixtureError.missing("evaluate")
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(EvaluateFixtures.self, from: data)
    }
}

// MARK: - Cases built from the product prompt

struct EvaluateCase: Identifiable {
    var id: String { "evaluate-\(item.id)" }
    var item: EvaluateItem
    var pair: SourcePair
    var sourceText: String
    var systemPrompt: String
    var userPrompt: String

    var isLongest: Bool { item.length == "longest" }

    /// Numbers the model may reuse: JD, resume, the current question, and the answer plus the
    /// earlier questions and answers (3.7 check 5: the history includes the questions).
    var inputNumbers: Set<String> {
        var text = sourceText + "\n" + item.question + "\n" + item.transcript
        for turn in item.earlier { text += "\n" + turn.question + "\n" + turn.transcript }
        return Numbers.allowed(in: text)
    }
}

enum EvaluatePromptBuilder {
    static func metrics(_ fixture: EvaluateItem.MetricsFixture?) -> SpeechMetrics? {
        guard let fixture else { return nil }
        return SpeechMetrics(speechStartSeconds: fixture.speechStartSeconds,
                             wordsPerMinute: fixture.wordsPerMinute,
                             averagePauseSeconds: fixture.averagePauseSeconds,
                             longPauses: fixture.longPauses.map {
                                 LongPause(afterWord: $0.afterWord, seconds: $0.seconds)
                             },
                             lowConfidenceWords: fixture.lowConfidenceWords.map {
                                 LowConfidenceWord(word: $0.word,
                                                   confidence: $0.confidence,
                                                   timestamp: 0,
                                                   duration: 0.3)
                             },
                             averageConfidence: fixture.averageConfidence)
    }

    static func history(_ item: EvaluateItem) -> [InterviewExchange] {
        item.earlier.map { turn in
            InterviewExchange(question: turn.question, transcript: turn.transcript, durationSeconds: 0)
        }
    }

    static func systemPrompt(pair: SourcePair, length: String) -> String {
        let version = length == "longest" ? pair.longest : pair.ordinary
        let configuration = LLMConfiguration(provider: .local,
                                             serverURL: "",
                                             modelID: "",
                                             jobTitle: pair.jobTitle,
                                             jobDescription: version.jobDescription,
                                             resumeNotes: version.resumeNotes)
        return PromptLibrary.system(job: configuration)
    }

    static func cases() throws -> [EvaluateCase] {
        let fixtures = try EvaluateFixtureLoader.load()
        return try fixtures.items.map { item in
            guard let pair = fixtures.pairs.first(where: { $0.id == item.pair }) else {
                throw EvaluateError.missingPair(item.pair)
            }
            let version = item.length == "longest" ? pair.longest : pair.ordinary
            return EvaluateCase(item: item,
                                pair: pair,
                                sourceText: version.jobDescription + "\n" + version.resumeNotes,
                                systemPrompt: systemPrompt(pair: pair, length: item.length),
                                userPrompt: LLMClient.evaluatePrompt(question: item.question,
                                                                     transcript: item.transcript,
                                                                     earlier: history(item),
                                                                     hasNext: item.hasNext,
                                                                     metrics: metrics(item.metrics)))
        }
    }

    /// The 15 items 3.10 uses: the ordinary items flagged `costStudy` plus every longest item.
    static func costStudyCases(_ cases: [EvaluateCase]) -> [EvaluateCase] {
        cases.filter { $0.item.costStudy == true || $0.isLongest }
    }
}

enum EvaluateError: LocalizedError {
    case missingPair(String)

    var errorDescription: String? {
        switch self {
        case .missingPair(let id): return "fixtures 里没有配对 \(id)"
        }
    }
}
