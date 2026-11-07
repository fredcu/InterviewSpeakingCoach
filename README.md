# Interview & Speaking Coach — Native SwiftUI MVP v0.2

**macOS + iPhone 双平台 Xcode 源代码工程（可继续开发）**，用于真实英语面试口语练习；非浏览器 App，也不依赖旧 Streamlit 版运行。

> 验证说明：源代码已做 Swift 语法解析；`.xcodeproj` 已生成并通过属性列表检查。但当前构建环境不是 macOS/Xcode，因此未完成真实 macOS/iOS 编译、真机麦克风、录音、Apple Speech 和模型连接的端到端测试。请先按下文在你的 Mac 里首次 Build/Run，并反馈 Xcode 的具体错误。

## 文件结构

```text
InterviewSpeakingCoachNative/
├─ InterviewSpeakingCoach.xcodeproj/   # 可直接双击打开，含 Mac/iOS scheme
├─ project.yml                         # XcodeGen 声明式项目生成配置
├─ generate-project.command           # 可重复生成 Xcode 工程
├─ App/                                # SwiftUI 双平台 App 入口
├─ Models/                             # Session / Answer / Review 数据结构
├─ Services/
│  ├─ LLMClient.swift                  # OpenAI-compatible API，兼容 LM Studio
│  ├─ SpeechInput.swift                # Apple Speech + 麦克风 + CAF 录音
│  ├─ SpeechOutput.swift               # AVSpeechSynthesizer + 回放
│  ├─ SessionStore.swift               # 每台设备本地 JSON/录音
│  ├─ DocumentTextImporter.swift       # TXT/MD/PDF 导入
│  └─ AppSettings.swift                # 设置 + Keychain token
├─ ViewModels/InterviewCoach.swift     # 面试状态机与追问逻辑
├─ Views/                               # 练习/岗位与模型/训练历史
├─ Support/                            # Info.plist、Mac entitlements
├─ Tests/                              # 可在 Xcode 执行的 Swift 单元测试
└─ docs/ARCHITECTURE.md, ROADMAP.md
```

## 1. 在 Mac 上运行 macOS App

1. 安装 Xcode（建议较新的正式版，支持 macOS 15/iOS 18+）。
2. 下载并解压此 ZIP，**双击 `InterviewSpeakingCoach.xcodeproj`**。
3. Xcode 左上角 Scheme 选择 `InterviewSpeakingCoach-macOS`，运行目标选择 `My Mac`。
4. 第一次运行如有签名问题，在目标 `Signing & Capabilities` 中选择自己的 Apple Development Team；修改 Bundle Identifier 以避免与其他 App 冲突。
5. 打开 [LM Studio](https://lmstudio.ai/)，加载 **MLX 格式的 Instruct 模型**，在 Developer 中启动 API server（通常为 `http://127.0.0.1:1234/v1`）。
6. App 的「岗位与模型」中点击「检查模型连接」，然后开始面试。首次录音时允许麦克风与语音识别。如果设备不支持本地 en-AU 转写，可在设置中选择允许 Apple 在线识别（会涉及录音发送到 Apple）。

**第一次跑建议**：6 道题、开启严格模拟模式、先在 Mac 练习。小模型建议先试 Qwen3 8B 的 MLX 量化 Instruct / 非 Thinking 变体；具体可用模型以 LM Studio 里显示的为准。评分生成需要模型遵守 JSON 格式，部分小模型可能失败，失败时可重试。

## 2. 在 iPhone 上运行 iOS App

1. 用 USB 或无线调试连接 iPhone 到 Mac（首次配对需信任电脑）。
2. Xcode Scheme 切换为 `InterviewSpeakingCoach-iOS`，Destination 选择你的 iPhone。
3. 在 `Signing & Capabilities` 里选自己的 Team；如果是个人开发者账号，可用 Xcode 安装到自己的真机，实际权限以账号和设备环境为准。
4. 在 Mac 的 LM Studio Developer → Server Settings 开启 **Serve on Local Network**，并**建议启用 Authentication**。获取它显示的局域网 URL，例如 `http://192.168.1.20:1234`。Mac 和 iPhone 需在同一可信 Wi-Fi。
5. iPhone App 的模型地址填写 `http://192.168.1.20:1234/v1`（请替换为你的真实 Mac 地址）；启用认证时把 token 填入「访问令牌」。
6. 点击「检查模型连接」，成功后开始练习。

⚠️ **iPhone 的 `127.0.0.1` 是 iPhone 自身，不是 Mac。** iPhone 端目前负责 SwiftUI、麦克风、语音识别、语音播放和本地记录；LLM 在 Mac 上通过 MLX 运行。iPhone 暂不支持脱离 Mac 的本地 LLM 推理。以后可接入 `mlx-swift-lm` 在支持的 iPhone 上做离线模型推理。

⚠️ **本地网络安全**：为便于开发阶段连接 HTTP 局域网服务器，Info.plist 暂时启用了宽松的 ATS 配置。仅在你信任的私有网络测试；不要把 LM Studio 服务直接暴露到公网，建议开启令牌鉴权。App Store 发布前必须收紧 ATS 到明确可信主机或启用 HTTPS。

## 3. 使用说明

- 「岗位与模型」：填写真实职位 JD 和真实简历内容（TXT/MD/PDF 可导入；DOCX 暂时先复制文本）。
- 「面试训练」：点击开始；AI 用英语问一道问题；点击开始说话，结束后提交；AI 根据回答评价并追问。
- 「严格模拟」：中途不显示详细反馈，结束后才全部呈现。
- 「训练历史」：每轮对话文本、4 维回答质量评分及 CAF 音频在**当前设备**上保存。
- 发音能力边界：**这版没有音素级发音评分**。WPM 是基于语音转写文字和时间的估算，不能当成真实流畅度或口音评分。

## 4. 可维护性与开发

- **不需要 Python、uv、Streamlit、Pipecat 才能运行这个 Native App。** 所有运行时代码是 Swift 及 Apple 系统框架。
- 开源能力通过 Apple SDK 和 LM Studio 的兼容 API 复用，不复制未经授权的第三方代码。
- `project.yml` 为长期维护的工程定义：安装 `brew install xcodegen`，运行 `./generate-project.command` 即可重新生成 `.xcodeproj`。
- 修改逻辑：`ViewModels/InterviewCoach.swift`；更换模型服务：`Services/LLMClient.swift`；录音与 ASR：`Services/SpeechInput.swift`；界面：`Views/`。
- 运行单元测试：Xcode 菜单 Product → Test (`⌘U`)；测试目标附带两套 scheme。
- 若未来要同时在 Mac/iPhone **同步记录**，需另加 CloudKit 或其他明确的同步机制；当前各自存本地。

## 5. 当前 MVP 的边界

这是按回合录音的真人面试训练工具，不是已完成的全双工实时电话式交互。下一阶段最有价值的改进是「自动识别说话结束」「AI 随机中断/追问」「更可靠的发音/时态评估」和「离线 iOS 推理」。这些在 `docs/ROADMAP.md` 中拆成开发任务。

## 6. 上游参考项目

- [MLX Swift](https://github.com/ml-explore/mlx-swift) — 可用于未来手机端 native MLX。
- [mlx-swift-lm](https://github.com/ml-explore/mlx-swift-lm) — Swift LLM 的实现参考。
- [LM Studio local server](https://lmstudio.ai/docs/developer/core/server) — 目前原生双端共享的推理接口。
- [DeepInterview](https://github.com/ngoanpv/DeepInterview) — 面试追问思路参考（本项目未复制其代码）。

本项目代码为 MIT License；模型、运行器与上游框架有各自许可证。
