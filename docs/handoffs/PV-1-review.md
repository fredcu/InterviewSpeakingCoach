# PV-1 审核

- **结论**：通过（首次提交，无返工）
- **审核方**：Claude 主会话
- **基线**：`f3f85a0`

## 核对

- 规格 2.3–2.6 逐条对过代码：`provider` / `openAIModelID` / `openAIKey`（Keychain 账号 `openai-api-key`）/ `openAIConsent`；`KeychainSecret` 默认账号仍是 `local-model-api-key`，旧令牌不受影响；OpenAI 地址是常量。
- 请求体：`.local` 仍发 `temperature 0.35` + `max_tokens 3000`；`.openAI` 只发 `max_completion_tokens 3000`。空模型 ID 不发任何请求；401、截断两条错误文字与规格一致。
- `UsageLog` 只写数字，不写文本和 key；坏行跳过；按本地日历合计，测试用悉尼时区覆盖跨零点。
- 同意逻辑是纯函数 `ProviderSwitch.decide`，设置界面「取消」后分段选择器回到原 provider（binding 取值来自 `settings.provider`）。
- 设置界面文字只有规格列出的那些，本地分支原样保留。
- 其他调用方（`InterviewCoach`、`WordDrillCoach`、`PronunciationCoach`）未改，`checkConnection` 仍只在本地分支使用，没有遗漏的 provider 分流点。
- 审核方自己复跑：`xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-review/dd.noindex test` → `** TEST SUCCEEDED **`，108 条 0 失败。已删除该目录。

## 小问题（不阻塞，不返工）

1. `Models/InterviewModels.swift` 的 `CompletionResult` 已无调用方，下次动该文件时顺手删。
2. `UsageLog.append` 是 seek + write，两个请求同时完成时理论上可能交错；单用户顺序练习下不会发生，不处理。
3. `ProviderSwitch.decide` 的 `current` 参数没用上，无害。

## 仍待验证（Fred）

- 用真实 OpenAI key 试一次：模型 ID 由 Fred 填；确认请求被接受、`usage` 与缓存 token 记进「今日 tokens」。某个模型若拒绝 `max_completion_tokens`，把报错告诉审核方。
- 设置界面的分段选择器和确认框在 iPhone 上的排版没人看过。
