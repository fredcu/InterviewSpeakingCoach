import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var coach: InterviewCoach
    @State private var importing = false
    @State private var importedToResume = false
    @State private var importError: String?

    var body: some View {
        Form {
            Section("本地模型服务 · MLX") {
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
            }
            Section("目标岗位") {
                TextField("职位名称", text: $settings.jobTitle)
                Text("招聘描述（JD）").font(.caption.weight(.semibold))
                TextEditor(text: $settings.jobDescription)
                    .frame(minHeight: 105)
                Button("导入 JD（PDF / TXT / MD）") {
                    importedToResume = false
                    importing = true
                }
                Text("简历要点（请只使用已实际提交的版本）").font(.caption.weight(.semibold))
                TextEditor(text: $settings.resumeNotes)
                    .frame(minHeight: 105)
                Button("导入简历（PDF / TXT / MD）") {
                    importedToResume = true
                    importing = true
                }
                Text("DOCX 直接导入将在后续版本增加；现阶段可在 Word 中复制文字粘贴。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("训练方式") {
                Toggle("严格模拟：整场结束后才展示反馈", isOn: $settings.strictMode)
                Toggle("英语语音朗读面试题", isOn: $settings.speakQuestions)
                Toggle("当本地语音不可用时允许 Apple 在线语音识别", isOn: $settings.allowNetworkSpeech)
                Text("默认关闭在线识别；若启用，设备可能向 Apple 发送录音内容进行转写。")
                    .font(.caption).foregroundStyle(.secondary)
                Stepper("目标问题数：\(settings.targetQuestions)", value: $settings.targetQuestions, in: 2...12)
                Text("口音/发音未进行音素级评分，自动反馈只基于语音转写。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("岗位与模型")
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: DocumentTextImporter.supported) { result in
            do {
                let url = try result.get()
                let text = try DocumentTextImporter.read(url: url)
                if importedToResume { settings.resumeNotes = text }
                else { settings.jobDescription = text }
                importError = nil
            } catch {
                importError = error.localizedDescription
            }
        }
        .alert("导入文件失败", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("确定", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "未知错误")
        }
    }
}
