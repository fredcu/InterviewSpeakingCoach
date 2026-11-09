import Foundation

enum DrillMode: String, Codable { case word, sentence }
enum DrillResult: String, Codable { case clear, unclear, missed }

enum DrillRules {
    static let masteryStreak = 3
    static let masteryMinDays = 2
    static let reviewAfterDays = 7
    static let maxAttempts = 30
    static let maxOrigins = 3
    static let keepRecordings = 5
}

struct WordOrigin: Codable, Equatable {
    var sentence: String
    var question: String?
    var recordingFilename: String?
    var timestamp: Double?
    var duration: Double?
    var date: Date
}

struct WordCard: Codable, Equatable {
    var ipa: String
    var syllables: [String]
    var stressIndex: Int
    var tip: String
    var pitfall: String?
    var examples: [String]

    init(ipa: String, syllables: [String], stressIndex: Int, tip: String, pitfall: String?, examples: [String]) {
        self.ipa = ipa
        self.syllables = syllables
        self.stressIndex = stressIndex
        self.tip = tip
        self.pitfall = pitfall
        self.examples = examples
    }

    private enum CodingKeys: String, CodingKey {
        case ipa, syllables, stressIndex, tip, pitfall, examples
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        ipa = try values.decode(String.self, forKey: .ipa)

        if let value = try? values.decode([String].self, forKey: .syllables) {
            syllables = value
        } else if let value = try? values.decode(String.self, forKey: .syllables) {
            let hasSeparator = value.contains { $0.isWhitespace || $0 == "·" || $0 == "-" || $0 == "/" }
            syllables = hasSeparator
                ? value.split { $0.isWhitespace || $0 == "·" || $0 == "-" || $0 == "/" }.map(String.init)
                : [value]
        } else {
            syllables = []
        }

        if let value = try? values.decode(Int.self, forKey: .stressIndex) {
            stressIndex = value
        } else if let value = try? values.decode(String.self, forKey: .stressIndex), let index = Int(value) {
            stressIndex = index
        } else {
            stressIndex = 0
        }

        tip = (try? values.decode(String.self, forKey: .tip)) ?? ""
        pitfall = try values.decodeIfPresent(String.self, forKey: .pitfall)
        if let value = try? values.decode([String].self, forKey: .examples) {
            examples = value
        } else if let value = try? values.decode(String.self, forKey: .examples) {
            examples = [value]
        } else {
            examples = []
        }
    }

    static func validated(_ card: WordCard, for word: String) -> WordCard? {
        let ipa = card.ipa.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ipa.isEmpty, ipa.count <= 60 else { return nil }

        let key = PracticeWordList.key(for: word)
        let spelling = key.filter { $0 != "-" && $0 != "'" }
        var syllables = card.syllables
        var stressIndex = card.stressIndex
        let joined = syllables.joined().lowercased().filter { $0 != "-" && $0 != "'" }
        if joined != spelling || !syllables.indices.contains(stressIndex) {
            syllables = []
            stressIndex = 0
        }

        let examples = Array(card.examples.filter { PracticeWordList.containsWord(key, in: $0) }.prefix(2))
        return WordCard(ipa: ipa,
                        syllables: syllables,
                        stressIndex: stressIndex,
                        tip: String(card.tip.prefix(160)),
                        pitfall: card.pitfall,
                        examples: examples)
    }
}

struct DrillAttempt: Codable, Equatable {
    var date: Date
    var mode: DrillMode
    var text: String
    var transcript: String? = nil
    var result: DrillResult
    var confidence: Double?
    var heardAs: String?
    var recordingFilename: String?
}

struct PracticeWord: Codable, Identifiable, Equatable {
    var key: String
    var word: String
    var addedAt: Date
    var origins: [WordOrigin]
    var interviewHitCount: Int
    var lastFlaggedAt: Date?
    var card: WordCard?
    var attempts: [DrillAttempt]

    var id: String { key }
    var streak: Int { streakAttempts.count }

    var isPassed: Bool {
        let current = streakAttempts
        guard current.count >= DrillRules.masteryStreak else { return false }
        return Set(current.map { Calendar.current.startOfDay(for: $0.date) }).count >= DrillRules.masteryMinDays
    }

    var isDue: Bool { isDue(at: Date()) }

    func isDue(at date: Date) -> Bool {
        guard isPassed, let latest = attempts.max(by: { $0.date < $1.date })?.date else { return true }
        return latest.addingTimeInterval(TimeInterval(DrillRules.reviewAfterDays * 24 * 60 * 60)) <= date
    }

    private var streakAttempts: [DrillAttempt] {
        let eligible = attempts.filter { attempt in
            guard let lastFlaggedAt else { return true }
            return attempt.date > lastFlaggedAt
        }.sorted { $0.date > $1.date }
        var result: [DrillAttempt] = []
        for attempt in eligible {
            guard attempt.result == .clear else { break }
            result.append(attempt)
        }
        return result
    }

    private enum CodingKeys: String, CodingKey {
        case key, word, addedAt, origins, interviewHitCount, lastFlaggedAt, card, attempts
    }

    init(key: String,
         word: String,
         addedAt: Date,
         origins: [WordOrigin] = [],
         interviewHitCount: Int = 0,
         lastFlaggedAt: Date? = nil,
         card: WordCard? = nil,
         attempts: [DrillAttempt] = []) {
        self.key = key
        self.word = word
        self.addedAt = addedAt
        self.origins = origins
        self.interviewHitCount = interviewHitCount
        self.lastFlaggedAt = lastFlaggedAt
        self.card = card
        self.attempts = attempts
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        key = try values.decode(String.self, forKey: .key)
        word = try values.decode(String.self, forKey: .word)
        addedAt = try values.decode(Date.self, forKey: .addedAt)
        origins = try values.decodeIfPresent([WordOrigin].self, forKey: .origins) ?? []
        interviewHitCount = try values.decodeIfPresent(Int.self, forKey: .interviewHitCount) ?? 0
        lastFlaggedAt = try values.decodeIfPresent(Date.self, forKey: .lastFlaggedAt)
        card = try values.decodeIfPresent(WordCard.self, forKey: .card)
        attempts = try values.decodeIfPresent([DrillAttempt].self, forKey: .attempts) ?? []
    }
}

enum PracticeWordSource: Equatable { case manual, interview, sentence }

enum PracticeWordError: LocalizedError {
    case invalidWord

    var errorDescription: String? {
        switch self {
        case .invalidWord: L("请输入 2–30 个英文字母，可含撇号或连字符。")
        }
    }
}

struct PracticeWordList: Codable, Equatable {
    var words: [PracticeWord] = []

    private static let functionWords: Set<String> = [
        "the", "a", "an", "of", "to", "and", "in", "on", "for", "with", "is", "are", "was", "were", "it", "that", "this", "i", "you", "we", "he", "she", "they", "at", "as", "by", "be", "or", "but", "so"
    ]

    static func key(for word: String) -> String {
        word.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)
            .lowercased()
    }

    private static func displayWord(for word: String) -> String {
        word.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters)
    }

    static func containsWord(_ word: String, in text: String) -> Bool {
        let key = key(for: word)
        return PronunciationPractice.tokens(in: text).contains { $0.normalized == key }
    }

    static func validationError(for rawWord: String) -> String? {
        let key = key(for: rawWord)
        guard (2...30).contains(key.count), key.unicodeScalars.allSatisfy({
            CharacterSet.letters.contains($0) || $0 == "'" || $0 == "-"
        }) else { return PracticeWordError.invalidWord.localizedDescription }
        return nil
    }

    static func isFunctionWord(_ word: String) -> Bool {
        functionWords.contains(key(for: word))
    }

    @discardableResult
    mutating func add(_ rawWord: String,
                      origin: WordOrigin? = nil,
                      source: PracticeWordSource = .manual,
                      now: Date = Date()) throws -> String? {
        let key = Self.key(for: rawWord)
        guard Self.validationError(for: rawWord) == nil else { throw PracticeWordError.invalidWord }
        if source != .manual && Self.isFunctionWord(key) { return nil }

        if let index = words.firstIndex(where: { $0.key == key }) {
            guard source != .manual else { return key }
            var origins = words[index].origins
            if let origin, !origins.contains(origin) { origins.insert(origin, at: 0) }
            words[index].origins = Array(origins.sorted { $0.date > $1.date }.prefix(DrillRules.maxOrigins))
            if source == .interview { words[index].interviewHitCount += 1 }
            words[index].lastFlaggedAt = now
            return key
        }

        words.append(PracticeWord(key: key,
                                  word: Self.displayWord(for: rawWord),
                                  addedAt: now,
                                  origins: origin.map { [$0] } ?? [],
                                  interviewHitCount: source == .interview ? 1 : 0,
                                  lastFlaggedAt: source == .manual ? nil : now))
        return key
    }

    @discardableResult
    mutating func setCard(_ card: WordCard, for key: String) -> Bool {
        guard let index = words.firstIndex(where: { $0.key == key }) else { return false }
        words[index].card = card
        return true
    }

    mutating func record(attempt: DrillAttempt, for key: String) -> [String] {
        guard let index = words.firstIndex(where: { $0.key == key }) else { return [] }
        words[index].attempts.insert(attempt, at: 0)
        let dropped = words[index].attempts.dropFirst(DrillRules.maxAttempts)
            .compactMap(\.recordingFilename)
        words[index].attempts = Array(words[index].attempts.prefix(DrillRules.maxAttempts))

        let recordedIndices = words[index].attempts.indices.filter { words[index].attempts[$0].recordingFilename != nil }
        let staleIndices = recordedIndices.dropFirst(DrillRules.keepRecordings)
        let filenames = staleIndices.compactMap { words[index].attempts[$0].recordingFilename }
        for staleIndex in staleIndices { words[index].attempts[staleIndex].recordingFilename = nil }
        return Array(Set(dropped + filenames)).sorted()
    }

    mutating func remove(key: String) -> [String] {
        guard let index = words.firstIndex(where: { $0.key == key }) else { return [] }
        let filenames = Array(Set(words.remove(at: index).attempts.compactMap(\.recordingFilename))).sorted()
        return filenames
    }

    func origin(for rawWord: String, in exchange: InterviewExchange) -> WordOrigin? {
        let key = Self.key(for: rawWord)
        guard let metric = exchange.metrics?.lowConfidenceWords.first(where: { Self.key(for: $0.word) == key }),
              let sentence = PronunciationPractice.splitSentences(exchange.transcript)
                .first(where: { Self.containsWord(key, in: $0) }) else { return nil }
        return WordOrigin(sentence: sentence,
                          question: exchange.question,
                          recordingFilename: exchange.recordingFilename,
                          timestamp: metric.timestamp,
                          duration: metric.duration,
                          date: exchange.askedAt)
    }

    func latestOrigin(for rawWord: String, in sessions: [InterviewSession]) -> WordOrigin? {
        sessions.flatMap(\.exchanges).compactMap { origin(for: rawWord, in: $0) }.max { $0.date < $1.date }
    }
}
