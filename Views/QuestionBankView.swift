import SwiftUI
import UniformTypeIdentifiers

/// Which list the bank screen edits: this job's questions, or the shared question bank.
enum QuestionBankScope {
    case job
    case general
}

struct QuestionBankView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var jobs: JobsModel
    let scope: QuestionBankScope
    @State private var items: [QuestionBankItem] = []
    @State private var editingItem: QuestionBankItem?
    @State private var importing = false
    @State private var pendingImport: [QuestionBankItem] = []
    @State private var choosingImportMode = false
    @State private var exporting = false
    @State private var alertTitle = L("题库")
    @State private var alertMessage: String?

    fileprivate static let markdownType = UTType(filenameExtension: "md") ?? .plainText

    var body: some View {
        List {
            if items.isEmpty {
                ContentUnavailableView("题库为空", systemImage: "text.book.closed")
            } else {
                ForEach(items) { item in
                    Button { editingItem = item } label: {
                        Text(item.question).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    #if os(iOS)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) { delete(item) } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                    #endif
                    #if os(macOS)
                    .contextMenu {
                        Button("删除", systemImage: "trash", role: .destructive) { delete(item) }
                    }
                    #endif
                }
            }
        }
        .navigationTitle(scope == .job ? L("本岗位题目") : L("通用题目"))
        .onAppear { reload() }
        .toolbar {
            PasteButton(payloadType: String.self) { strings in
                guard let pasted = strings.first else { return }
                Task { @MainActor in
                    beginImport(QuestionBankMarkdown.parse(pasted))
                }
            }
            .labelStyle(.iconOnly)
            Menu {
                Button("新增题目", systemImage: "plus") {
                    editingItem = QuestionBankItem(question: "", modelAnswer: "")
                }
                Button("导入 Markdown", systemImage: "square.and.arrow.down") { importing = true }
                Button("导出 Markdown", systemImage: "square.and.arrow.up") { exporting = true }
            } label: {
                Label("题库操作", systemImage: "ellipsis.circle")
            }
        }
        .sheet(item: $editingItem) { item in
            QuestionBankEditor(item: item, settings: settings, onSave: save)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [Self.markdownType, .plainText]) { result in
            do {
                beginImport(QuestionBankMarkdown.parse(try DocumentTextImporter.read(url: result.get())))
            } catch {
                showAlert(title: L("导入失败"), message: error.localizedDescription)
            }
        }
        .confirmationDialog("导入题库", isPresented: $choosingImportMode, titleVisibility: .visible) {
            Button("合并") { mergeImported() }
            Button("替换全部", role: .destructive) { replaceWithImported() }
            Button("取消", role: .cancel) { pendingImport = [] }
        }
        .fileExporter(isPresented: $exporting,
                      document: QuestionBankMarkdownDocument(text: QuestionBankMarkdown.render(items)),
                      contentType: Self.markdownType,
                      defaultFilename: "QuestionBank.md"
                      ) { result in
            if case .failure(let error) = result {
                showAlert(title: L("导出失败"), message: error.localizedDescription)
            }
        }
        .alert(alertTitle, isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("确定", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    @MainActor
    private func reload() {
        switch scope {
        case .job: items = jobs.activeJob?.questions ?? []
        case .general: items = SessionStore.loadQuestionBank()
        }
    }

    @MainActor
    private func persist(_ updated: [QuestionBankItem]) throws {
        switch scope {
        case .general:
            try SessionStore.saveQuestionBank(updated)
        case .job:
            if let id = jobs.activeJob?.id { try jobs.setQuestions(updated, for: id) }
        }
    }

    private func save(_ item: QuestionBankItem) throws {
        let normalizedQuestion = item.question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuestion.isEmpty else { throw QuestionBankError.emptyQuestion }
        var updated = items
        if let index = updated.firstIndex(where: { $0.id == item.id }) {
            updated[index] = QuestionBankItem(id: item.id, question: normalizedQuestion, modelAnswer: item.modelAnswer)
        } else {
            updated.append(QuestionBankItem(id: item.id, question: normalizedQuestion, modelAnswer: item.modelAnswer))
        }
        try persist(updated)
        items = updated
        editingItem = nil
    }

    private func delete(_ item: QuestionBankItem) {
        let updated = items.filter { $0.id != item.id }
        do {
            try persist(updated)
            items = updated
        } catch {
            showAlert(title: L("删除失败"), message: error.localizedDescription)
        }
    }

    private func beginImport(_ parsed: [QuestionBankItem]) {
        pendingImport = parsed
        guard !parsed.isEmpty else {
            showAlert(title: L("没有题目"), message: L("没有找到以 ## 或 ### 开头的问题。"))
            return
        }
        choosingImportMode = true
    }

    private func mergeImported() {
        let merged = QuestionBankMarkdown.merge(pendingImport, into: items)
        finishImport(merged.items, message: L("新增 \(merged.added) 题，更新 \(merged.updated) 题"))
    }

    private func replaceWithImported() {
        finishImport(pendingImport, message: L("共 \(pendingImport.count) 题"))
    }

    private func finishImport(_ updated: [QuestionBankItem], message: String) {
        do {
            try persist(updated)
            items = updated
            pendingImport = []
            showAlert(title: L("导入完成"), message: message)
        } catch {
            showAlert(title: L("导入失败"), message: error.localizedDescription)
        }
    }

    private func showAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
    }
}

private struct QuestionBankEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var question: String
    @State private var answer: String
    @State private var errorMessage: String?
    @State private var generating = false
    @State private var generationError: String?
    @State private var generationTask: Task<Void, Never>?

    let item: QuestionBankItem
    let settings: AppSettings
    let onSave: (QuestionBankItem) throws -> Void

    init(item: QuestionBankItem, settings: AppSettings, onSave: @escaping (QuestionBankItem) throws -> Void) {
        self.item = item
        self.settings = settings
        self.onSave = onSave
        _question = State(initialValue: item.question)
        _answer = State(initialValue: item.modelAnswer)
    }

    private var canGenerate: Bool {
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("问题", text: $question)
                TextEditor(text: $answer).frame(minHeight: 220)
                if canGenerate {
                    if generating {
                        ProgressView()
                    } else {
                        Button("生成示范回答") { generate() }
                            .buttonStyle(.borderless)
                    }
                    if let generationError {
                        Text(generationError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(item.question.isEmpty ? L("新增题目") : L("编辑题目"))
            .toolbar {
                Button("保存") {
                    do {
                        try onSave(QuestionBankItem(id: item.id, question: question, modelAnswer: answer))
                        dismiss()
                    } catch { errorMessage = error.localizedDescription }
                }
            }
            .alert("无法保存题目", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("确定", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? L("未知错误"))
            }
            .onDisappear {
                generationTask?.cancel()
                generationTask = nil
                generating = false
            }
        }
    }

    /// Fills the answer box only; saving stays Fred's decision.
    @MainActor
    private func generate() {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        generating = true
        generationError = nil
        let configuration = LLMConfiguration(from: settings)
        generationTask = Task {
            do {
                let generated = try await LLMClient(configuration: configuration).modelAnswer(question: question)
                guard !Task.isCancelled else { return }
                answer = generated
                generating = false
            } catch {
                guard !Task.isCancelled else { return }
                generationError = error.localizedDescription
                generating = false
            }
        }
    }
}

private struct QuestionBankMarkdownDocument: FileDocument {
    static var readableContentTypes: [UTType] { [QuestionBankView.markdownType] }
    static var writableContentTypes: [UTType] { [QuestionBankView.markdownType] }

    let text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = configuration.file.regularFileContents.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

private enum QuestionBankError: LocalizedError {
    case emptyQuestion
    var errorDescription: String? { L("问题不能为空。") }
}
