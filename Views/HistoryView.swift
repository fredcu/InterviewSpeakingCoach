import SwiftUI

struct HistoryView: View {
    @State private var items: [InterviewSession] = []

    var body: some View {
        List {
            if items.isEmpty {
                ContentUnavailableView("还没有训练记录", systemImage: "waveform",
                                       description: Text("完成一轮面试后，录音和反馈会保存在本机。"))
            } else {
                ForEach(items) { session in
                    NavigationLink {
                        SessionDetailView(session: session)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(session.jobTitle).font(.headline)
                            Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                            HStack {
                                Text("\(session.exchanges.count) / \(session.targetQuestions) 题")
                                Text(session.finishedAt == nil ? "进行中" : "已结束")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("训练历史")
        .toolbar {
            Button {
                items = SessionStore.loadAll()
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
        }
        .onAppear { items = SessionStore.loadAll() }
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
                ForEach(session.exchanges.indices, id: \.self) { index in
                    let exchange = session.exchanges[index]
                    ExchangeCard(index: index + 1, exchange: exchange, audio: player) {
                        guard let filename = exchange.recordingFilename else { return }
                        do { try player.playRecorded(filename) }
                        catch { errorMessage = error.localizedDescription }
                    }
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
            Text(errorMessage ?? "未知错误")
        }
        .onDisappear { player.stopPlayback() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { player.stopSpeaking() }
        }
    }
}
