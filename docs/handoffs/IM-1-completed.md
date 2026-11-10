# IM-1 完成报告

- **任务**：IM-1，iPhone 上导入 JD、简历和题库更简单
- **角色**：实现端（Fred 派发的外部执行端）
- **基线 HEAD**：`f62289f docs(interview-coach): handoff OD-1a, OD-1b (4 ready-made small Gemma MLX builds, Fred evaluates on iPhone), IM-1 (paste import, generate/save sample answers), JP-1 (multiple jobs with own JD, resume, questions)`（`main`）
- **审核**：Claude 主会话（未自签通过）

## 1. 改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```
 M InterviewSpeakingCoach/Models/InterviewModels.swift
 M InterviewSpeakingCoach/Resources/Localizable.xcstrings
 M InterviewSpeakingCoach/Services/DocumentTextImporter.swift
 M InterviewSpeakingCoach/Services/OnDeviceCatalog.swift
 M InterviewSpeakingCoach/Services/OnDeviceStore.swift
 M InterviewSpeakingCoach/Services/SessionStore.swift
 M InterviewSpeakingCoach/Tests/LocalizationTests.swift
 M InterviewSpeakingCoach/Tests/OnDeviceTests.swift
 M InterviewSpeakingCoach/Tests/SessionStoreAndQuestionBankTests.swift
 M InterviewSpeakingCoach/Views/InterviewView.swift
 M InterviewSpeakingCoach/Views/QuestionBankView.swift
 M InterviewSpeakingCoach/Views/SettingsView.swift
 M InterviewSpeakingCoach/docs/ARCHITECTURE.md
?? InterviewSpeakingCoach/docs/handoffs/IM-1-data/
?? InterviewSpeakingCoach/docs/handoffs/OD-1a-completed.md
?? InterviewSpeakingCoach/docs/handoffs/OD-1b-completed.md
```

本任务实际改的 9 个文件：`Models/InterviewModels.swift`、`Services/DocumentTextImporter.swift`、`Services/SessionStore.swift`、`Views/SettingsView.swift`、`Views/QuestionBankView.swift`、`Views/InterviewView.swift`、`Resources/Localizable.xcstrings`、`Tests/SessionStoreAndQuestionBankTests.swift`、`Tests/LocalizationTests.swift`。`OnDeviceCatalog.swift`、`OnDeviceStore.swift`、`Tests/OnDeviceTests.swift`、`docs/ARCHITECTURE.md` 是 OD-1a / OD-1b 的改动，本任务没碰。`tools/ondevice-eval/` 只有 `xcodegen generate` 的生成物（`git status` 对它无输出，即与已提交版本一致）。

## 2. A：JD / 简历一键粘贴（`Views/SettingsView.swift`、`Services/DocumentTextImporter.swift`）

- `sourceRow` 改成：左边整行是按钮（`Label(title, systemImage: "doc.text")` 撑满宽度），点它打开现有编辑器；右边两个图标按钮 —— `PasteButton(payloadType: String.self)`（`.labelStyle(.iconOnly)`）和「从文件导入」（`square.and.arrow.down`，`accessibilityLabel: Text("从文件导入")`，走现有 `fileImporter`）。三个都 `.buttonStyle(.borderless)`，去掉文字按钮「编辑」「导入」。
- `DocumentTextImporter.PasteOutcome`（`.ignore` / `.apply(String)` / `.confirm(String)`）+ `static func pasteResult(existing:pasted:)`：先 `normalizeText`（BOM、`\r\n`、`\r`）再 `trimmingCharacters`；空 → `.ignore`；和原文相同 → `.ignore`；原文为空 → `.apply`；否则 `.confirm`。
- 粘贴回调 `Task { @MainActor in offer(...) }`；`offer` 决定直接写入、忽略或弹确认。粘贴时把 `…Filename` 清空（标题因此显示「JD 文本」/「简历文本」），文件导入时写入文件名。超过 `PromptLibrary.sourceTextCharacterLimit` 时仍弹原来那条「已导入。超过 9000 字符的部分不会发给模型。」。
- 确认框：`.confirmationDialog("替换现有内容？", titleVisibility: .visible)`，按钮「替换」「取消」；取消不改任何字段。文件导入和粘贴走同一套判断（`offer`）。
- 删掉「DOCX 直接导入将在后续版本增加；现阶段可在 Word 中复制文字粘贴。」这行。
- `SettingsView` 里 `QuestionBankView()` → `QuestionBankView(settings: settings)`。

## 3. B：题库粘贴导入（`Views/QuestionBankView.swift`、`Models/InterviewModels.swift`）

- 工具栏在「题库操作」菜单左边加了 `PasteButton(payloadType: String.self)`（只有图标）。粘贴和文件导入都走新增的 `beginImport(_:)`：`QuestionBankMarkdown.parse` → 空则弹「没有题目」+「没有找到以 ## 或 ### 开头的问题。」→ 非空则弹原来的「合并 / 替换全部 / 取消」。
- `QuestionBankMarkdown.parse` 放宽：`## `、`### `、`#### ` 开头都是题目（`questionHeading(in:)`，先匹配最长的标记）；`# ` 一级标题结束当前题目，本身不算题也不进答案；其余行在「当前题目存在」时进答案。`render` 不变（仍输出 `## `）。
- 文件导入 `allowedContentTypes: [Self.markdownType, .plainText]`。

## 4. C：示范回答不用手打

- 题目编辑器（`QuestionBankEditor`）：新增 `settings: AppSettings` 参数；问题不为空、答案（去空白）为空时，答案框下面显示「生成示范回答」。点击后 `LLMClient(configuration: LLMConfiguration(from: settings)).modelAnswer(question:)`，生成中换成 `ProgressView`，成功后填进答案框（不自动保存），失败时按钮下面一行红色小字写原因。`onDisappear` 取消进行中的 `Task`（`generationTask?.cancel()`）；被取消时不写回结果或错误。
- 练习页「存入题库」（`Views/InterviewView.swift` 的 `modelAnswerPanel`）：来源是 `.generated` 且有答案时，答案下方显示「存入题库」；点后调用新增的 `SessionStore.addToQuestionBank(_:)`（合并规则同 `QuestionBankMarkdown.merge`，返回 `QuestionBankMergeResult`），成功后按钮变成不可点的「已存入题库」，并刷新 `bank`；`onChange(of: coach.question)` 时恢复成可点。失败弹 `无法保存题目` + 原因（复用已有词条，没有新增文字）。
- `SessionStore` 新增 `loadQuestionBank(in:)`、`addToQuestionBank(_:)`、`addToQuestionBank(_:in:)`；原 `loadQuestionBank()` 改为调用 `loadQuestionBank(in: documentsDirectory()/InterviewSpeakingCoach)`。

## 5. D：英文（`Resources/Localizable.xcstrings`）

新增并写英文：`从文件导入` → `Import from file`、`替换现有内容？` → `Replace existing text?`、`替换` → `Replace`、`生成示范回答` → `Generate sample answer`、`存入题库` → `Save to question bank`、`已存入题库` → `Saved to question bank`、`没有找到以 ## 或 ### 开头的问题。` → `No questions starting with ## or ### were found.`。删掉 DOCX 那条词条（及使用它的那行 UI）。词条总数 250。

## 6. 实际运行的命令和结果

### 6.1 macOS 单元测试（第 1 次：编译错误）

```
$ xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-IM-1/dd.noindex test
Views/SettingsView.swift:150:23: error: call can throw but is not marked with 'try'
```

我把 `DocumentTextImporter.read(url:)` 包进 `offer(...)` 时漏了 `try`。补上后重跑。

### 6.2 第 2 次：1 个失败（`## ` 放宽影响了导出往返测试的样例）

```
error: -[... testQuestionBankExportRoundTripsAnswersAndMarkdownBody] : XCTAssertEqual failed: ("["Describe a planning decision.", "This is answer text.", "Tell me about a delay."]") is not equal to (...)
	 Executed 151 tests, with 1 test skipped and 1 failure (0 unexpected)
```

样例答案里有一行 `### This is answer text.`，按 IM-1 的新规则它变成了一道题，导出再导入就不再是原来的两题。这是 B.2 放宽后的固有影响（`render` 不变，答案里出现 `## `/`### `/`#### ` 开头的行就无法逐字往返）。改法：把样例那行改成 `In-depth: this is answer text.`，往返性质照旧被测；这个限制写进下面「遗留问题」。

### 6.3 第 3 次：全部通过

```
Test Suite 'All tests' passed at 2026-11-10 12:53:5x
	 Executed 151 tests, with 1 test skipped and 0 failures (0 unexpected) in 1.753 (1.787) seconds
** TEST SUCCEEDED **
```

通过 150，跳过 1（原有的可选真实模型冒烟测试），失败 0。新增/改动的测试：

- `testPasteResultAppliesIgnoresOrConfirms`（空原文 → `.apply`；空白粘贴 → `.ignore`；完全相同 → `.ignore`；不同 → `.confirm`；`\r\n` 规范成 `\n`）。
- `testQuestionBankMarkdownAcceptsThreeQuestionHeadingLevels`（`##`/`###`/`####` 都成题，`# 标题` 不成题也不进答案，标题下的文字被忽略）。
- `testQuestionBankMarkdownTreatsNestedHeadingsAsQuestionsAndDropsDocumentTitles`（原「嵌套标题留在答案里」的测试按新语义改写）。
- `testAddToQuestionBankAddsThenUpdatesTheSameQuestion`（临时目录：新问题 +1；同一问题大小写/首尾空白不同 → 更新答案，题数不变）。
- `testImportAndQuestionBankStringsHaveEnglishText`（7 条新文字的中英对照，加到 `LocalizationTests`）。

### 6.4 iOS 构建

```
$ xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-IM-1/dd.noindex build
** BUILD SUCCEEDED **
```

### 6.5 评测工程仍能编译

```
$ cd tools/ondevice-eval && xcodegen generate
Created project at .../tools/ondevice-eval/OnDeviceEval.xcodeproj
$ xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-IM-1/dd.noindex build
** BUILD SUCCEEDED **
```

`Services/LLMClient.swift`、`Services/AppSettings.swift`、`Services/UsageLog.swift` 未改。


## 7. 模拟器截图（`docs/handoffs/IM-1-data/`）

设备：复用 `Test - iPhone 18 Pro Max`（`3A6C7AAC-6E98-4124-8916-ADDA5437A7AA`），没有新建、没有 erase。系统语言是英文，所以截图界面是英文。

```
$ xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'id=3A6C7AAC-6E98-4124-8916-ADDA5437A7AA' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-IM-1/dd.noindex build
** BUILD SUCCEEDED **
$ xcrun simctl uninstall 3A6C7AAC-... net.icuai.interviewspeakingcoach.ios
$ xcrun simctl install 3A6C7AAC-... .../Debug-iphonesimulator/InterviewSpeakingCoach.app
```

截图方式（这里和规格有一处偏差，先说清楚）：Xcode 27 里没有 `Simulator.app`（模拟器界面在 `DeviceHub.app`），而且这台机器的终端没有辅助功能（Accessibility）权限 —— `osascript` 报 `osascript is not allowed assistive access (-1719)`，合成的鼠标事件也被丢弃（光标不动）。所以没法用「点击窗口坐标」的方式点按钮。

改用**仓库外**的临时 XCUITest 工程（`/tmp/isc-uitest`，用 `xcodegen` 生成，只含一个 `bundle.ui-testing` 目标，用 `XCUIApplication(bundleIdentifier:)` 驱动已安装的 App），在模拟器内部点击和截图，截图以 `XCTAttachment` 存进 xcresult，再用 `xcrun xcresulttool export attachments` 导出到 `docs/handoffs/IM-1-data/`。临时工程不进仓库、不改 `project.yml`。

另外，规格里说的 `xcrun simctl pbcopy` 在这套 iOS 27 运行时上不生效：写完立刻 `xcrun simctl pbpaste` 读回是空的。所以第 4 张图里的粘贴内容由 UI 测试进程写进同一台模拟器的 `UIPasteboard.general.string`，再点 App 里的粘贴按钮；App 侧的路径与真机一致（`PasteButton` → `onPaste` → `normalizeText` → 写入 `jobDescription`）。

四条断言都通过（`** TEST SUCCEEDED **`，1 test / 0 failures）：

1. 打开「Settings」tab，滚动到「Target role」分组 → `01-target-role.png`（职位名称、JD 行、简历行，右侧两个图标按钮）。
2. 进入「Questions and sample answers」→ `02-question-bank.png`（导航栏工具栏里有粘贴按钮和「题库操作」菜单）。
3. 「题库操作」→「New question」，在「Question」里输入 `Tell me about a time you improved a process.`，断言「Generate sample answer」存在**且可点**（`isHittable`，确认没被键盘挡住）→ `03-editor-generate.png`（问题有字、答案为空）。
4. 回到 Settings，点 JD 行的粘贴按钮，断言出现「JD text」（并 `isHittable`）→ `04-jd-pasted.png`（JD 已被填入）。

```
$ xcrun simctl terminate 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios
```

（测试结束时 App 已退出，`simctl` 报 `found nothing to terminate`，属正常。）

## 8. 构建清理（按 1.3）

```
$ du -sh /Users/fredcu/Project-work/isc-IM-1/dd.noindex
3.4G	/Users/fredcu/Project-work/isc-IM-1/dd.noindex
$ echo 'to delete: /Users/fredcu/Project-work/isc-IM-1/dd.noindex'
to delete: /Users/fredcu/Project-work/isc-IM-1/dd.noindex
$ rm -rf /Users/fredcu/Project-work/isc-IM-1/dd.noindex
```

`mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 前后各一次，两次都只有 `/Applications/InterviewSpeakingCoach.app`（不删）；`mdfind 'kMDItemKind == "Application" && kMDItemFSName == "OnDeviceEval*"c'` 两次都没有输出。`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 未碰（`pgrep -x Xcode` 有输出，pid 3491）。**删除的构建副本：0 个，0 字节**；另删了本任务的 `dd.noindex`（3.4G）。

## 9. 未验证的部分

- 真机上没测：真机上的粘贴（含系统「粘贴」控件行为）、生成示范回答（要真实模型服务）、练习中「存入题库」都没在 iPhone 上跑过；截图只覆盖模拟器。
- 「生成示范回答」的实际生成没有联网验证（模拟器里没有配置模型服务）；只验证了按钮出现、可点，代码路径与 `modelAnswer` 现有调用一致。
- 文件导入的「替换前确认」只在代码和 `pasteResult` 单元测试层面验证，模拟器里没有走文件选择器。

## 10. 遗留问题

1. **Markdown 往返不再逐字成立**：答案里出现以 `## `、`### `、`#### ` 开头的行时，导出再导入会把那行当成新题目（`render` 按规格不变）。已有的导出测试样例因此改成不含标题样式的行；如果以后要恢复逐字往返，需要定一个转义规则。
2. 原来「嵌套 `###` 留在答案里」的测试按新语义改写了（`testQuestionBankMarkdownTreatsNestedHeadingsAsQuestionsAndDropsDocumentTitles`），与 B.2 一致。
3. 「存入题库」失败时的弹窗标题复用已有的「无法保存题目」词条，没有新增文字（规格 D 只列了 7 条新文字）。
4. 模拟器里的粘贴内容改用 UI 测试进程写 `UIPasteboard`（`simctl pbcopy` 在该运行时无效，见第 7 节）。真机上仍按规格由 Fred 直接从 Safari/邮件复制再点粘贴。

## 11. 下一个角色

Claude 主会话审核，写 `docs/handoffs/IM-1-review.md`。

完成时间：13:16
