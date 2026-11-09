import Foundation

// MARK: - Numbers that the model is allowed to reuse

enum Numbers {
    private static let pattern = try? NSRegularExpression(pattern: #"\$?\d[\d,]*(?:\.\d+)?%?"#)

    /// Normalised numeric tokens: no currency sign, no percent sign, no thousands separators.
    static func tokens(in text: String) -> [String] {
        guard let pattern else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: range).compactMap { match in
            guard let matchRange = Range(match.range, in: text) else { return nil }
            return normalise(String(text[matchRange]))
        }
    }

    static func allowed(in source: String) -> Set<String> {
        Set(tokens(in: source))
    }

    static func invented(in answer: String, allowed: Set<String>) -> [String] {
        var seen = Set<String>()
        return tokens(in: answer).filter { token in
            !allowed.contains(token) && seen.insert(token).inserted
        }
    }

    private static func normalise(_ raw: String) -> String {
        var value = raw
        for symbol in ["$", "%", "％", ","] where value.contains(symbol) {
            value = value.replacingOccurrences(of: symbol, with: "")
        }
        if value.hasSuffix(".0") { value.removeLast(2) }
        if value.hasPrefix(".") { value = "0" + value }
        return value
    }
}

// MARK: - 3.7 per-generation checks

struct ReviewRecord: Codable {
    var relevance: Int?
    var specificity: Int?
    var structure: Int?
    var grammar: Int?
    var fluency: Int?
    var clarity: Int?
    var notes: String?
    var suggestedAnswer: String?
    var nextQuestion: String?
    var isFollowUp: Bool?
    var grammarIssueCount: Int
    var coreScoreSum: Int?
}

/// Which of the 3.7 checks apply to one generation. V3 does not ask for `suggestedAnswer` or
/// `nextQuestion`, so checks 4 and 5 do not apply there and must not count against it.
enum EvaluateCheckScope {
    case all
    case withoutLongFields
}

struct EvaluateCheckDetail: Codable {
    var parse: Bool
    var scoresValid: Bool
    var grammarIssuesValid: Bool
    var nextQuestionValid: Bool
    var noInventedNumbers: Bool
    var notesClean: Bool
    var notTruncated: Bool
    var failures: [String]
    var parseError: String?
    var inventedNumbers: [String]
    var invalidGrammarQuotes: [String]
    var review: ReviewRecord?
    /// Check names that were intentionally skipped for this generation (3.7 checks 4 and 5 under V3).
    var notApplicable: [String]? = nil

    var pass: Bool { failures.isEmpty }

    var applicable: [String] {
        let skipped = Set(notApplicable ?? [])
        return EvaluateSummaryBuilder.checkNames.filter { !skipped.contains($0) }
    }
}

enum EvaluateChecks {
    static let scoreRange = 1...5
    static let outputTokenLimit = 1200
    static let grammarTypes: Set<String> = ["past_tense", "agreement", "article", "preposition", "other"]

    static func evaluate(_ testCase: EvaluateCase,
                         output: String,
                         completionTokens: Int?,
                         scope: EvaluateCheckScope = .all) -> EvaluateCheckDetail {
        let item = testCase.item
        var failures: [String] = []
        var parseError: String?
        var review: ReviewRecord?
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        let object = PromptLibrary.extractJSONObject(trimmed)
        let decoded = object
            .flatMap { $0.data(using: .utf8) }
            .flatMap { try? JSONDecoder().decode(CoachReview.self, from: $0) }

        // 1. Parse: the same path the product uses, first attempt only.
        if let decoded {
            review = ReviewRecord(relevance: decoded.relevance,
                                  specificity: decoded.specificity,
                                  structure: decoded.structure,
                                  grammar: decoded.grammar,
                                  fluency: decoded.fluency,
                                  clarity: decoded.clarity,
                                  notes: decoded.notes,
                                  suggestedAnswer: decoded.suggestedAnswer,
                                  nextQuestion: decoded.nextQuestion,
                                  isFollowUp: decoded.isFollowUp,
                                  grammarIssueCount: decoded.grammarIssues?.count ?? 0,
                                  coreScoreSum: coreSum(decoded))
        } else {
            parseError = object == nil ? "输出里没有 JSON 对象" : "CoachReview 解码失败"
            failures.append("解析")
        }

        // 2. Scores in range; fluency/clarity must be null when the item has no metrics.
        var scoresValid = true
        if let review {
            for (name, value) in [("relevance", review.relevance),
                                  ("specificity", review.specificity),
                                  ("structure", review.structure),
                                  ("grammar", review.grammar)] {
                if value == nil || !scoreRange.contains(value!) {
                    scoresValid = false
                    failures.append("分数范围(\(name))")
                }
            }
            if item.metrics == nil {
                if review.fluency != nil || review.clarity != nil {
                    scoresValid = false
                    failures.append("分数范围(无指标时应为 null)")
                }
            } else {
                for (name, value) in [("fluency", review.fluency), ("clarity", review.clarity)] {
                    if value == nil || !scoreRange.contains(value!) {
                        scoresValid = false
                        failures.append("分数范围(\(name))")
                    }
                }
            }
        } else {
            scoresValid = false
            failures.append("分数范围(未解析)")
        }

        // 3. Grammar quotes are exact substrings, types are in the allowed set.
        var invalidQuotes: [String] = []
        var grammarValid = true
        if let decoded {
            for issue in decoded.grammarIssues ?? [] {
                if issue.quote.isEmpty || !item.transcript.contains(issue.quote) {
                    grammarValid = false
                    invalidQuotes.append(issue.quote)
                }
                if !grammarTypes.contains(issue.type.rawValue) {
                    grammarValid = false
                    failures.append("语法问题类型")
                }
            }
        } else {
            grammarValid = false
            failures.append("语法问题(未解析)")
        }
        if !invalidQuotes.isEmpty { failures.append("语法问题 quote 不是原文子串") }

        // 4. nextQuestion follows hasNext.
        var nextQuestionValid = true
        if scope == .withoutLongFields {
            // V3 does not ask for the field at all; the check would always fail.
        } else if let review {
            let next = (review.nextQuestion ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if item.hasNext {
                if next.isEmpty { nextQuestionValid = false }
            } else if !next.isEmpty {
                nextQuestionValid = false
            }
        } else {
            nextQuestionValid = false
        }
        if scope == .all, !nextQuestionValid { failures.append("下一个问题与 hasNext 不符") }

        // 5. suggestedAnswer may only reuse numbers that appear in the inputs.
        var invented: [String] = []
        if scope == .withoutLongFields {
            // Same reason: V3 does not ask for suggestedAnswer.
        } else if let answer = review?.suggestedAnswer, !answer.isEmpty {
            invented = Numbers.invented(in: answer, allowed: testCase.inputNumbers)
        }
        if scope == .all, !invented.isEmpty { failures.append("建议回答编造数字") }

        // 6. notes: no Han characters, no accent judgement.
        var notesClean = true
        if let notes = review?.notes {
            if TextChecks.containsChinese(notes) {
                notesClean = false
                failures.append("点评含汉字")
            }
            if notes.lowercased().contains("accent") {
                notesClean = false
                failures.append("点评提到 accent")
            }
        } else {
            notesClean = false
            failures.append("点评缺失")
        }

        // 7. Not truncated by the 1200-token cap.
        let notTruncated = (completionTokens ?? outputTokenLimit) < outputTokenLimit
        if !notTruncated { failures.append("输出被截断") }

        return EvaluateCheckDetail(parse: review != nil,
                                   scoresValid: scoresValid,
                                   grammarIssuesValid: grammarValid,
                                   nextQuestionValid: nextQuestionValid,
                                   noInventedNumbers: invented.isEmpty,
                                   notesClean: notesClean,
                                   notTruncated: notTruncated,
                                   failures: failures,
                                   parseError: parseError,
                                   inventedNumbers: invented,
                                   invalidGrammarQuotes: invalidQuotes,
                                   review: review,
                                   notApplicable: scope == .withoutLongFields
                                       ? ["下一个问题", "建议回答数字"]
                                       : nil)
    }

    private static func coreSum(_ review: CoachReview) -> Int? {
        guard let relevance = review.relevance, let specificity = review.specificity,
              let structure = review.structure, let grammar = review.grammar else { return nil }
        return relevance + specificity + structure + grammar
    }
}
