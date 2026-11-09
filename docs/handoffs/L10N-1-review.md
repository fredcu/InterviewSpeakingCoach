# L10N-1 审核

- **结论**：通过；"运行中切换立即生效"留给 Fred 手动点一次确认
- **审核方**：Claude 主会话

## 核对

- 源语言改为 zh-Hans（`developmentLanguage`、两个 Info.plist 的 `CFBundleDevelopmentRegion`）；`Localizable.xcstrings` 218 个键全部有 `en`；`InfoPlist.xcstrings` 4 个键。
- `AppLanguage` 三个选项、默认 `.system`、`zh*` → 中文其余 → 英文的纯函数，有测试。`L(_:)` 用 `LocalizedStringResource` 并设 `locale`，和规格一致。
- 根视图 `.environment(\.locale, …)`；设置页「语言」分组在「模型服务」之前，「中文」「English」用 `verbatim` 不翻译，没有多余说明文字。
- `wordDrillFeedbackPrompt` 的三个按钮名走 `L(...)`，英文 `Listen` / `Slow` / `Compare` 与单词训练页一致。
- **机制有效的证据**：这台 Mac 的系统首选语言是 `en-AU`（`defaults read -g AppleLanguages`），执行端用 `-appLanguage zh-Hans` 启动时截图是中文界面、`en` 时是英文界面。说明 `Text` 按环境 locale 查找，而不是跟系统语言。运行中切换靠同一个 `@Published` + 环境值刷新，原理上成立，但没人实际点过。
- 审核方复跑 macOS 测试（含本任务）：119 条 0 失败。
- 翻译对照表抽读了全部分组，用词一致、简短。

## 需要 Fred 做

- 在 App 里打开设置 → 语言，在「中文」和「English」之间切一次，确认各页立即变化（尤其是面试页、单词训练页里的按钮和状态文字）。

## 小问题（交给 FX-1 一起修，不算返工）

1. 英文界面里列表分隔符仍是中文顿号（如 `Unclear: sink (30%)、thing (12%)`）。
2. 「本地模型处理中…」译成 "Processing on this device…" 不对：本地模型在 Mac 的 LM Studio 上，iPhone 上看并不是"this device"。
3. EN-1 遗留：英文提示里按钮名套着中文书名号「」。

## 提醒（以后的界面检查）

macOS 上运行自己构建的 Debug 版时，它和 Fred 在用的 `/Applications/InterviewSpeakingCoach.app` 是同一个 Bundle ID，读写的是**同一个沙盒容器**（训练记录、录音、设置）。这次只是启动截图，没有操作数据。以后要在 macOS 上点界面的任务，规格里要先备份容器。
