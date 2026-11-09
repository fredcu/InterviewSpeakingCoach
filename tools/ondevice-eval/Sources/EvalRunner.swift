import Combine
import Foundation

@MainActor
final class EvalRunner: ObservableObject {
    struct Options {
        var modelsDirectory: URL
        var outputDirectory: URL
        var candidateIDs: [String]?
        /// `--tasks`: which tasks to run. Defaults to every task.
        var tasks: [EvalTask] = EvalTask.allCases
        /// `--limit`: caps the cases per task (smoke runs).
        var itemLimit: Int?
        /// `--evaluate-ids`: runs only these fixture ids of the `evaluate` task (smoke runs).
        var evaluateIDs: [Int]?
        /// `--runs`: repetitions for `evaluate` (3.6 asks for two).
        var evaluateRuns: Int = 2
        /// `--variants`: 3.10 cost variants to run.
        var variants: [VariantKind] = []
        /// `--variant-limit`: caps the 15 cost-study items (smoke runs).
        var variantLimit: Int?
        /// `--pipeline`: download, test, delete per 3.2 instead of using local directories only.
        var pipeline: Bool = false
        var source: ModelSource = HFModelSource()
        var requiredFreeGigabytes: Double = 15
        /// Extra machine-readable run summary (stage decisions, ranking, downloads).
        var summaryFile: URL?
    }

    @Published private(set) var isRunning = false
    @Published private(set) var status = "未运行"
    @Published private(set) var rows: [String] = []

    private let temperatureNote = "temperature 0.35"

    func run(options: Options) async {
        guard !isRunning else { return }
        isRunning = true
        rows = []
        defer { isRunning = false }

        let candidates = Candidate.all.filter { candidate in
            guard let ids = options.candidateIDs else { return true }
            return ids.contains(candidate.id)
        }
        guard !candidates.isEmpty else {
            status = "没有匹配的候选"
            return
        }

        do {
            let lightCases = try PromptBuilder.allCases()
            let evaluateCases = try EvaluatePromptBuilder.cases()
            guard !evaluateCases.isEmpty else {
                status = "失败：fixtures/evaluate.json 里没有条目"
                return
            }
            if options.pipeline {
                await runPipeline(candidates: candidates,
                                  lightCases: lightCases,
                                  evaluateCases: evaluateCases,
                                  options: options)
            } else {
                for candidate in candidates {
                    await runLocal(candidate: candidate,
                                   lightCases: lightCases,
                                   evaluateCases: evaluateCases,
                                   options: options)
                }
            }
            status = "完成：\(candidates.count) 个候选"
        } catch {
            status = "失败：\(error.localizedDescription)"
        }
    }

    // MARK: - One candidate from a local directory

    @discardableResult
    private func runLocal(candidate: Candidate,
                          lightCases: [PromptCase],
                          evaluateCases: [EvaluateCase],
                          options: Options,
                          downloadInProgress: (() async -> Bool)? = nil) async -> CandidateRun {
        var result = CandidateRun(candidate: candidate)
        report("=== \(candidate.displayName) (\(candidate.id)) · \(temperatureNote)")

        switch candidate.kind {
        case .mlx:
            guard let directoryName = candidate.directoryName else { break }
            let directory = options.modelsDirectory.appendingPathComponent(directoryName, isDirectory: true)
            guard FileManager.default.fileExists(atPath: directory.path) else {
                result.loadError = "模型目录不存在：\(directory.path)"
                writeFailure(candidate: candidate, error: result.loadError!, options: options)
                return result
            }
            let backend = MLXBackend(directory: directory, candidateID: candidate.id)
            do {
                result.coldLoadSeconds = try await backend.load()
                report("冷启动加载：\(String(format: "%.2f", result.coldLoadSeconds ?? 0)) s；think \(backend.thinking.rawValue)"
                       + "；峰值内存 \(MemoryProbe.physFootprintBytes() / 1_048_576) MB")
            } catch {
                result.loadError = "加载失败：\(error)"
                writeFailure(candidate: candidate, error: result.loadError!, options: options)
                return result
            }

            if options.tasks.contains(where: { $0.isLight }) {
                result.lightRuns = await lightRuns(backend: backend,
                                                   candidate: candidate,
                                                   cases: lightCases,
                                                   coldLoad: result.coldLoadSeconds,
                                                   options: options)
            }

            if options.tasks.contains(.evaluate) {
                result.evaluateRun = await evaluateRun(backend: backend,
                                                       candidate: candidate,
                                                       cases: selectedEvaluateCases(evaluateCases, options: options),
                                                       coldLoad: result.coldLoadSeconds,
                                                       options: options,
                                                       downloadInProgress: downloadInProgress)
            }

            if !options.variants.isEmpty {
                let study = VariantRunner.studyCases(evaluateCases, limit: options.variantLimit)
                result.variantReports = await variantReports(backend: backend,
                                                            candidate: candidate,
                                                            cases: study,
                                                            baseline: result.evaluateRun?.samples ?? [],
                                                            options: options)
            }
            backend.unload()
        case .appleFoundationModels, .lmStudio:
            result.loadError = "本批 13 个候选都是 MLX；\(candidate.kind.rawValue) 不在范围内"
            writeFailure(candidate: candidate, error: result.loadError!, options: options)
        }
        return result
    }

    // MARK: - Stage A

    private func lightRuns(backend: MLXBackend,
                           candidate: Candidate,
                           cases: [PromptCase],
                           coldLoad: Double?,
                           options: Options) async -> [TaskRun] {
        var runs: [TaskRun] = []
        for task in EvalTask.lightTasks where options.tasks.contains(task) {
            let taskCases = limited(cases.filter { $0.task == task }, options.itemLimit)
            guard !taskCases.isEmpty else { continue }
            status = "\(candidate.displayName)：\(task.rawValue) 预热…"

            var run = TaskRun(candidate: candidate.id,
                              displayName: candidate.displayName,
                              kind: candidate.kind.rawValue,
                              repoID: candidate.repoID,
                              revision: candidate.revision,
                              task: task.rawValue,
                              generatedAt: UsageLog.isoString(from: Date()),
                              coldLoadSeconds: coldLoad,
                              loadError: nil,
                              warmupSeconds: nil,
                              samples: [],
                              summary: nil)

            if let warmupCase = taskCases.first {
                run.warmupSeconds = try? await generate(backend: backend, promptCase: warmupCase).totalSeconds
            }
            for promptCase in taskCases {
                status = "\(candidate.displayName)：\(task.rawValue) \(promptCase.fixtureID)/\(taskCases.count)"
                run.samples.append(await lightSample(backend: backend, promptCase: promptCase))
            }
            run.summary = SummaryBuilder.build(run.samples)
            write(run, name: "\(run.candidate)-\(run.task).json", options: options)
            runs.append(run)
        }
        return runs
    }

    private func generate(backend: MLXBackend, promptCase: PromptCase) async throws -> GenerationOutput {
        try await backend.generate(system: PromptBuilder.system, user: promptCase.userPrompt)
    }

    private func lightSample(backend: MLXBackend, promptCase: PromptCase) async -> Sample {
        do {
            let output = try await generate(backend: backend, promptCase: promptCase)
            return makeSample(promptCase: promptCase,
                              output: output,
                              speed: backend.tokensPerSecond(output: output),
                              speedUnit: "tokens/s")
        } catch {
            return failedSample(promptCase: promptCase, error: "\(error)")
        }
    }

    // MARK: - Stage B

    private func evaluateRun(backend: MLXBackend,
                             candidate: Candidate,
                             cases: [EvaluateCase],
                             coldLoad: Double?,
                             options: Options,
                             downloadInProgress: (() async -> Bool)? = nil) async -> EvaluateTaskRun {
        var run = EvaluateTaskRun(candidate: candidate.id,
                                  displayName: candidate.displayName,
                                  kind: candidate.kind.rawValue,
                                  repoID: candidate.repoID,
                                  revision: candidate.revision,
                                  generatedAt: UsageLog.isoString(from: Date()),
                                  coldLoadSeconds: coldLoad,
                                  warmupSeconds: nil,
                                  thinkingControl: backend.thinking.rawValue,
                                  parameters: VariantRunner.evaluateOptions.description,
                                  samples: [],
                                  summary: nil)

        status = "\(candidate.displayName)：evaluate 预热…"
        if let warmupCase = cases.first {
            run.warmupSeconds = try? await backend
                .generate(system: warmupCase.systemPrompt,
                          user: warmupCase.userPrompt,
                          options: VariantRunner.evaluateOptions)
                .totalSeconds
        }

        let repeats = max(1, options.evaluateRuns)
        for testCase in cases {
            for repetition in 1...repeats {
                status = "\(candidate.displayName)：evaluate \(testCase.item.id)/\(cases.count) 第 \(repetition) 次"
                run.samples.append(await evaluateSample(backend: backend,
                                                        testCase: testCase,
                                                        run: repetition,
                                                        downloadInProgress: downloadInProgress))
            }
        }
        run.summary = EvaluateSummaryBuilder.build(run.samples)
        write(run, name: "\(candidate.id)-evaluate.json", options: options)
        return run
    }

    private func evaluateSample(backend: MLXBackend,
                                testCase: EvaluateCase,
                                run repetition: Int,
                                downloadInProgress: (() async -> Bool)?) async -> EvaluateSample {
        let inFlight = await downloadInProgress?() ?? false
        let version = testCase.isLongest ? testCase.pair.longest : testCase.pair.ordinary
        do {
            let output = try await backend.generate(system: testCase.systemPrompt,
                                                    user: testCase.userPrompt,
                                                    options: VariantRunner.evaluateOptions)
            let text = output.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return EvaluateSample(fixtureID: testCase.item.id,
                                  pair: testCase.pair.id,
                                  length: testCase.item.length,
                                  tier: testCase.item.tier,
                                  run: repetition,
                                  hasNext: testCase.item.hasNext,
                                  hasMetrics: testCase.item.metrics != nil,
                                  jobDescriptionCharacters: version.jobDescription.count,
                                  resumeCharacters: version.resumeNotes.count,
                                  transcriptCharacters: testCase.item.transcript.count,
                                  earlierTurns: testCase.item.earlier.count,
                                  systemPrompt: testCase.systemPrompt,
                                  userPrompt: testCase.userPrompt,
                                  output: text,
                                  error: nil,
                                  ttftSeconds: output.ttftSeconds,
                                  totalSeconds: output.totalSeconds,
                                  promptTokens: output.promptTokens,
                                  completionTokens: output.completionTokens,
                                  physFootprintBytes: MemoryProbe.physFootprintBytes(),
                                  downloadInProgress: inFlight,
                                  checks: EvaluateChecks.evaluate(testCase,
                                                                  output: text,
                                                                  completionTokens: output.completionTokens))
        } catch {
            return EvaluateSample(fixtureID: testCase.item.id,
                                  pair: testCase.pair.id,
                                  length: testCase.item.length,
                                  tier: testCase.item.tier,
                                  run: repetition,
                                  hasNext: testCase.item.hasNext,
                                  hasMetrics: testCase.item.metrics != nil,
                                  jobDescriptionCharacters: version.jobDescription.count,
                                  resumeCharacters: version.resumeNotes.count,
                                  transcriptCharacters: testCase.item.transcript.count,
                                  earlierTurns: testCase.item.earlier.count,
                                  systemPrompt: testCase.systemPrompt,
                                  userPrompt: testCase.userPrompt,
                                  output: "",
                                  error: "\(error)",
                                  ttftSeconds: nil,
                                  totalSeconds: 0,
                                  promptTokens: nil,
                                  completionTokens: nil,
                                  physFootprintBytes: MemoryProbe.physFootprintBytes(),
                                  downloadInProgress: inFlight,
                                  checks: nil)
        }
    }

    // MARK: - 3.10 variants

    private func variantReports(backend: MLXBackend,
                                candidate: Candidate,
                                cases: [EvaluateCase],
                                baseline: [EvaluateSample],
                                options: Options) async -> [VariantReport] {
        guard !cases.isEmpty else { return [] }
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("isc-variants-\(candidate.id)-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        var reports: [VariantReport] = []
        for kind in options.variants {
            status = "\(candidate.displayName)：\(kind.displayName)…"
            let produced = await VariantRunner.run(kind: kind,
                                                   backend: backend,
                                                   cases: cases,
                                                   baseline: baseline,
                                                   workDirectory: work)
            for report in produced {
                write(report, name: "\(candidate.id)-\(report.variant).json", options: options)
            }
            reports.append(contentsOf: produced)
        }
        return reports
    }

    // MARK: - Sample builders for the light tasks

    private func makeSample(promptCase: PromptCase,
                            output: GenerationOutput,
                            speed: Double?,
                            speedUnit: String?) -> Sample {
        let text = output.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let wordCardCheck = promptCase.task == .wordCard
            ? WordCardChecks.evaluate(output: text, word: promptCase.subjectWord ?? "")
            : nil
        let textCheck = promptCase.task == .wordCard
            ? nil
            : TextChecks.evaluate(output: text, task: promptCase.task, inputWords: promptCase.inputWords)

        return Sample(fixtureID: promptCase.fixtureID,
                      systemPrompt: PromptBuilder.system,
                      userPrompt: promptCase.userPrompt,
                      output: text,
                      error: nil,
                      ttftSeconds: output.ttftSeconds,
                      totalSeconds: output.totalSeconds,
                      promptTokens: output.promptTokens,
                      completionTokens: output.completionTokens,
                      speed: speed,
                      speedUnit: speedUnit,
                      physFootprintBytes: MemoryProbe.physFootprintBytes(),
                      availableMemoryBytes: MemoryProbe.availableMemoryBytes(),
                      textCheck: textCheck,
                      wordCardCheck: wordCardCheck)
    }

    private func failedSample(promptCase: PromptCase, error: String) -> Sample {
        Sample(fixtureID: promptCase.fixtureID,
               systemPrompt: PromptBuilder.system,
               userPrompt: promptCase.userPrompt,
               output: "",
               error: error,
               ttftSeconds: nil,
               totalSeconds: 0,
               promptTokens: nil,
               completionTokens: nil,
               speed: nil,
               speedUnit: nil,
               physFootprintBytes: MemoryProbe.physFootprintBytes(),
               availableMemoryBytes: MemoryProbe.availableMemoryBytes(),
               textCheck: nil,
               wordCardCheck: nil)
    }

    private func selectedEvaluateCases(_ cases: [EvaluateCase], options: Options) -> [EvaluateCase] {
        var selected = cases
        if let ids = options.evaluateIDs, !ids.isEmpty {
            selected = cases.filter { ids.contains($0.item.id) }
        }
        return limited(selected, options.itemLimit)
    }

    private func limited<T>(_ values: [T], _ limit: Int?) -> [T] {
        guard let limit, limit > 0 else { return values }
        return Array(values.prefix(limit))
    }

    // MARK: - Pipeline (3.2): download one, test it, delete it, prefetch the next

    private func runPipeline(candidates: [Candidate],
                             lightCases: [PromptCase],
                             evaluateCases: [EvaluateCase],
                             options: Options) async {
        var stageAOptions = options
        stageAOptions.tasks = EvalTask.lightTasks.filter { options.tasks.contains($0) }
        guard !stageAOptions.tasks.isEmpty else {
            status = "失败：--pipeline 需要至少一个轻量任务"
            return
        }

        let store = ModelStore(root: options.modelsDirectory,
                               requiredFreeGigabytes: options.requiredFreeGigabytes)
        let downloader = ModelDownloader(source: options.source, store: store)

        let step = PipelineOrchestrator.Step(
            download: { candidate in
                let download = try await downloader.download(candidate: candidate)
                self.report("下载并校验完成：\(candidate.id)")
                return download
            },
            test: { candidate, inFlight in
                await self.testCandidateInPipeline(candidate: candidate,
                                                   lightCases: lightCases,
                                                   evaluateCases: evaluateCases,
                                                   stageAOptions: stageAOptions,
                                                   options: options,
                                                   inFlight: inFlight)
            },
            delete: { candidate in
                let deletion = try await store.remove(candidate: candidate)
                self.report("已删除 \(candidate.id)：\(deletion.duLine)")
                return deletion
            },
            isPresent: { candidate in
                self.installedDirectory(for: candidate, in: options) != nil
            },
            isDownloading: { await store.isDownloading },
            freeGigabytes: { DiskSpace.availableGigabytes() },
            dfLine: { DiskSpace.dfLine() })

        let result = await PipelineOrchestrator.run(candidates: candidates, step: step)

        for decision in result.stageA {
            self.report("阶段 A 判定 \(decision.candidate)：\(decision.entersStageB ? "进入阶段 B" : "不进阶段 B")；"
                        + decision.reasons.joined(separator: "；"))
        }
        for score in result.ranking {
            self.report("阶段 C 排名 \(score.rank)：\(score.candidate)（\(score.reason)）")
        }
        for error in result.errors {
            self.report(error)
        }
        if let stopped = result.stopped {
            self.report("流水线停止：\(stopped.candidate)；\(stopped.reason)")
            self.report("df -h /：\(stopped.dfLine)")
            status = "停止：剩余空间不足（\(stopped.candidate)）"
        }

        if result.stopped == nil, !options.variants.isEmpty, !result.ranking.isEmpty {
            let chosen = result.ranking.prefix(2).compactMap { score in
                candidates.first { $0.id == score.candidate }
            }
            for candidate in chosen {
                await runVariantsForStageC(candidate: candidate,
                                           cases: evaluateCases,
                                           baseline: result.evaluateSamples[candidate.id] ?? [],
                                           options: options,
                                           downloader: downloader,
                                           store: store)
            }
        }

        write(PipelineSummary(generatedAt: UsageLog.isoString(from: Date()),
                              candidates: result.order,
                              downloads: result.downloads,
                              stageA: result.stageA,
                              ranking: result.ranking,
                              deletions: result.deletions,
                              stopped: result.stopped,
                              errors: result.errors),
              name: "pipeline-summary.json",
              options: options)
    }

    /// Stage A, plus stage B when it qualifies, for one candidate; `PipelineOrchestrator` calls this.
    private func testCandidateInPipeline(candidate: Candidate,
                                         lightCases: [PromptCase],
                                         evaluateCases: [EvaluateCase],
                                         stageAOptions: Options,
                                         options: Options,
                                         inFlight: @escaping () async -> Bool) async -> CandidateRun {
        var run = await runLocal(candidate: candidate,
                                 lightCases: lightCases,
                                 evaluateCases: [],
                                 options: stageAOptions,
                                 downloadInProgress: inFlight)
        let decision = stageADecision(candidate: candidate, runs: run.lightRuns)
        run.stageADecision = decision

        if decision.entersStageB, options.tasks.contains(.evaluate) {
            run.evaluateRun = await evaluateOnly(candidate: candidate,
                                                 cases: selectedEvaluateCases(evaluateCases, options: options),
                                                 options: options,
                                                 downloadInProgress: inFlight)
        }
        return run
    }


    private func installedDirectory(for candidate: Candidate, in options: Options) -> URL? {
        guard let name = candidate.directoryName else { return nil }
        let url = options.modelsDirectory.appendingPathComponent(name, isDirectory: true)
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        return contents.isEmpty ? nil : url
    }

    private func stageADecision(candidate: Candidate, runs: [TaskRun]) -> StageAPolicy.Decision {
        let wordCardRate = runs.first { $0.task == EvalTask.wordCard.rawValue }?.summary?.wordCardParsePassRate
        var rates: [EvalTask: Double] = [:]
        for task in StageAPolicy.textTasks {
            if let rate = runs.first(where: { $0.task == task.rawValue })?.summary?.textCheckPassRate {
                rates[task] = rate
            }
        }
        return StageAPolicy.decide(candidate: candidate,
                                   wordCardFirstPassRate: wordCardRate,
                                   textCheckPassRates: rates)
    }

    private func evaluateOnly(candidate: Candidate,
                              cases: [EvaluateCase],
                              options: Options,
                              downloadInProgress: (() async -> Bool)?) async -> EvaluateTaskRun? {
        guard let directory = installedDirectory(for: candidate, in: options) else { return nil }
        let backend = MLXBackend(directory: directory, candidateID: candidate.id)
        do {
            let coldLoad = try await backend.load()
            let run = await evaluateRun(backend: backend,
                                        candidate: candidate,
                                        cases: cases,
                                        coldLoad: coldLoad,
                                        options: options,
                                        downloadInProgress: downloadInProgress)
            backend.unload()
            return run
        } catch {
            report("阶段 B 加载失败 \(candidate.id)：\(error)")
            return nil
        }
    }

    private func runVariantsForStageC(candidate: Candidate,
                                      cases: [EvaluateCase],
                                      baseline: [EvaluateSample],
                                      options: Options,
                                      downloader: ModelDownloader,
                                      store: ModelStore) async {
        do {
            let download = try await downloader.download(candidate: candidate)
            report("阶段 C 重新下载：\(candidate.id)；\(downloadLine(download))")
        } catch {
            report("阶段 C 重新下载失败：\(candidate.id) \(error)")
            return
        }
        guard let directory = installedDirectory(for: candidate, in: options) else { return }
        let backend = MLXBackend(directory: directory, candidateID: candidate.id)
        do {
            _ = try await backend.load()
        } catch {
            report("阶段 C 加载失败：\(candidate.id) \(error)")
            return
        }
        let study = VariantRunner.studyCases(cases, limit: options.variantLimit)
        let reports = await variantReports(backend: backend,
                                           candidate: candidate,
                                           cases: study,
                                           baseline: baseline,
                                           options: options)
        report("阶段 C \(candidate.id)：跑完 \(reports.count) 个变体")
        backend.unload()
        do {
            let deletion = try await store.remove(candidate: candidate)
            report("阶段 C 已删除 \(candidate.id)：\(deletion.duLine)")
        } catch {
            report("阶段 C 删除失败 \(candidate.id)：\(error)")
        }
    }

    private func downloadLine(_ report: DownloadReport) -> String {
        String(format: "%.1f s，%.1f MB/s，%lld bytes，%d 文件，sha256 校验 %d 个，跳过 %d",
               report.seconds,
               report.megabytesPerSecond,
               report.bytes,
               report.fileCount,
               report.sha256Checked.count,
               report.skippedFiles)
    }

    // MARK: - Writing

    private func write<T: Encodable>(_ value: T, name: String, options: Options) {
        do {
            try FileManager.default.createDirectory(at: options.outputDirectory,
                                                    withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(value)
            let url = options.outputDirectory.appendingPathComponent(name)
            try data.write(to: url)
            report("写入 \(url.lastPathComponent)")
        } catch {
            report("写入失败：\(error)")
        }
    }

    private func writeFailure(candidate: Candidate, error: String, options: Options) {
        for task in EvalTask.lightTasks {
            var run = TaskRun(candidate: candidate.id,
                              displayName: candidate.displayName,
                              kind: candidate.kind.rawValue,
                              repoID: candidate.repoID,
                              revision: candidate.revision,
                              task: task.rawValue,
                              generatedAt: UsageLog.isoString(from: Date()),
                              coldLoadSeconds: nil,
                              loadError: error,
                              warmupSeconds: nil,
                              samples: [],
                              summary: nil)
            run.summary = SummaryBuilder.build([])
            write(run, name: "\(run.candidate)-\(run.task).json", options: options)
        }
        var evaluate = EvaluateTaskRun(candidate: candidate.id,
                                       displayName: candidate.displayName,
                                       kind: candidate.kind.rawValue,
                                       repoID: candidate.repoID,
                                       revision: candidate.revision,
                                       generatedAt: UsageLog.isoString(from: Date()),
                                       coldLoadSeconds: nil,
                                       loadError: error,
                                       warmupSeconds: nil,
                                       thinkingControl: nil,
                                       parameters: VariantRunner.evaluateOptions.description,
                                       samples: [],
                                       summary: nil)
        evaluate.summary = EvaluateSummaryBuilder.build([])
        write(evaluate, name: "\(candidate.id)-evaluate.json", options: options)
    }

    private func report(_ line: String) {
        rows.append(line)
        print(line)
    }
}

// MARK: - Run bookkeeping

struct CandidateRun {
    var candidate: Candidate
    var coldLoadSeconds: Double?
    var loadError: String?
    var lightRuns: [TaskRun] = []
    var evaluateRun: EvaluateTaskRun?
    var stageADecision: StageAPolicy.Decision?
    var deletion: DeletionReport?
    var variantReports: [VariantReport] = []
}

struct PipelineSummary: Codable {
    var generatedAt: String
    var candidates: [String]
    var downloads: [DownloadReport]
    var stageA: [StageAPolicy.Decision]
    var ranking: [StageCScore]
    var deletions: [DeletionReport]
    /// Set when the run stopped early (3.2: insufficient disk space).
    var stopped: PipelineOrchestrator.Stopped?
    var errors: [String]
}

enum PipelineRunner {
    /// The only entry point a test needs: one download, one delete, one prefetch decision.
    static func download(_ candidate: Candidate,
                         store: ModelStore,
                         source: ModelSource) async throws -> DownloadReport {
        try await ModelDownloader(source: source, store: store).download(candidate: candidate)
    }
}
