import SwiftUI

struct RootView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var coach: InterviewCoach
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                InterviewView(settings: settings, coach: coach)
            }
            .tabItem { Label("面试训练", systemImage: "waveform") }
            .tag(0)

            NavigationStack {
                HistoryView(coach: coach) { question in
                    selectedTab = 0
                    coach.start(settings: settings, firstQuestion: question)
                }
            }
            .tabItem { Label("训练历史", systemImage: "clock.arrow.circlepath") }
            .tag(1)

            NavigationStack {
                SettingsView(settings: settings, coach: coach)
            }
            .tabItem { Label("岗位与模型", systemImage: "slider.horizontal.3") }
            .tag(2)
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 600)
        #endif
    }
}
