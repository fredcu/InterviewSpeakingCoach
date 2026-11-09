# FX-1 审核

- **审核方：** Claude 主会话
- **对象：** `docs/handoffs/FX-1-completed.md` 及其产品代码改动
- **结论：** **通过**

## 核对

1. **列表分隔符**：`Views/LocalizedList.swift` 的 `joinedList` 按 `AppLanguage.current` 选「、」或 `, `，比 `ListFormatter` 短，符合规格。两处拼接（`InterviewView.swift`、`PronunciationView.swift`）都换了；剩下的 `SettingsView.swift:87` 是一句中文句子里的顿号，不是拼接列表，不改是对的。`grep 'separator: "[，、；]'` 在产品代码里已无结果。
2. **译文**：`本地模型处理中…` 的英文改为 `Waiting for the model…`，只动了这一条。
3. **提示词书名号**：`wordDrillFeedbackPrompt` 两处「」改成英文双引号，按钮名仍走 `L(...)`。`grep '「'` 在 `Services`、`ViewModels`、`Models` 里已无结果；`InterviewView.swift:168` 是中文界面文案，不在范围内。
4. **测试**：`WordDrillTests` 的断言同步更新；新测试覆盖英文 `, `、中文「、」、单元素和空数组。`EvaluatePromptSnapshotTests` 未受影响，仍通过。
5. `project.pbxproj` 只多了新文件的 6 行，是 `xcodegen generate` 的结果。

## 小问题（不返工）

- 新测试最后用 `removeObject` 恢复 `appLanguage`，同文件其他测试用的是 `defer`。断言失败时 XCTest 不会中途退出，所以不影响结果，只是写法不统一。

## 审核方实际运行

- `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-3a-review/dd-app.noindex test` → `Executed 120 tests, with 0 failures`，`** TEST SUCCEEDED **`（含 `testDisplayedListsUseTheSeparatorOfTheInterfaceLanguage`、`EvaluatePromptSnapshotTests` 三条）。
- iOS 构建没有重跑，采用执行端的结果（改动是纯 Swift 和字符串，macOS 已编译同一份代码）。
- 没有运行 App；英文界面下「识别不清」一行的实际换行没看过。
