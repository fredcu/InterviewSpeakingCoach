import SwiftUI

struct RootView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var coach: InterviewCoach
    @StateObject private var pronunciationCoach: PronunciationCoach
    @StateObject private var wordDrillCoach: WordDrillCoach
    @State private var selectedTab = 0
    @State private var pronunciationSection = 0

    init(settings: AppSettings, coach: InterviewCoach) {
        _settings = ObservedObject(wrappedValue: settings)
        _coach = ObservedObject(wrappedValue: coach)
        _pronunciationCoach = StateObject(wrappedValue: PronunciationCoach(input: coach.speech,
                                                                            audio: coach.audio,
                                                                            interviewCoach: coach,
                                                                            settings: settings))
        _wordDrillCoach = StateObject(wrappedValue: WordDrillCoach(settings: settings, interviewCoach: coach))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                InterviewView(settings: settings, coach: coach) { exchange in
                    guard let key = wordDrillCoach.addInterviewWords(from: exchange) else { return }
                    openWordDrill(key)
                }
            }
            .tabItem { Label("面试训练", systemImage: "waveform") }
            .tag(0)

            NavigationStack {
                PronunciationView(coach: pronunciationCoach,
                                  interviewCoach: coach,
                                  wordDrillCoach: wordDrillCoach,
                                  selectedSection: $pronunciationSection)
            }
            .tabItem { Label("发音练习", systemImage: "waveform.and.mic") }
            .tag(1)

            NavigationStack {
                HistoryView(coach: coach,
                            wordDrillCoach: wordDrillCoach,
                            onPracticeQuestion: { question in
                                selectedTab = 0
                                coach.start(settings: settings, firstQuestion: question)
                            },
                            onPracticeWord: { word, origin in
                                guard let key = wordDrillCoach.addWeakPointWord(word, origin: origin) else { return }
                                openWordDrill(key)
                            })
            }
            .tabItem { Label("训练历史", systemImage: "clock.arrow.circlepath") }
            .tag(2)

            NavigationStack {
                SettingsView(settings: settings, coach: coach)
            }
            .tabItem { Label("岗位与模型", systemImage: "slider.horizontal.3") }
            .tag(3)
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 600)
        #endif
        .environment(\.locale, settings.appLanguage.locale)
        .onChange(of: coach.session?.exchanges.last?.id) { oldID, newID in
            guard oldID != newID,
                  let exchange = coach.session?.exchanges.last,
                  exchange.metrics != nil else { return }
            _ = wordDrillCoach.addInterviewWords(from: exchange)
        }
    }

    private func openWordDrill(_ key: String) {
        selectedTab = 1
        pronunciationSection = 0
        wordDrillCoach.openWord(key)
    }
}
