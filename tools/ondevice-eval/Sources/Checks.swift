import Foundation

struct CheckResult: Codable {
    var pass: Bool
    /// Names of the individual checks that failed.
    var failures: [String]
}

struct WordCardCheck: Codable {
    var parsePassed: Bool
    var clean: Bool
    var error: String?
}

enum TextChecks {
    private static let markdownSymbols = ["#", "*", "`"]

    static func evaluate(output: String, task: EvalTask, inputWords: [String]) -> CheckResult {
        var failures: [String] = []
        let text = output.trimmingCharacters(in: .whitespacesAndNewlines)

        if containsChinese(text) { failures.append("含汉字") }

        let count = task == .pronunciationFeedback ? itemCount(text) : sentenceCount(text)
        if count > 3 { failures.append("不超过3句") }

        if !citesInputWord(text, words: inputWords) { failures.append("引用输入英文词") }

        if markdownSymbols.contains(where: { text.contains($0) }) { failures.append("无Markdown符号") }

        if mentionsScore(text) { failures.append("无分数或百分比") }
        if mentionsAccent(text) { failures.append("无口音判断") }

        return CheckResult(pass: failures.isEmpty, failures: failures)
    }

    static func containsChinese(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }

    static func sentenceCount(_ text: String) -> Int {
        let terminators: Set<Character> = ["。", "！", "？", ".", "!", "?", "\n"]
        var count = 0
        var inSentence = false
        for character in text {
            if terminators.contains(character) {
                if inSentence { count += 1 }
                inSentence = false
            } else if !character.isWhitespace {
                inSentence = true
            }
        }
        if inSentence { count += 1 }
        return count
    }

    /// Pronunciation feedback is supposed to come back as at most three items, one per line.
    static func itemCount(_ text: String) -> Int {
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.count > 1 ? lines.count : sentenceCount(text)
    }

    static func citesInputWord(_ text: String, words: [String]) -> Bool {
        let lower = text.lowercased()
        for word in words where word.count > 1 {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)) != nil {
                return true
            }
        }
        return false
    }

    static func mentionsScore(_ text: String) -> Bool {
        let patterns = ["[0-9]+\\s*分", "[0-9]+\\s*[%％]", "[0-9]+\\s*/\\s*[0-9]+", "分数", "百分比"]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil {
                return true
            }
        }
        return false
    }

    /// 3.2: the accent check looks at `accent` only, because the prompts are English now.
    static func mentionsAccent(_ text: String) -> Bool {
        text.lowercased().contains("accent")
    }
}

enum WordCardChecks {
    static func evaluate(output: String, word: String) -> WordCardCheck {
        do {
            let card = try LLMClient.parseWordCard(output, for: word)
            return WordCardCheck(parsePassed: true,
                                 clean: !card.syllables.isEmpty && !card.examples.isEmpty,
                                 error: nil)
        } catch {
            return WordCardCheck(parsePassed: false, clean: false, error: "\(error)")
        }
    }
}
