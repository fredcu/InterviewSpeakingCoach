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

    static var options: EvalRunner.Options {
        EvalRunner.Options(modelsDirectory: modelsDirectory,
                           outputDirectory: outputDirectory,
                           candidateIDs: candidateIDs)
    }

    private static func value(for flag: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else {
            return nil
        }
        return arguments[index + 1]
    }
}

@main
enum EvalMain {
    static func main() {
        guard EvalArguments.isHeadlessRun else {
            OnDeviceEvalApp.main()
            return
        }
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
