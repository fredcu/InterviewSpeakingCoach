import SwiftUI

@main
struct InterviewSpeakingCoachApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var coach = InterviewCoach()

    var body: some Scene {
        WindowGroup {
            RootView(settings: settings, coach: coach)
                .frame(minWidth: 350, minHeight: 540)
        }
    }
}
