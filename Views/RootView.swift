import SwiftUI

struct RootView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var coach: InterviewCoach

    var body: some View {
        TabView {
            NavigationStack {
                InterviewView(settings: settings, coach: coach)
            }
            .tabItem { Label("面试训练", systemImage: "waveform") }

            NavigationStack {
                HistoryView()
            }
            .tabItem { Label("训练历史", systemImage: "clock.arrow.circlepath") }

            NavigationStack {
                SettingsView(settings: settings, coach: coach)
            }
            .tabItem { Label("岗位与模型", systemImage: "slider.horizontal.3") }
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 600)
        #endif
    }
}
