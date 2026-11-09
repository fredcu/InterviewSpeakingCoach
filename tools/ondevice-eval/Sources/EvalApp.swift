import SwiftUI

enum EvalArguments {
    static let runAll = "--run-all"

    static var isHeadlessRun: Bool {
        CommandLine.arguments.contains(runAll)
    }

    static var modelsDirectory: URL {
        if let value = value(for: "--models-dir") {
            return URL(fileURLWithPath: value, isDirectory: true)
        }
        if let value = ProcessInfo.processInfo.environment["ISC_EVAL_MODELS_DIR"] {
            return URL(fileURLWithPath: value, isDirectory: true)
        }
        #if os(macOS)
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Project-work/isc-OD-0/models", isDirectory: true)
        #else
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("models", isDirectory: true)
        #endif
    }

    static var outputDirectory: URL {
        if let value = value(for: "--output-dir") {
            return URL(fileURLWithPath: value, isDirectory: true)
        }
        let documents = try? FileManager.default.url(for: .documentDirectory,
                                                     in: .userDomainMask,
                                                     appropriateFor: nil,
                                                     create: true)
        return documents ?? FileManager.default.temporaryDirectory
    }

    static var candidateIDs: [String]? {
        guard let value = value(for: "--candidates") else { return nil }
        return value.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
    }

    /// `--tasks wordCard,evaluate`; omitted means every task.
    static var tasks: [EvalTask] {
        guard let value = value(for: "--tasks") else { return EvalTask.allCases }
        let wanted = Set(value.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) })
        let tasks = EvalTask.allCases.filter { wanted.contains($0.rawValue) }
        return tasks.isEmpty ? EvalTask.allCases : tasks
    }

    /// `--variants v1,v2,v3,v4`; omitted means no cost variants.
    static var variants: [VariantKind] {
        guard let value = value(for: "--variants") else { return [] }
        let wanted = Set(value.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces).lowercased() })
        return VariantKind.allCases.filter { wanted.contains($0.rawValue) }
    }

    static var options: EvalRunner.Options {
        EvalRunner.Options(modelsDirectory: modelsDirectory,
                           outputDirectory: outputDirectory,
                           candidateIDs: candidateIDs,
                           tasks: tasks,
                           itemLimit: intValue(for: "--limit"),
                           evaluateIDs: intList(for: "--evaluate-ids"),
                           evaluateRuns: intValue(for: "--runs") ?? 2,
                           variants: variants,
                           variantLimit: intValue(for: "--variant-limit"),
                           pipeline: CommandLine.arguments.contains("--pipeline"))
    }

    private static func intValue(for flag: String) -> Int? {
        value(for: flag).flatMap(Int.init)
    }

    private static func intList(for flag: String) -> [Int]? {
        guard let value = value(for: flag) else { return nil }
        let ids = value.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return ids.isEmpty ? nil : ids
    }

    private static func value(for flag: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else {
            return nil
        }
        return arguments[index + 1]
    }
}

/// EN-1 moved the product prompts to English; the eval tool must not pick up a Chinese system
/// language, because `L(...)` would then put Chinese button names inside the prompts.
enum EvalRuntime {
    static func forceEnglish() {
        UserDefaults.standard.set("en", forKey: "appLanguage")
    }
}

@main
enum EvalMain {
    static func main() {
        guard EvalArguments.isHeadlessRun else {
            OnDeviceEvalApp.main()
            return
        }
        EvalRuntime.forceEnglish()
        let runner = EvalRunner()
        let options = EvalArguments.options
        let finished = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await runner.run(options: options)
            for row in runner.rows {
                print(row)
            }
            finished.signal()
        }
        // Pump the main run loop so the @MainActor work can make progress.
        while finished.wait(timeout: .now()) == .timedOut {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        exit(0)
    }
}

struct OnDeviceEvalApp: App {
    @StateObject private var runner = EvalRunner()

    init() {
        EvalRuntime.forceEnglish()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(runner: runner)
        }
    }
}

struct ContentView: View {
    @ObservedObject var runner: EvalRunner

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button("运行") {
                    Task { await runner.run(options: EvalArguments.options) }
                }
                .disabled(runner.isRunning)
                Text(runner.status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text("模型目录：\(EvalArguments.modelsDirectory.path)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("输出目录：\(EvalArguments.outputDirectory.path)")
                .font(.caption)
                .foregroundStyle(.secondary)
            List(runner.rows, id: \.self) { row in
                Text(row)
                    .font(.system(.caption, design: .monospaced))
            }
        }
        .padding()
        .frame(minWidth: 720, minHeight: 480)
    }
}
