import Combine
import Foundation

@MainActor
final class EvalRunner: ObservableObject {
    struct Options {
        var modelsDirectory: URL
        var outputDirectory: URL
        var candidateIDs: [String]?
    }

    @Published private(set) var isRunning = false
    @Published private(set) var status = "未运行"
    @Published private(set) var rows: [String] = []

    private let temperatureNote = "temperature 0.35, max 600 tokens"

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
            let cases = try PromptBuilder.allCases()
            for candidate in candidates {
                status = "\(candidate.displayName)：加载中…"
                await run(candidate: candidate, cases: cases, options: options)
            }
            status = "完成：\(candidates.count) 个候选"
        } catch {
            status = "失败：\(error.localizedDescription)"
        }
    }

    private func run(candidate: Candidate, cases: [PromptCase], options: Options) async {
        report("=== \(candidate.displayName) (\(candidate.id)) · \(temperatureNote)")

        switch candidate.kind {
        case .mlx:
            await runMLX(candidate: candidate, cases: cases, options: options)
        case .appleFoundationModels:
            await runApple(candidate: candidate, cases: cases, options: options)
        case .lmStudio:
            await runReference(candidate: candidate, cases: cases, options: options)
        }
    }

    private func runMLX(candidate: Candidate, cases: [PromptCase], options: Options) async {
        guard let directoryName = candidate.directoryName else { return }
        let directory = options.modelsDirectory.appendingPathComponent(directoryName, isDirectory: true)

        guard FileManager.default.fileExists(atPath: directory.path) else {
            writeFailure(candidate: candidate,
                         tasks: EvalTask.allCases,
                         error: "模型目录不存在：\(directory.path)",
                         options: options)
            return
        }

        let backend = MLXBackend(directory: directory,
                                 supportsThinkingToggle: candidate.supportsThinkingToggle)
        let coldLoad: Double
        do {
            coldLoad = try await backend.load()
            report("冷启动加载：\(String(format: "%.2f", coldLoad)) s；"
                   + "峰值内存 \(MemoryProbe.physFootprintBytes() / 1_048_576) MB")
        } catch {
            writeFailure(candidate: candidate,
                         tasks: EvalTask.allCases,
                         error: "加载失败：\(error)",
                         options: options)
            return
        }

        for task in EvalTask.allCases {
            let taskCases = cases.filter { $0.task == task }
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
                run.samples.append(await sample(backend: backend, promptCase: promptCase))
            }

            run.summary = SummaryBuilder.build(run.samples)
            write(run, options: options)
        }
    }

    private func runApple(candidate: Candidate, cases: [PromptCase], options: Options) async {
        let backend = AppleFoundationBackend()
        let coldLoad: Double
        do {
            coldLoad = try await backend.load()
        } catch {
            writeFailure(candidate: candidate,
                         tasks: EvalTask.allCases,
                         error: "\(error.localizedDescription)",
                         options: options)
            return
        }

        for task in EvalTask.allCases {
            let taskCases = cases.filter { $0.task == task }
            guard !taskCases.isEmpty else { continue }
            status = "\(candidate.displayName)：\(task.rawValue) 预热…"

            var run = TaskRun(candidate: candidate.id,
                              displayName: candidate.displayName,
                              kind: candidate.kind.rawValue,
                              repoID: nil,
                              revision: nil,
                              task: task.rawValue,
                              generatedAt: UsageLog.isoString(from: Date()),
                              coldLoadSeconds: coldLoad,
                              loadError: nil,
                              warmupSeconds: nil,
                              samples: [],
                              summary: nil)

            if let warmupCase = taskCases.first {
                run.warmupSeconds = try? await generate(apple: backend, promptCase: warmupCase).totalSeconds
            }

            for promptCase in taskCases {
                status = "\(candidate.displayName)：\(task.rawValue) \(promptCase.fixtureID)/\(taskCases.count)"
                run.samples.append(await sample(apple: backend, promptCase: promptCase))
            }

            run.summary = SummaryBuilder.build(run.samples)
            write(run, options: options)
        }
    }

    private func runReference(candidate: Candidate, cases: [PromptCase], options: Options) async {
        let token = ProcessInfo.processInfo.environment["ISC_EVAL_LM_API_TOKEN"] ?? ""
        guard !token.isEmpty else {
            writeFailure(candidate: candidate,
                         tasks: EvalTask.allCases,
                         error: "LM Studio 需要 API token：环境变量 ISC_EVAL_LM_API_TOKEN 未设置",
                         options: options)
            return
        }

        let backend = LMStudioBackend(token: token)
        let coldLoad: Double
        do {
            coldLoad = try await backend.load()
        } catch {
            writeFailure(candidate: candidate,
                         tasks: EvalTask.allCases,
                         error: "\(error.localizedDescription)",
                         options: options)
            return
        }

        for task in EvalTask.allCases {
            let taskCases = cases.filter { $0.task == task }
            guard !taskCases.isEmpty else { continue }
            status = "reference：\(task.rawValue) 预热…"

            var run = TaskRun(candidate: candidate.id,
                              displayName: candidate.displayName,
                              kind: candidate.kind.rawValue,
                              repoID: candidate.repoID,
                              revision: nil,
                              task: task.rawValue,
                              generatedAt: UsageLog.isoString(from: Date()),
                              coldLoadSeconds: coldLoad,
                              loadError: nil,
                              warmupSeconds: nil,
                              samples: [],
                              summary: nil)

            if let warmupCase = taskCases.first {
                run.warmupSeconds = try? await backend
                    .generate(system: PromptBuilder.system, user: warmupCase.userPrompt).totalSeconds
            }

            for promptCase in taskCases {
                status = "reference：\(task.rawValue) \(promptCase.fixtureID)/\(taskCases.count)"
                do {
                    let output = try await backend.generate(system: PromptBuilder.system,
                                                            user: promptCase.userPrompt)
                    run.samples.append(makeSample(promptCase: promptCase,
                                                  output: output,
                                                  speed: backend.tokensPerSecond(output: output),
                                                  speedUnit: "tokens/s"))
                } catch {
                    run.samples.append(failedSample(promptCase: promptCase, error: "\(error)"))
                }
            }

            run.summary = SummaryBuilder.build(run.samples)
            write(run, options: options)
        }
    }

    private func generate(backend: MLXBackend, promptCase: PromptCase) async throws -> GenerationOutput {
        try await backend.generate(system: PromptBuilder.system, user: promptCase.userPrompt)
    }

    private func generate(apple: AppleFoundationBackend, promptCase: PromptCase) async throws -> GenerationOutput {
        try await apple.generate(system: PromptBuilder.system, user: promptCase.userPrompt)
    }

    private func sample(backend: MLXBackend, promptCase: PromptCase) async -> Sample {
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

    private func sample(apple: AppleFoundationBackend, promptCase: PromptCase) async -> Sample {
        do {
            let output = try await generate(apple: apple, promptCase: promptCase)
            return makeSample(promptCase: promptCase,
                              output: output,
                              speed: apple.charactersPerSecond(output: output),
                              speedUnit: "chars/s")
        } catch {
            return failedSample(promptCase: promptCase, error: "\(error)")
        }
    }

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

    private func writeFailure(candidate: Candidate,
                              tasks: [EvalTask],
                              error: String,
                              options: Options) {
        report("不可用：\(error)")
        for task in tasks {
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
            write(run, options: options)
        }
    }

    private func write(_ run: TaskRun, options: Options) {
        do {
            try FileManager.default.createDirectory(at: options.outputDirectory,
                                                    withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(run)
            let url = options.outputDirectory
                .appendingPathComponent("\(run.candidate)-\(run.task).json")
            try data.write(to: url)
            report("写入 \(url.lastPathComponent)")
        } catch {
            report("写入失败：\(error)")
        }
    }

    private func report(_ line: String) {
        rows.append(line)
    }
}
