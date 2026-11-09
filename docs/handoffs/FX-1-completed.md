# FX-1 完成报告

- **任务编号：** FX-1（三处小修：列表分隔符、一条译文、提示词里的中文书名号）
- **角色：** 实现（外部执行端）
- **基线 HEAD：** `68f2d2b feat(interview-coach): EN-1 English model feedback, L10N-1 bilingual UI, OD-3 evaluatePrompt extraction`
- **分支：** `main`
- **下一个角色：** Claude 主会话审核（`docs/handoffs/FX-1-review.md`）

## 1. 实际改动的文件

```
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Resources/Localizable.xcstrings
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Tests/WordDrillTests.swift
 M InterviewSpeakingCoach/Views/InterviewView.swift
 M InterviewSpeakingCoach/Views/PronunciationView.swift
?? InterviewSpeakingCoach/Views/LocalizedList.swift
```

`InterviewSpeakingCoach.xcodeproj/project.pbxproj` 是 `xcodegen generate` 的生成物（新增 `Views/LocalizedList.swift` 后重新生成），未手改。

## 2. 改动明细

### 2.1 列表分隔符

按要求先列出所有拼接处（`grep -rn "、" Views ViewModels Models Services`）：

| 位置 | 内容 | 处理 |
|---|---|---|
| `Views/InterviewView.swift:366` | 面试评分卡的「识别不清：sink (30%)、thing (12%)」 | 改为 `joinedList(...)` |
| `Views/PronunciationView.swift:184` | 发音练习卡的「识别不清：…」 | 改为 `joinedList(...)` |
| `Views/SettingsView.swift:87` | `Text("简历、JD 和你的回答转写会发送给 OpenAI。")` | 不是拼接列表，是一句自然语言的顿号，未改 |

实现方式选更短的那种（小函数，不用 `ListFormatter`），新增 `Views/LocalizedList.swift`：

```swift
/// Joins items shown in one line, using the Chinese enumeration comma in Chinese and ", " in English.
func joinedList(_ items: [String]) -> String {
    items.joined(separator: AppLanguage.current == .zhHans ? "、" : ", ")
}
```

改动后 `grep -rn "、" Views ViewModels Models Services` 只剩：

```
Views/SettingsView.swift:87:                Text("简历、JD 和你的回答转写会发送给 OpenAI。")
Views/LocalizedList.swift:5:    items.joined(separator: AppLanguage.current == .zhHans ? "、" : ", ")
```

### 2.2 译文

`Resources/Localizable.xcstrings` 的 `"本地模型处理中…"` → `"Waiting for the model…"`（原 `"Processing on this device…"`）。

### 2.3 提示词里的书名号

`Services/LLMClient.swift` 的 `wordDrillFeedbackPrompt`，按钮名外面的「」改为英文双引号，按钮名仍用 `L(...)` 取：

- `Suggest listening to the "\(listen)" a few times and using "\(compare)" before recording again.`
- `mention that the user can use the "\(listen)", "\(slow)" and "\(compare)" buttons.`

`grep -rn "「\|」" --include=*.swift .` 现在只剩 `Views/InterviewView.swift:168` 的一句中文界面文案（`L("准备好后点击「开始面试」。…")`），不是提示词，未改。

### 2.4 测试

`Tests/WordDrillTests.swift`：

- `testWordDrillPromptIncludesEveryInputAndLimit`、`testPromptsUseTheOnScreenButtonNamesInChinese` 的断言从「」改为英文双引号形式；后者仍断言中文界面下按钮名取到「标准音/慢速/对比」。
- 新增 `testDisplayedListsUseTheSeparatorOfTheInterfaceLanguage`：`appLanguage = en` 时 `["sink (30%)", "thing (12%)"]` → `sink (30%), thing (12%)`，单元素与空数组也覆盖；`appLanguage = zh-Hans` 时 → `sink (30%)、thing (12%)`。

`EvaluatePromptSnapshotTests` 未改：评分提示里没有按钮名，逐字快照不受影响，测试仍然通过。

## 3. 实际运行的命令和结果

1. `xcodegen generate`
   - 输出：`Created project at /Users/fredcu/Project/InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj`
2. `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-FX-1/dd.noindex test`
   - `Executed 120 tests, with 0 failures (0 unexpected)`，`** TEST SUCCEEDED **`
3. `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-FX-1/dd.noindex build`
   - `** BUILD SUCCEEDED **`（只有既有的 `All interface orientations must be supported unless the app requires full screen.` 警告）

## 4. 未验证的部分

- 没有运行 App，也没有截图（规格里说明不需要）：英文界面下「识别不清：」一行在真机 / 模拟器上的实际换行和截断没看过。
- 运行中切换语言后，已渲染的列表是否立刻换分隔符没在界面上确认（helper 与 `L()` 一样在渲染时读 `AppLanguage.current`，`RootView` 的 `.environment(\.locale, ...)` 会触发重绘；L10N-1 的运行中切换本身仍待 Fred 手动确认）。
- 没测 iPhone 真机，没测 App 内实际请求 LM Studio 时的提示词效果。

## 5. 遗留问题

- `Views/SettingsView.swift:87` 那句自然语言里的顿号保留原文，未做语言化改造；英文翻译里是正常英文句子，无顿号。
- `Views/LocalizedList.swift` 是新增文件，已通过 `xcodegen generate` 纳入工程。

## 6. 构建清理

```
$ echo '/Users/fredcu/Project-work/isc-FX-1'
/Users/fredcu/Project-work/isc-FX-1
$ du -sh /Users/fredcu/Project-work/isc-FX-1
283M	/Users/fredcu/Project-work/isc-FX-1
$ rm -rf /Users/fredcu/Project-work/isc-FX-1
$ ls -d /Users/fredcu/Project-work/isc-FX-1
ls: /Users/fredcu/Project-work/isc-FX-1: No such file or directory
```

`mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 只列出 `/Applications/InterviewSpeakingCoach.app`（Fred 在用的，不删），删了 **0 个**；再跑一次结果相同。`pgrep -x Xcode` 有输出（Xcode 在运行），因此没有动 `~/Library/Developer/Xcode/DerivedData/`。


## 7. 下一个角色

Claude 主会话审核：核对三处改动、`WordDrillTests` 的新断言与新增测试，以及 120 条测试 / iOS 构建结果；审核通过后由审核方提交。
