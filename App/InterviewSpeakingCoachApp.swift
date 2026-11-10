import SwiftUI
import Foundation
#if canImport(UIKit)
import UIKit
#endif

@main
struct InterviewSpeakingCoachApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settings: AppSettings
    @StateObject private var coach: InterviewCoach
    @StateObject private var onDevice: OnDeviceModels
    @StateObject private var jobs: JobsModel

    /// One engine per launch; the hook and the models page share it.
    private static let engine = OnDeviceEngine()
    #if os(iOS)
    nonisolated(unsafe) private static var memoryWarningObserver: NSObjectProtocol?
    #endif

    init() {
        let settings = AppSettings()
        let models = OnDeviceModels(settings: settings)
        _settings = StateObject(wrappedValue: settings)
        _coach = StateObject(wrappedValue: InterviewCoach())
        _onDevice = StateObject(wrappedValue: models)
        _jobs = StateObject(wrappedValue: JobsModel(settings: settings))

        let engine = Self.engine
        OnDeviceHook.generator = { modelID, task, system, user in
            try await engine.generate(modelID: modelID, task: task, system: system, user: user)
        }
        models.releaseWeights = { modelID in await engine.release(modelID: modelID) }

        // A marker left on disk means the previous run was killed while loading or generating.
        OnDeviceLog.recoverInflight()
        Task { @MainActor in
            try? await models.store.prepareModelsDirectory()
            await models.load()
        }

        #if os(iOS)
        Self.memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main) { _ in
                Task { await engine.handleMemoryWarning() }
            }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView(settings: settings, coach: coach)
                .environmentObject(onDevice)
                .environmentObject(jobs)
                .frame(minWidth: 350, minHeight: 540)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background else { return }
            jobs.flush()
            Task { await Self.engine.handleBackground() }
        }
    }
}

