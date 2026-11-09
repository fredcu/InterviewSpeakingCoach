import SwiftUI

struct HistoryView: View {
    @ObservedObject var coach: InterviewCoach
    @ObservedObject var wordDrillCoach: WordDrillCoach
    let onPracticeQuestion: (String) -> Void
    let onPracticeWord: (String, WordOrigin?) -> Void
    @State private var items: [InterviewSession] = []
    @State private var selectedForDeletion: InterviewSession?
    @State private var confirmingDeletion = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            if items.isEmpty {
                ContentUnavailableView("还没有训练记录", systemImage: "waveform",
                                       description: Text("完成一轮面试后，录音和反馈会保存在本机。"))
            } else {
                NavigationLink {
                    WeakPointsView(sessions: items,
                                   coach: coach,
                                   wordDrillCoach: wordDrillCoach,
                                   onPracticeQuestion: onPracticeQuestion,
                                   onPracticeWord: onPracticeWord)
                } label: {
                    Label("弱项汇总", systemImage: "chart.bar.doc.horizontal")
                }
                ForEach(items) { session in
                    NavigationLink {
                        SessionDetailView(session: session)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(session.jobTitle).font(.headline)
                            Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                            HStack {
                                Text("\(session.answeredQuestionCount) / \(session.targetQuestions) 题")
                                Text(session.finishedAt == nil ? L("进行中") : L("已结束"))
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    #if os(iOS)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { askDelete(session) } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                    #endif
                    #if os(macOS)
                    .contextMenu {
                        Button("删除", systemImage: "trash", role: .destructive) { askDelete(session) }
                    }
                    #endif
                }
            }
            Text("录音共 \(ByteCountFormatter.string(fromByteCount: SessionStore.recordingStorageBytes(), countStyle: .file))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .navigationTitle("训练历史")
        .toolbar {
            Button {
                loadHistory()
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
        }
        .onAppear(perform: loadHistory)
        .confirmationDialog("删除这次训练？", isPresented: $confirmingDeletion, titleVisibility: .visible) {
            Button("删除", role: .destructive, action: deleteSelected)
            Button("取消", role: .cancel) { selectedForDeletion = nil }
        } message: {
            Text("录音会一起删除。")
        }
        .alert("无法删除训练", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("确定", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? L("未知错误"))
        }
    }

    private func askDelete(_ session: InterviewSession) {
        selectedForDeletion = session
        confirmingDeletion = true
    }

    private func deleteSelected() {
        guard let session = selectedForDeletion else { return }
        do {
            try SessionStore.delete(session)
            selectedForDeletion = nil
            loadHistory()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadHistory() {
        do { try SessionStore.cleanOrphanRecordings() }
        catch { errorMessage = L("清理未引用录音失败：\(error.localizedDescription)") }
        items = SessionStore.loadAll()
    }
}

private struct SessionDetailView: View {
    let session: InterviewSession
    @StateObject private var player = SpeechOutput()
    @Environment(\.scenePhase) private var scenePhase
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(session.jobTitle).font(.title2.bold())
                Text(session.startedAt.formatted(date: .long, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                let prefixes = InterviewAnswerNumbering.prefixes(for: session.exchanges)
                ForEach(Array(session.exchanges.indices.reversed()), id: \.self) { index in
                    let exchange = session.exchanges[index]
                    ExchangeCard(titlePrefix: prefixes[index],
                                 exchange: exchange,
                                 audio: player,
                                 replay: {
                                     guard let filename = exchange.recordingFilename else { return }
                                     do { try player.playRecorded(filename) }
                                     catch { errorMessage = error.localizedDescription }
                                 })
                }
            }
            .padding(18)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("面试复盘")
        .alert("录音无法播放", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("确定", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? L("未知错误"))
        }
        .onDisappear { player.stopPlayback() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { player.stopSpeaking() }
        }
    }
}
