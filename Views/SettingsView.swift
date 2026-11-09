import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var coach: InterviewCoach
    @State private var importing = false
    @State private var importedToResume = false
    @State private var alertMessage: String?
    @State private var editingField: EditableField?
    @State private var pendingProvider: ModelProvider?
    @State private var openAIStatus = L("尚未检查")
    @State private var todayTotals = UsageLog.Totals()

    var body: some View {
        Form {
            Section("语言") {
                Picker("语言", selection: $settings.appLanguage) {
                    Text("跟随系统").tag(AppLanguage.system)
                    Text(verbatim: "中文").tag(AppLanguage.zhHans)
                    Text(verbatim: "English").tag(AppLanguage.en)
                }
            }
            Section("模型服务") {
                Picker("模型服务", selection: providerSelection) {
                    Text("本地").tag(ModelProvider.local)
                    Text("OpenAI").tag(ModelProvider.openAI)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if settings.provider == .local {
                    TextField("API URL (以 /v1 结尾)", text: $settings.serverURL)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        #endif
                    TextField("模型 ID（留空自动选择第一个）", text: $settings.modelID)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                    SecureField("访问令牌（启用 LAN 服务时推荐）", text: $settings.accessToken)
                    Button("检查模型连接") { coach.checkConnection(settings: settings) }
                    Text(coach.connectionStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    #if os(iOS)
                    Text("iPhone 请填写 Mac 的局域网地址，例如 http://192.168.1.20:1234/v1。127.0.0.1 是 iPhone 自己，不是 Mac。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    #else
                    Text("Mac 默认连接本机 LM Studio。先加载 MLX 模型并启动 Developer → Server。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    #endif
                } else {
                    SecureField("API Key", text: $settings.openAIKey)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                    TextField("模型 ID", text: $settings.openAIModelID)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif
                    Button("检查连接") { checkOpenAIConnection() }
                    Text(openAIStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Text("今日 tokens")
                        Spacer()
                        Text(todayTokensText)
                    }
                }
            }
            .alert("发送到 OpenAI？", isPresented: consentPrompt) {
                Button("使用 OpenAI") {
                    settings.openAIConsent = true
                    settings.provider = .openAI
                    pendingProvider = nil
                    refreshTodayTotals()
                }
                Button("取消", role: .cancel) { pendingProvider = nil }
            } message: {
                Text("简历、JD 和你的回答转写会发送给 OpenAI。")
            }
            Section("目标岗位") {
                TextField("职位名称", text: $settings.jobTitle)
                sourceRow(title: settings.jobDescriptionFilename.isEmpty
                          ? (settings.jobDescription.isEmpty ? L("JD 未导入") : L("JD 文本"))
                          : settings.jobDescriptionFilename,
                          field: .jobDescription,
                          isResume: false)
                sourceRow(title: settings.resumeNotesFilename.isEmpty
                          ? (settings.resumeNotes.isEmpty ? L("简历未导入") : L("简历文本"))
                          : settings.resumeNotesFilename,
                          field: .resumeNotes,
                          isResume: true)
                Text("DOCX 直接导入将在后续版本增加；现阶段可在 Word 中复制文字粘贴。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("题库") {
                NavigationLink {
                    QuestionBankView()
                } label: {
                    Label("题目与示范回答", systemImage: "text.book.closed")
                }
            }
            Section("训练方式") {
                Toggle("严格模拟：整场结束后才展示反馈", isOn: $settings.strictMode)
                Toggle("英语语音朗读面试题", isOn: $settings.speakQuestions)
                Toggle("当本地语音不可用时允许 Apple 在线语音识别", isOn: $settings.allowNetworkSpeech)
                Text("默认关闭在线识别；若启用，设备可能向 Apple 发送录音内容进行转写。")
                    .font(.caption).foregroundStyle(.secondary)
                Stepper("目标问题数：\(settings.targetQuestions)", value: $settings.targetQuestions, in: 2...12)
                Text("清晰度基于语音识别置信度，不是音素级发音评分。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("岗位与模型")
        .onAppear { refreshTodayTotals() }
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: DocumentTextImporter.supported) { result in
            do {
                let url = try result.get()
                let text = try DocumentTextImporter.read(url: url)
                if importedToResume {
                    settings.resumeNotes = text
                    settings.resumeNotesFilename = url.lastPathComponent
                } else {
                    settings.jobDescription = text
                    settings.jobDescriptionFilename = url.lastPathComponent
                }
                if text.count > PromptLibrary.sourceTextCharacterLimit {
                    alertMessage = L("已导入。超过 9000 字符的部分不会发给模型。")
                }
            } catch {
                alertMessage = error.localizedDescription
            }
        }
        .sheet(item: $editingField) { field in
            NavigationStack {
                TextEditor(text: textBinding(for: field))
                    .padding()
                    .navigationTitle(field.title)
                    .toolbar {
                        Button("完成") { editingField = nil }
                    }
            }
            .frame(minWidth: 420, minHeight: 360)
        }
        .alert("导入文件", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("确定", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private var providerSelection: Binding<ModelProvider> {
        Binding(get: { settings.provider },
                set: { requested in
                    switch ProviderSwitch.decide(current: settings.provider,
                                                  requested: requested,
                                                  consent: settings.openAIConsent) {
                    case .switchTo(let target):
                        settings.provider = target
                        refreshTodayTotals()
                    case .needsConsent(let target):
                        pendingProvider = target
                    }
                })
    }

    private var consentPrompt: Binding<Bool> {
        Binding(get: { pendingProvider != nil },
                set: { if !$0 { pendingProvider = nil } })
    }

    private var todayTokensText: String {
        L("输入 \(todayTotals.promptTokens)（缓存 \(todayTotals.cachedTokens)）· 输出 \(todayTotals.completionTokens)")
    }

    @MainActor
    private func refreshTodayTotals() {
        todayTotals = UsageLog.today(provider: .openAI)
    }

    @MainActor
    private func checkOpenAIConnection() {
        openAIStatus = L("正在连接…")
        let configuration = LLMConfiguration(from: settings)
        Task {
            do {
                openAIStatus = try await LLMClient(configuration: configuration).connectivityCheck()
            } catch {
                openAIStatus = error.localizedDescription
            }
            refreshTodayTotals()
        }
    }

    private func sourceRow(title: String, field: EditableField, isResume: Bool) -> some View {
        HStack(spacing: 10) {
            Label(title, systemImage: "doc.text")
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)
            Spacer(minLength: 4)
            Button("编辑") { editingField = field }
            Button("导入") {
                importedToResume = isResume
                importing = true
            }
        }
    }

    private func textBinding(for field: EditableField) -> Binding<String> {
        field == .jobDescription ? $settings.jobDescription : $settings.resumeNotes
    }

    private enum EditableField: String, Identifiable {
        case jobDescription
        case resumeNotes

        var id: String { rawValue }
        var title: String { self == .jobDescription ? L("招聘描述（JD）") : L("简历要点") }
    }
}
