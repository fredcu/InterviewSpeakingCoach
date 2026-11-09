import Foundation
import MLXLMCommon

// MARK: - 3.10 cost variants

enum VariantKind: String, Codable, CaseIterable {
    case v1
    case v2
    case v3
    case v4

    var displayName: String {
        switch self {
        case .v1: return "V1 前缀缓存"
        case .v2: return "V2 摘要"
        case .v3: return "V3 精简输出"
        case .v4: return "V4 KV 缓存量化"
        }
    }
}

struct VariantSample: Codable {
    var fixtureID: Int
    var length: String
    var tier: String
    var output: String
    var error: String?
    var ttftSeconds: Double?
    var totalSeconds: Double
    var promptTokens: Int?
    var completionTokens: Int?
    var physFootprintBytes: UInt64
    var checks: EvaluateCheckDetail?
    var cacheRestoreSeconds: Double?
    var cacheFileBytes: Int64?
    var sharedPrefixTokens: Int?
    var prefixPrefillSeconds: Double?
    /// V1: whole prompt (shared prefix + the tokens handed to `generate`), not just the suffix.
    var fullPromptTokens: Int?
    /// V1: the remaining-token count the library reports for the prefilled call.
    var suffixTokens: Int?
    var temperatureZeroOutput: String?
    var temperatureZeroColdOutput: String?
    var temperatureZeroColdRepeatOutput: String?
    var temperatureZeroError: String?
    var matchesColdAtTemperatureZero: Bool?
    /// V1 R4: cold path run twice at temperature 0; a mismatch is ordinary nondeterminism.
    var coldRepeatMatches: Bool?
    var summaryJobDescription: String?
    var summaryResume: String?
    var summarySeconds: Double?
    var summaryJobDescriptionTokens: Int?
    var summaryResumeTokens: Int?
    var summaryHitLimit: Bool?
    var inventedSummaryNumbers: [String]?
    var trimmedPrompt: String?
    var kvBits: Int?
}

struct VariantSummary: Codable {
    var itemCount: Int
    var checkPassRate: Double?
    var meanCoreScore: Double?
    var meanAbsoluteScoreDiffVsBaseline: Double?
    var ttftMedianSeconds: Double?
    var totalMedianSeconds: Double?
    var promptTokensMedian: Double?
    var peakFootprintBytes: UInt64
    var cacheFileBytes: Int64?
    var cacheRestoreSecondsMedian: Double?
    var summarySecondsTotal: Double?
    var summaryHitLimitGroups: Int?
    var inventedSummaryNumbers: [String]
    var temperatureZeroMismatchFixtures: [Int]
    var temperatureZeroColdRepeatMismatchFixtures: [Int]
}

struct VariantReport: Codable {
    var candidate: String
    var variant: String
    var variantName: String
    var description: String
    var parameters: String
    var promptNotes: String?
    var samples: [VariantSample]
    var summary: VariantSummary?
    /// V1 only: one entry per (pair, length) group.
    var prefixGroups: [PrefixCacheGroupResult]? = nil
}

enum VariantPrompts {
    /// The summary prompt is written for this study; only facts stated in the text may survive.
    static func summary(text: String, limit: Int, label: String) -> String {
        """
        Summarise the \(label) below for an interview coach. Keep only facts stated in the text: \
        employer, role, responsibilities, systems and tools, and any numbers exactly as written. \
        Do not add numbers, achievements, or facts that are not in the text. \
        Write plain English, at most \(limit) characters.

        Text:
        \(text)
        """
    }

    static let summarySystem = "You summarise documents faithfully and never add facts."

    /// 3.10 V3: drop the three long output fields from the product prompt, keep every other sentence.
    static func trimmedEvaluatePrompt(_ product: String) -> String {
        var lines = product.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let dropped = lines.filter { line in
            line.contains("\"suggestedAnswer\"") || line.contains("\"nextQuestion\"")
                || line.contains("\"isFollowUp\"") || line.contains("There will be another question:")
                || line.contains("If there will be another question, prefer")
                || line.contains("If there is not another question, nextQuestion MUST be empty.")
        }
        lines.removeAll { line in dropped.contains(line) }
        // `notes` is now the last key in the schema object, so it must not keep a trailing comma.
        lines = lines.map { line in
            guard line.contains("\"notes\":"), line.hasSuffix("\",") else { return line }
            return String(line.dropLast())
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Runner

@MainActor
enum VariantRunner {
    static let evaluateOptions = GenerationSettings(maxTokens: EvaluateChecks.outputTokenLimit, temperature: 0.35)

    /// 3.10: the 15 cost-study items (10 longest + 5 ordinary), optionally capped for a smoke run.
    static func studyCases(_ cases: [EvaluateCase], limit: Int?) -> [EvaluateCase] {
        // Longest first so a smoke limit still exercises V4, which only runs longest items.
        let selected = EvaluatePromptBuilder.costStudyCases(cases)
            .sorted { $0.isLongest && !$1.isLongest }
        guard let limit, limit > 0 else { return selected }
        return Array(selected.prefix(limit))
    }

    static func run(kind: VariantKind,
                    backend: MLXBackend,
                    cases: [EvaluateCase],
                    baseline: [EvaluateSample],
                    workDirectory: URL) async -> [VariantReport] {
        switch kind {
        case .v1: return [await prefixCache(backend: backend, cases: cases, baseline: baseline, workDirectory: workDirectory)]
        case .v2: return [await summary(backend: backend, cases: cases, baseline: baseline)]
        case .v3: return [await trimmedOutput(backend: backend, cases: cases, baseline: baseline)]
        case .v4: return await kvQuantization(backend: backend, cases: cases, baseline: baseline)
        }
    }

    // MARK: V1 prefix cache (token level, 3.10 as revised by the reviewer)

    private static func prefixCache(backend: MLXBackend,
                                    cases: [EvaluateCase],
                                    baseline: [EvaluateSample],
                                    workDirectory: URL) async -> VariantReport {
        var samples: [VariantSample] = []
        var cacheBytes: Int64 = 0
        var groupsInfo: [PrefixCacheGroupResult] = []
        var coldPairs: [(fixtureID: Int, full: [Int32], suffix: [Int32], url: URL)] = []

        do {
            let context = try backend.context()
            for (key, groupCases) in grouped(cases) {
                let url = workDirectory.appendingPathComponent("v1-\(key).safetensors")
                var rendered: [(testCase: EvaluateCase, full: [Int32])] = []
                for testCase in groupCases {
                    let tokens = try await PrefixCache.tokens(system: testCase.systemPrompt,
                                                              user: testCase.userPrompt,
                                                              thinking: backend.thinking,
                                                              context: context)
                    rendered.append((testCase, tokens))
                }
                var prefix = PrefixCache.longestCommonPrefix(rendered.map(\.full))
                // Leave at least the final prompt token for the generation call: a group of one item
                // has its whole prompt as the common prefix, which would leave nothing to generate from.
                let shortest = rendered.map(\.full.count).min() ?? 0
                if prefix.count >= shortest {
                    prefix = Array(prefix.prefix(max(0, shortest - 1)))
                }
                guard !prefix.isEmpty else {
                    throw BackendError.unavailable("V1 组 \(key) 的 token 前缀为空")
                }

                let prefillStart = Date()
                let (cache, state) = try PrefixCache.prefill(prefix: prefix,
                                                             context: context,
                                                             settings: evaluateOptions)
                let prefillSeconds = Date().timeIntervalSince(prefillStart)
                try savePromptCache(url: url,
                                    cache: cache,
                                    metadata: ["sharedPrefixTokens": "\(prefix.count)"],
                                    state: state)
                let bytes = fileSize(url)
                cacheBytes += bytes
                groupsInfo.append(PrefixCacheGroupResult(group: key,
                                                         sharedPrefixTokens: prefix.count,
                                                         cacheFileBytes: bytes,
                                                         prefillSeconds: prefillSeconds))

                for entry in rendered {
                    let suffix = Array(entry.full.dropFirst(prefix.count))
                    do {
                        let restoreStart = Date()
                        let snapshot = try loadPromptCacheSnapshot(url: url)
                        let restoreSeconds = Date().timeIntervalSince(restoreStart)
                        let output = try await PrefixCache.run(tokens: suffix,
                                                               cache: snapshot.cache,
                                                               state: snapshot.state,
                                                               context: context,
                                                               settings: evaluateOptions)
                        var sample = makeSample(testCase: entry.testCase, output: output)
                        sample.cacheRestoreSeconds = restoreSeconds
                        sample.cacheFileBytes = bytes
                        sample.sharedPrefixTokens = prefix.count
                        sample.prefixPrefillSeconds = prefillSeconds
                        sample.fullPromptTokens = entry.full.count
                        sample.suffixTokens = output.promptTokens
                        samples.append(sample)
                    } catch {
                        samples.append(failedSample(testCase: entry.testCase, error: "\(error)"))
                    }
                    coldPairs.append((entry.testCase.item.id, entry.full, suffix, url))
                }
            }

            // Temperature 0: the cached and cold paths must read the same (5 items per 3.10).
            var coldOptions = evaluateOptions
            coldOptions.temperature = 0
            for pair in coldPairs.prefix(5) {
                guard let index = samples.firstIndex(where: { $0.fixtureID == pair.fixtureID }) else { continue }
                do {
                    let cold = try await PrefixCache.run(tokens: pair.full,
                                                         context: context,
                                                         settings: coldOptions)
                    let snapshot = try loadPromptCacheSnapshot(url: pair.url)
                    let warm = try await PrefixCache.run(tokens: pair.suffix,
                                                         cache: snapshot.cache,
                                                         state: snapshot.state,
                                                         context: context,
                                                         settings: coldOptions)
                    // R4: run the cold path a second time. Cold vs cold tells ordinary sampling
                    // nondeterminism apart from a difference the prefix cache introduces.
                    let coldAgain = try await PrefixCache.run(tokens: pair.full,
                                                              context: context,
                                                              settings: coldOptions)
                    samples[index].temperatureZeroOutput = warm.text
                    samples[index].temperatureZeroColdOutput = cold.text
                    samples[index].temperatureZeroColdRepeatOutput = coldAgain.text
                    samples[index].matchesColdAtTemperatureZero = warm.text == cold.text
                    samples[index].coldRepeatMatches = cold.text == coldAgain.text
                } catch {
                    samples[index].temperatureZeroError = "\(error)"
                }
            }
        } catch {
            for testCase in cases where !samples.contains(where: { $0.fixtureID == testCase.item.id }) {
                samples.append(failedSample(testCase: testCase, error: "V1 失败：\(error)"))
            }
        }

        var variantReport = report(kind: .v1,
                                   candidate: backend.candidateID,
                                   description: "按 token 取每组最长公共前缀，只预填充该前缀并保存缓存；每条恢复缓存后把剩余 token 交给 generate(input:cache:state:)，不注入假对话轮",
                                   promptNotes: groupsInfo.map {
                                       "\($0.group)：共享前缀 \($0.sharedPrefixTokens) token，缓存 \($0.cacheFileBytes) bytes，预填充 \(String(format: "%.2f", $0.prefillSeconds)) s"
                                   }.joined(separator: "\n"),
                                   samples: samples,
                                   baseline: baseline,
                                   cacheFileBytes: cacheBytes)
        variantReport.prefixGroups = groupsInfo
        return variantReport
    }

    // MARK: V2 summaries

    private static func summary(backend: MLXBackend,
                                cases: [EvaluateCase],
                                baseline: [EvaluateSample]) async -> VariantReport {
        var samples: [VariantSample] = []
        var invented: [String] = []
        var summarySeconds: Double = 0
        var promptNotes: [String] = []
        var hitLimitGroups = 0

        for (_, groupCases) in grouped(cases) {
            guard let first = groupCases.first else { continue }
            let version = first.isLongest ? first.pair.longest : first.pair.ordinary
            let jdPrompt = VariantPrompts.summary(text: version.jobDescription, limit: 800, label: "job description")
            let resumePrompt = VariantPrompts.summary(text: version.resumeNotes, limit: 1200, label: "resume")
            promptNotes.append(jdPrompt)
            promptNotes.append(resumePrompt)

            do {
                var jdOptions = evaluateOptions
                jdOptions.maxTokens = 600
                let jd = try await backend.generate(system: VariantPrompts.summarySystem, user: jdPrompt, options: jdOptions)
                let resume = try await backend.generate(system: VariantPrompts.summarySystem, user: resumePrompt, options: jdOptions)
                summarySeconds += jd.totalSeconds + resume.totalSeconds
                let limit = jdOptions.maxTokens
                let jdHitLimit = (jd.completionTokens ?? 0) >= limit
                let resumeHitLimit = (resume.completionTokens ?? 0) >= limit
                if jdHitLimit || resumeHitLimit { hitLimitGroups += 1 }

                let allowed = Numbers.allowed(in: first.sourceText)
                let summaryNumbers = Numbers.invented(in: jd.text + "\n" + resume.text, allowed: allowed)
                invented.append(contentsOf: summaryNumbers)

                let configuration = LLMConfiguration(provider: .local,
                                                     serverURL: "",
                                                     modelID: "",
                                                     jobTitle: first.pair.jobTitle,
                                                     jobDescription: jd.text,
                                                     resumeNotes: resume.text)
                let system = PromptLibrary.system(job: configuration)

                for testCase in groupCases {
                    do {
                        let output = try await backend.generate(system: system,
                                                               user: testCase.userPrompt,
                                                               options: evaluateOptions)
                        var sample = makeSample(testCase: testCase, output: output)
                        sample.summaryJobDescription = jd.text
                        sample.summaryResume = resume.text
                        sample.summarySeconds = jd.totalSeconds + resume.totalSeconds
                        sample.summaryJobDescriptionTokens = jd.completionTokens
                        sample.summaryResumeTokens = resume.completionTokens
                        sample.summaryHitLimit = jdHitLimit || resumeHitLimit
                        sample.inventedSummaryNumbers = summaryNumbers
                        samples.append(sample)
                    } catch {
                        samples.append(failedSample(testCase: testCase, error: "\(error)"))
                    }
                }
            } catch {
                for testCase in groupCases {
                    samples.append(failedSample(testCase: testCase, error: "摘要生成失败：\(error)"))
                }
            }
        }

        return report(kind: .v2,
                      candidate: backend.candidateID,
                      description: "JD / 简历先由同一个候选模型摘要（≤800 / ≤1200 字符），system 提示改用摘要",
                      promptNotes: promptNotes.joined(separator: "\n\n---\n\n"),
                      samples: samples,
                      baseline: baseline,
                      summarySeconds: summarySeconds,
                      summaryHitLimitGroups: hitLimitGroups,
                      inventedSummaryNumbers: Array(Set(invented)).sorted())
    }

    // MARK: V3 trimmed output

    private static func trimmedOutput(backend: MLXBackend,
                                      cases: [EvaluateCase],
                                      baseline: [EvaluateSample]) async -> VariantReport {
        var samples: [VariantSample] = []
        let productPrompt = cases.first?.userPrompt ?? ""
        let trimmed = VariantPrompts.trimmedEvaluatePrompt(productPrompt)

        for testCase in cases {
            let casePrompt = VariantPrompts.trimmedEvaluatePrompt(testCase.userPrompt)
            do {
                let output = try await backend.generate(system: testCase.systemPrompt,
                                                       user: casePrompt,
                                                       options: evaluateOptions)
                var sample = makeSample(testCase: testCase, output: output, scope: .withoutLongFields)
                sample.trimmedPrompt = casePrompt
                samples.append(sample)
            } catch {
                samples.append(failedSample(testCase: testCase, error: "\(error)"))
            }
        }

        return report(kind: .v3,
                      candidate: backend.candidateID,
                      description: "评分提示只要求 6 个分数、语法问题与点评，不要 suggestedAnswer / nextQuestion / isFollowUp",
                      promptNotes: trimmed,
                      samples: samples,
                      baseline: baseline)
    }

    // MARK: V4 KV quantization

    private static func kvQuantization(backend: MLXBackend,
                                       cases: [EvaluateCase],
                                       baseline: [EvaluateSample]) async -> [VariantReport] {
        var reports: [VariantReport] = []
        for bits in [8, 4] {
            var samples: [VariantSample] = []
            for testCase in cases where testCase.isLongest {
                var options = evaluateOptions
                options.kvBits = bits
                options.kvGroupSize = 64
                options.quantizedKVStart = 0
                do {
                    let output = try await backend.generate(system: testCase.systemPrompt,
                                                           user: testCase.userPrompt,
                                                           options: options)
                    var sample = makeSample(testCase: testCase, output: output)
                    sample.kvBits = bits
                    samples.append(sample)
                } catch {
                    samples.append(failedSample(testCase: testCase, error: "\(error)"))
                }
            }
            var variantReport = report(kind: .v4,
                                       candidate: backend.candidateID,
                                       description: "kvBits \(bits)，kvGroupSize 64，quantizedKVStart 0；只用 10 条最长",
                                       promptNotes: nil,
                                       samples: samples,
                                       baseline: baseline)
            variantReport.variant = "v4-kv\(bits)"
            reports.append(variantReport)
        }
        return reports
    }

    // MARK: Helpers

    private static func grouped(_ cases: [EvaluateCase]) -> [(String, [EvaluateCase])] {
        Dictionary(grouping: cases) { groupKey($0) }
            .map { ($0.key, $0.value.sorted { $0.item.id < $1.item.id }) }
            .sorted { $0.0 < $1.0 }
    }

    private static func groupKey(_ testCase: EvaluateCase) -> String {
        "\(testCase.pair.id)-\(testCase.item.length)"
    }

    private static func makeSample(testCase: EvaluateCase,
                                   output: GenerationOutput,
                                   scope: EvaluateCheckScope = .all) -> VariantSample {
        let text = output.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return VariantSample(fixtureID: testCase.item.id,
                             length: testCase.item.length,
                             tier: testCase.item.tier,
                             output: text,
                             error: nil,
                             ttftSeconds: output.ttftSeconds,
                             totalSeconds: output.totalSeconds,
                             promptTokens: output.promptTokens,
                             completionTokens: output.completionTokens,
                             physFootprintBytes: MemoryProbe.physFootprintBytes(),
                             checks: EvaluateChecks.evaluate(testCase, output: text,
                                                             completionTokens: output.completionTokens,
                                                             scope: scope))
    }

    private static func failedSample(testCase: EvaluateCase, error: String) -> VariantSample {
        VariantSample(fixtureID: testCase.item.id,
                      length: testCase.item.length,
                      tier: testCase.item.tier,
                      output: "",
                      error: error,
                      ttftSeconds: nil,
                      totalSeconds: 0,
                      promptTokens: nil,
                      completionTokens: nil,
                      physFootprintBytes: MemoryProbe.physFootprintBytes(),
                      checks: nil)
    }

    private static func report(kind: VariantKind,
                               candidate: String,
                               description: String,
                               promptNotes: String?,
                               samples: [VariantSample],
                               baseline: [EvaluateSample],
                               cacheFileBytes: Int64? = nil,
                               summarySeconds: Double? = nil,
                               summaryHitLimitGroups: Int? = nil,
                               inventedSummaryNumbers: [String] = []) -> VariantReport {
        let baselineSums = Dictionary(baseline.filter { $0.run == 1 }
            .compactMap { sample in sample.checks?.review?.coreScoreSum.map { (sample.fixtureID, $0) } },
            uniquingKeysWith: { first, _ in first })
        let sums = samples.compactMap { sample in sample.checks?.review?.coreScoreSum.map { (sample.fixtureID, $0) } }
        let diffs = sums.compactMap { id, sum in baselineSums[id].map { abs(Double(sum - $0)) } }
        let withChecks = samples.filter { $0.checks != nil }
        let passed = withChecks.filter { $0.checks?.pass == true }.count
        let plausible = samples.filter { $0.error == nil }
        let restoreSeconds = samples.compactMap(\.cacheRestoreSeconds)
        let mismatches = samples.filter { $0.matchesColdAtTemperatureZero == false }.map(\.fixtureID)
        let coldRepeatMismatches = samples.filter { $0.coldRepeatMatches == false }.map(\.fixtureID)
        // V1 (R5) records the whole prompt length per sample; the library only reports the suffix.
        let fullPromptTokens = samples.compactMap { $0.fullPromptTokens.map(Double.init) }
        let promptTokens = fullPromptTokens.isEmpty
            ? plausible.compactMap { $0.promptTokens.map(Double.init) }
            : fullPromptTokens

        let summary = VariantSummary(itemCount: samples.count,
                                     checkPassRate: withChecks.isEmpty ? nil : Double(passed) / Double(withChecks.count),
                                     meanCoreScore: Statistics.mean(sums.map { Double($0.1) }),
                                     meanAbsoluteScoreDiffVsBaseline: diffs.isEmpty ? nil : diffs.reduce(0, +) / Double(diffs.count),
                                     ttftMedianSeconds: Statistics.median(plausible.compactMap(\.ttftSeconds)),
                                     totalMedianSeconds: Statistics.median(plausible.map(\.totalSeconds)),
                                     promptTokensMedian: Statistics.median(promptTokens),
                                     peakFootprintBytes: samples.map(\.physFootprintBytes).max() ?? 0,
                                     cacheFileBytes: cacheFileBytes,
                                     cacheRestoreSecondsMedian: Statistics.median(restoreSeconds),
                                     summarySecondsTotal: summarySeconds,
                                     summaryHitLimitGroups: summaryHitLimitGroups,
                                     inventedSummaryNumbers: inventedSummaryNumbers,
                                     temperatureZeroMismatchFixtures: mismatches,
                                     temperatureZeroColdRepeatMismatchFixtures: coldRepeatMismatches)

        return VariantReport(candidate: candidate,
                             variant: kind.rawValue,
                             variantName: kind.displayName,
                             description: description,
                             parameters: evaluateOptions.description,
                             promptNotes: promptNotes,
                             samples: samples,
                             summary: summary)
    }

    private static func fileSize(_ url: URL) -> Int64 {
        guard let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64 else { return 0 }
        return size ?? 0
    }
}
