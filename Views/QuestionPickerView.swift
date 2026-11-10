import SwiftUI

struct QuestionPickerView: View {
    let jobItems: [QuestionBankItem]
    let generalItems: [QuestionBankItem]
    let onStart: ([QuestionBankItem]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UUID> = []

    /// Job questions first, then the general bank: the same order the session uses.
    private var items: [QuestionBankItem] { jobItems + generalItems }

    var body: some View {
        NavigationStack {
            List {
                if !jobItems.isEmpty {
                    Section(L("本岗位")) { rows(jobItems) }
                }
                if !generalItems.isEmpty {
                    Section(L("通用")) { rows(generalItems) }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem {
                    Button(selected.count == items.count ? L("全不选") : L("全选")) {
                        selected = selected.count == items.count ? [] : Set(items.map(\.id))
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("开始") {
                        // Bank order, not tap order.
                        let picked = items.filter { selected.contains($0.id) }
                        dismiss()
                        onStart(picked)
                    }
                    .disabled(selected.isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 420)
        #endif
    }

    private func rows(_ list: [QuestionBankItem]) -> some View {
        ForEach(list) { item in
            Button {
                if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) }
            } label: {
                HStack {
                    Text(item.question).foregroundStyle(.primary)
                    Spacer()
                    if selected.contains(item.id) { Image(systemName: "checkmark") }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
