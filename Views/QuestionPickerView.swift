import SwiftUI

struct QuestionPickerView: View {
    let items: [QuestionBankItem]
    let onStart: ([QuestionBankItem]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UUID> = []

    var body: some View {
        NavigationStack {
            List(items) { item in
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
}
