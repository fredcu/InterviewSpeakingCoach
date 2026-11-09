import Foundation

struct WordCardFixture: Codable, Identifiable {
    var id: Int
    var word: String
    var context: String?
}

struct PronunciationFixture: Codable, Identifiable {
    struct LowConfidence: Codable {
        var word: String
        var confidence: Double
    }

    struct Pause: Codable {
        var afterWord: String
        var seconds: Double
    }

    var id: Int
    var target: String
    var transcript: String
    var mismatchedWords: [String]
    var lowConfidenceWords: [LowConfidence]
    var wordsPerMinute: Int
    var longPauses: [Pause]
    var averageConfidence: Double
}

struct WordDrillFixture: Codable, Identifiable {
    struct Card: Codable {
        var ipa: String
        var syllables: [String]
        var stressIndex: Int
        var tip: String
        var pitfall: String?
        var examples: [String]
    }

    var id: Int
    var word: String
    var card: Card?
    var targetText: String
    var transcript: String
    var result: String
    var heardAs: String?
    var confidence: Double?
    var alternatives: [String]
    var recentResults: [String]
}

enum FixtureLoader {
    static func wordCards() throws -> [WordCardFixture] {
        try load("word-card")
    }

    static func pronunciation() throws -> [PronunciationFixture] {
        try load("pronunciation-feedback")
    }

    static func wordDrills() throws -> [WordDrillFixture] {
        try load("word-drill-feedback")
    }

    private static func load<T: Decodable>(_ name: String) throws -> T {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json") else {
            throw FixtureError.missing(name)
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(T.self, from: data)
    }

    enum FixtureError: LocalizedError {
        case missing(String)

        var errorDescription: String? {
            switch self {
            case .missing(let name): return "fixture \(name).json 未打包"
            }
        }
    }
}
