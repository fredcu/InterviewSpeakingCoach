# PV-1 完成报告

- **任务**：PV-1 模型服务增加 OpenAI（与本地 LM Studio 二选一）、token 用量记录
- **角色**：外部执行端（实现）；审核为 Claude 主会话
- **基线 HEAD**：`f3f85a0 docs(interview-coach): OD-1 rules, models not bundled and MLX only`
- **分支**：`main`

## 实际改动的文件

```
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Services/AppSettings.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Views/SettingsView.swift
 M InterviewSpeakingCoach/docs/ARCHITECTURE.md
?? InterviewSpeakingCoach/Services/UsageLog.swift
?? InterviewSpeakingCoach/Tests/ProviderTests.swift
```

`project.pbxproj` 由 `xcodegen generate` 重新生成（新增两个文件），未手改。`docs/handoffs/PV-1-completed.md` 即本文件，写在上面那次 `git status` 之后，所以不在输出里。

### 要点

- `AppSettings`：新增 `provider`（`ModelProvider { local, openAI }`，UserDefaults 键 `provider`，默认 `.local`）、`openAIModelID`（默认空）、`openAIKey`（Keychain 账号 `openai-api-key`）、`openAIConsent`（默认 false）。`KeychainSecret.read/store` 增加 `account` 参数，默认仍是 `local-model-api-key`，现有令牌不受影响，无迁移。
- 额外加了一处规格外但必要的小改动：`AppSettings.init(defaults: UserDefaults = .standard)`，供测试用独立 suite，避免测试写入 Fred 的真实设置。默认行为不变。
- 同意逻辑抽成纯函数 `ProviderSwitch.decide(current:requested:consent:)`，返回 `.switchTo` 或 `.needsConsent`；`SettingsView` 用它弹出「发送到 OpenAI？」确认框。
- `LLMConfiguration`：新增 `provider` 字段与测试用 `init(provider:serverURL:modelID:token:jobTitle:jobDescription:resumeNotes:)`；`init(from:)` 按 provider 取地址/模型/key，调用方（`InterviewCoach`、`WordDrillCoach`、`PronunciationCoach`）未改。OpenAI 地址是常量 `LLMConfiguration.openAIBaseURL = "https://api.openai.com/v1"`。
- `LLMClient`：新增 `session: URLSession = .shared`（所有请求都走它）、`usageLogURL: URL?`（默认 nil 表示默认路径，测试注入临时文件）、`enum LLMTask`，`complete(system:user:task:)`。`.local` 请求体保持 `temperature: 0.35` + `max_tokens: 3000`；`.openAI` 只发 `max_completion_tokens: 3000`。
- 错误：OpenAI 空模型 ID 不发任何请求，抛「请填写 OpenAI 模型 ID」；401 抛「OpenAI API Key 无效或没填」；`finish_reason == "length"` 且内容为空抛「输出被长度上限截断，请换一个模型。」。
- `connectivityCheck()`：`.openAI` 请求 `GET /models`，返回「已连接 OpenAI」，`modelID` 非空时追加「；模型可用」或「；未找到该模型」；`.local` 文案未变。
- `UsageLog`：Application Support/`InterviewSpeakingCoach`/`usage-log.jsonl` 追加写，一行一条 JSON（`time` ISO 8601、`provider`、`model`、`task`、`promptTokens`、`cachedTokens`、`completionTokens`），不记文本、不记 key；坏行跳过；`today(provider:fileURL:calendar:now:)` 按本地日历合计。
- 响应解析改用 `LLMClient.swift` 里的私有 `ChatCompletionResponse`（带 `finish_reason`、`usage`）。`Models/InterviewModels.swift` 里的 `CompletionResult` 现在没有调用方；该文件不在允许改动路径内，所以保留未删。
- `SettingsView`：第一个分组改名「模型服务」，顶部是「本地 / OpenAI」分段选择器；本地分支控件和说明原样；OpenAI 分支为 `SecureField`「API Key」、`TextField`「模型 ID」、按钮「检查连接」、状态文字、`HStack`「今日 tokens」+「输入 N（缓存 M）· 输出 K」。「检查连接」在 `SettingsView` 内直接调 `LLMClient`（`ViewModels/InterviewCoach.swift` 不在允许改动路径内）；视图出现和检查后刷新今日 tokens。
- `docs/ARCHITECTURE.md`：只改「Model API contract」一节。

## 实际运行的命令和结果

1. `git -C /Users/fredcu/Project log --oneline -1` → `f3f85a0 ...`；`git branch --show-current` → `main`；开工时 `git status --short InterviewSpeakingCoach` 无输出。
2. `cd /Users/fredcu/Project/InterviewSpeakingCoach && xcodegen generate` → `Created project at .../InterviewSpeakingCoach.xcodeproj`。
3. `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-PV-1/dd.noindex test`
   → `** TEST SUCCEEDED **`，`Executed 105 tests, with 0 failures`，其中 `ProviderTests` 10 条全过、已有测试无回归。
4. `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-PV-1/dd.noindex build`
   → `** BUILD SUCCEEDED **`。

`Tests/ProviderTests.swift` 覆盖：`.openAI` 请求体含 `max_completion_tokens`、不含 `temperature`/`max_tokens`、`Authorization: Bearer`、URL 为 `https://api.openai.com/v1/chat/completions`；`.local` 仍是 `temperature 0.35`/`max_tokens 3000`；`.openAI` 空模型 ID 不发请求（`StubURLProtocol.requests.count == 0`）；401 与截断的错误文字；`usage` 解析（含 `cached_tokens`、无 `cached_tokens`、无 `usage` 三种）与 `UsageLog` 写入读回、坏行跳过、跨零点按天分开；`LLMConfiguration` 按 provider 取值；`ProviderSwitch` 未同意不能切换；本地模型列表文案不回归。

## 未验证的部分

- **没有用真实 OpenAI key 调用过**（也没有 key）。真实请求的行为（模型 ID 校验、`usage` 字段实际形态、缓存 token）留给审核方和 Fred 用真实 key 验证。
- 没有实际点击过 `SettingsView` 的新界面（只在 macOS 编译 + 单元测试层面验证）；未在 iPhone 上看过分段选择器与确认框排版。
- 未验证 OpenAI 各模型对 `max_completion_tokens` 的兼容性差异（例如某些旧模型不接受该字段）。
- 未验证 Keychain 新账号 `openai-api-key` 在 iOS 上的实际读写（只在 macOS 测试宿主里间接跑过 `read`）。

## 遗留问题

- `Models/InterviewModels.swift` 的 `CompletionResult` 已无调用方；按「只改允许路径」的要求没删，建议下批连同 `ChatCompletionResponse` 一起收敛。
- `SettingsView` 的「检查连接」没走 `InterviewCoach.connectionStatus`，因为 `ViewModels/` 不在本任务允许路径；若审核方希望统一，可下批把 `checkConnection` 扩展为按 provider 分流。
- `temperature` 按规格对 OpenAI 不发送；若 Fred 觉得输出发散，再单独加。

## 下一个角色

Claude 主会话审核 `docs/handoffs/PV-1-review.md`。

## 构建清理

- 删除（先打印后删除）：`/Users/fredcu/Project-work/isc-PV-1/dd.noindex`（283 MB）。
- `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 之后只剩 `/Applications/InterviewSpeakingCoach.app`（Fred 在用，未删）；`OnDeviceEval` 无残留副本。
- `~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-gapxmkpigihosjgxsdfixdgrlazx` 未删：`pgrep -x Xcode` 有输出（Xcode 正在运行）。
