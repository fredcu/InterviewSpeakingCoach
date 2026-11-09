import SwiftUI

struct WeakPointsView: View {
    let sessions: [InterviewSession]
    @ObservedObject var coach: InterviewCoach
    @ObservedObject var wordDrillCoach: WordDrillCoach
    let onPracticeQuestion: (String) -> Void
    let onPracticeWord: (String, WordOrigin?) -> Void
    @AppStorage("weakPointRange") private var selectedRange = WeakPointRange.last30Days.rawValue

    private var range: WeakPointRange { WeakPointRange(rawValue: selectedRange) ?? .last30Days }
    private var summary: WeakPointSummary { WeakPointSummary.make(sessions: sessions, since: range.since()) }

    var body: some View {
        List {
            Picker("时间范围", selection: $selectedRange) {
                ForEach(WeakPointRange.allCases) { range in
                    Text(range.title).tag(range.rawValue)
                }
            }
            .pickerStyle(.segmented)

            if summary.isEmpty {
                ContentUnavailableView("这段时间没有记录到弱项", systemImage: "checkmark.circle")
            } else {
                if !summary.grammar.isEmpty {
                    Section("语法") {
                        ForEach(summary.grammar) { group in
                            NavigationLink {
                                GrammarIssueListView(group: group,
                                                     coach: coach,
                                                     onPracticeQuestion: onPracticeQuestion)
                            } label: {
                                HStack {
                                    Text(group.type.displayName)
                                    Spacer()
                                    Text("\(group.count) 次").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                if !summary.unclearWords.isEmpty {
                    Section("识别不清的词") {
                        ForEach(summary.unclearWords) { item in
                            HStack {
                                Text(item.word)
                                Spacer()
                                Text("\(item.count) 次").foregroundStyle(.secondary)
                                Button(wordDrillCoach.hasWord(item.word) ? L("继续练") : L("练习")) {
                                    let origin = wordDrillCoach.list.latestOrigin(for: item.word, in: sessions)
                                    onPracticeWord(item.word, origin)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }

                if summary.longPauseCount > 0 {
                    Section("长停顿") {
                        Text("共 \(summary.longPauseCount) 次，平均每段回答 \(summary.averageLongPausesPerAnswer.formatted(.number.precision(.fractionLength(1)))) 次")
                        ForEach(summary.pauseWords) { item in
                            HStack {
                                Text(item.word)
                                Spacer()
                                Text("\(item.count) 次").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("弱项汇总")
    }
}

private struct GrammarIssueListView: View {
    let group: WeakPointSummary.GrammarGroup
    @ObservedObject var coach: InterviewCoach
    let onPracticeQuestion: (String) -> Void

    private var canPractice: Bool {
        coach.phase == .idle || coach.phase == .finished || coach.phase == .failed
    }

    var body: some View {
        List {
            ForEach(group.occurrences) { occurrence in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(occurrence.quote) → \(occurrence.correction)")
                            .textSelection(.enabled)
                        Text(occurrence.question)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(occurrence.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 4)
                    Button {
                        onPracticeQuestion(occurrence.question)
                    } label: {
                        Label("练这道题", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .font(.subheadline)
                    .buttonStyle(.borderless)
                    .disabled(!canPractice)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle(group.type.displayName)
    }
}
