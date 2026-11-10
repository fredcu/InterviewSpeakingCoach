# JP-1 完成报告

- **任务**：JP-1，多个岗位，切换时 JD、简历、题目一起换
- **角色**：实现端（Fred 派发的外部执行端）
- **基线 HEAD**：`f62289f docs(interview-coach): handoff OD-1a, OD-1b (4 ready-made small Gemma MLX builds, Fred evaluates on iPhone), IM-1 (paste import, generate/save sample answers), JP-1 (multiple jobs with own JD, resume, questions)`（`main`）
- **审核**：Claude 主会话（未自签通过）

## 1. 改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```
 M InterviewSpeakingCoach/App/InterviewSpeakingCoachApp.swift
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Models/InterviewModels.swift
 M InterviewSpeakingCoach/Resources/Localizable.xcstrings
 M InterviewSpeakingCoach/Services/AppSettings.swift
 M InterviewSpeakingCoach/Services/DocumentTextImporter.swift
 M InterviewSpeakingCoach/Services/OnDeviceCatalog.swift
 M InterviewSpeakingCoach/Services/OnDeviceStore.swift
 M InterviewSpeakingCoach/Services/SessionStore.swift
 M InterviewSpeakingCoach/Tests/LocalizationTests.swift
 M InterviewSpeakingCoach/Tests/OnDeviceTests.swift
 M InterviewSpeakingCoach/Tests/SessionStoreAndQuestionBankTests.swift
 M InterviewSpeakingCoach/ViewModels/InterviewCoach.swift
 M InterviewSpeakingCoach/ViewModels/PronunciationCoach.swift
 M InterviewSpeakingCoach/ViewModels/WordDrillCoach.swift
 M InterviewSpeakingCoach/Views/InterviewView.swift
 M InterviewSpeakingCoach/Views/QuestionBankView.swift
 M InterviewSpeakingCoach/Views/QuestionPickerView.swift
 M InterviewSpeakingCoach/Views/SettingsView.swift
 M InterviewSpeakingCoach/docs/ARCHITECTURE.md
?? InterviewSpeakingCoach/Services/JobStore.swift
?? InterviewSpeakingCoach/Tests/JobStoreTests.swift
?? InterviewSpeakingCoach/ViewModels/JobsModel.swift
?? InterviewSpeakingCoach/docs/handoffs/IM-1-completed.md
?? InterviewSpeakingCoach/docs/handoffs/IM-1-data/
?? InterviewSpeakingCoach/docs/handoffs/JP-1-data/
?? InterviewSpeakingCoach/docs/handoffs/OD-1a-completed.md
?? InterviewSpeakingCoach/docs/handoffs/OD-1b-completed.md
```

（`project.pbxproj` 的变化来自 `xcodegen generate`。）

本任务新增：`Services/JobStore.swift`、`ViewModels/JobsModel.swift`、`Tests/JobStoreTests.swift`。本任务修改：`Services/AppSettings.swift`（只加 `activeJobID`）、`Services/SessionStore.swift`（`loadQuestionBank(in:)` 拆分）、`Models/InterviewModels.swift`（`jobID`）、`ViewModels/InterviewCoach.swift`、`ViewModels/PronunciationCoach.swift`、`ViewModels/WordDrillCoach.swift`、`App/InterviewSpeakingCoachApp.swift`、`Views/SettingsView.swift`、`Views/QuestionBankView.swift`、`Views/QuestionPickerView.swift`、`Views/InterviewView.swift`、`Resources/Localizable.xcstrings`、`docs/ARCHITECTURE.md`、`Tests/LocalizationTests.swift`、`InterviewSpeakingCoach.xcodeproj/project.pbxproj`（生成物）、`docs/handoffs/JP-1-completed.md`、`docs/handoffs/JP-1-data/`。

`Services/LLMClient.swift`、`Services/UsageLog.swift`、`tools/ondevice-eval/` 未改。

## 2. 数据

1. `Services/JobStore.swift`
   - `struct JobProfile: Codable, Identifiable, Equatable`：`id`、`title`、`jobDescription`、`jobDescriptionFilename`、`resumeNotes`、`resumeNotesFilename`、`questions: [QuestionBankItem]`、`createdAt`。
   - 存在 `Documents/InterviewSpeakingCoach/InterviewSpeakingCoach/Jobs.json`（和 `QuestionBank.json` 同一目录；注意 `SessionStore.documentsDirectory()` 本身已经带一层 `InterviewSpeakingCoach`），原子写入，`load(in:)` / `save(_:in:)` 都带 `in root: URL`。
   - `combinedQuestions(job:general:)`：本岗位题在前、通用题在后；同一问题（去首尾空白、不分大小写）只留本岗位那条。
   - `loadPracticeQuestions(activeJobID:in:)` / `loadPracticeQuestions(activeJobID:)`：读 `Jobs.json` + `QuestionBank.json` 后合并。
2. `QuestionBank.json` 不动，它就是通用题。
3. `AppSettings` 只加了 `activeJobID: String`（UserDefaults，默认空）；没有引用 `JobProfile` 或任何新类型。`jobTitle` / `jobDescription` / `jobDescriptionFilename` / `resumeNotes` / `resumeNotesFilename` 保留，作为当前岗位的工作副本。
4. `InterviewSession` 加 `jobID: UUID? = nil`（旧 JSON 没有这个字段也能解码）。

## 3. 同步（`ViewModels/JobsModel.swift`）

- `@MainActor final class JobsModel: ObservableObject`，`@Published private(set) var jobs: [JobProfile]`；在 App 入口创建一次（`_jobs = StateObject(wrappedValue: JobsModel(settings: settings))`），经 `.environmentObject(jobs)` 传下去，做法同 `OnDeviceModels`。
- 迁移：`Jobs.json` 不存在 → 用 `AppSettings` 现有五个字段建第一个岗位（`questions` 为空），设 `activeJobID` 并保存；已存在就不迁移。`activeJobID` 为空或找不到 → 设成第一个岗位并把它的字段写进 `AppSettings`；有效 id 时**不覆盖**设置（它们是工作副本）。
- 写回：监听 `settings.$jobTitle` / `$jobDescription` / `$jobDescriptionFilename` / `$resumeNotes` / `$resumeNotesFilename`（`MergeMany`，`dropFirst` 避免初始化时立即写），变化 0.5 秒后 `flush()`；App 进入后台（`scenePhase == .background`）、`select`、`addJob`、`delete` 前都立即 `flush()`。
- `select(_:)`：先 `flush()` → 设 `activeJobID` → 把目标岗位五个字段写进 `AppSettings`（顺序按规定，先改 id 让写回落在新岗位上）。
- `addJob()`：标题 `L("新岗位")`、其余空、追加到末尾并切换过去。
- `delete(_:)`：只剩一个时拒绝；删当前岗位时切到剩下的第一个并更新设置；不删练习记录。
- 本岗位题目：`questions(for:)`、`setQuestions(_:for:)`、`addToActiveJobQuestions(_:)`（存入题库用，规则同 `QuestionBankMarkdown.merge`）。

## 4. 用到题库的地方

- 一律改用「本岗位题 + 通用题」合并后的列表（`JobStore.loadPracticeQuestions(activeJobID:)`）：`InterviewCoach.start` 里的 `bankQuestions`、`InterviewView` 的选题与 `bank`、`PronunciationCoach` 的三处取句、`WordDrillCoach.loadQuestionSentences`。
- `QuestionPickerView`：改成 `jobItems` / `generalItems` 两个参数，分两组显示（`L("本岗位")` 在上、`L("通用")` 在下），某一组为空就不显示这一组；「全选 / 全不选」按两组之和算，开始后的顺序是本岗位在前。
- IM-1 的「存入题库」改为 `jobs.addToActiveJobQuestions(...)`，存进当前岗位；通用题不变。
- 切换岗位时 `InterviewView` 的 `.onChange(of: settings.activeJobID)` 调 `coach.clearModelAnswerCache()`（`InterviewCoach` 新增该方法，同时清掉 `generatingAnswerFor`）并重新读题目。

## 5. 界面

- **「岗位与模型」→「目标岗位」**：第一行 `Picker("当前岗位")`（`.menu`，列出所有岗位标题，选中即 `select`）；下面照旧是职位名称、JD 一行、简历一行（IM-1 的粘贴和导入）；再下面「新增岗位」和「删除此岗位」（`role: .destructive`，只剩一个岗位时不显示）。删除前 `.alert("删除「\(title)」？")`，按钮「删除」「取消」。
- **「题库」分组**：原来的「题目与示范回答」换成两行导航「本岗位题目」「通用题目」，都进 `QuestionBankView`，新增参数 `jobs` 与 `scope: QuestionBankScope`（`.job` 读写 `JobsModel`，`.general` 读写 `QuestionBank.json`），导航标题就是这两个名字；IM-1 的粘贴导入、生成示范回答、导入导出两边都有。
- **面试训练页顶部**：岗位数 ≥ 2 时标题变成 `Menu`（标题文字 + `chevron.down`，菜单里当前岗位打 ✓，选中即 `jobs.select`），`phase` 不是 `.idle` / `.finished` 时 `.disabled(true)`；只有 1 个岗位时照旧纯文字。
- 训练历史不加筛选（每行本来就有 `jobTitle`）；发音练习和单词卡不按岗位区分。

## 6. 英文（`Resources/Localizable.xcstrings`）

`当前岗位` → `Current job`、`新增岗位` → `New job`、`新岗位` → `New job`、`删除此岗位` → `Delete this job`、`删除「%@」？` → `Delete "%@"?`、`本岗位题目` → `Questions for this job`、`通用题目` → `General questions`、`本岗位` → `This job`、`通用` → `General`；删掉不再使用的 `题目与示范回答`。词条总数 258。

## 7. 实际运行的命令和结果

### 7.1 macOS 单元测试（第 1 次：编译错误）

```
$ xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-JP-1/dd.noindex test
Tests/JobStoreTests.swift:184:21: error: call can throw but is not marked with 'try'
Tests/JobStoreTests.swift:190:23: error: call can throw but is not marked with 'try'
```

我在测试里调用 `model.addToActiveJobQuestions(...)` 时漏了 `try`（该函数会抛 `JobStore.save` 的错误）。补上后重跑。

### 7.2 第 2 次：全部通过

```
$ xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-JP-1/dd.noindex test
	 Executed 161 tests, with 1 test skipped and 0 failures (0 unexpected) in 1.728 (1.776) seconds
** TEST SUCCEEDED **
```

IM-1 结束时是 151 个，本任务新增 10 个（`JobStoreTests` 8 个 + `JobsModelWriteTests` 4 个 + `InterviewSessionJobTests` 1 个，其中 `JobsModel` 两条共用夹具）。通过 160，跳过 1（原有的可选真实模型冒烟测试），失败 0。

新增测试覆盖：

1. 迁移：没有 `Jobs.json` → 建 1 个岗位、五个字段与原设置一致、`activeJobID` 指向它、`questions` 为空、`QuestionBank.json` 不变；再启动一次不重复建；`activeJobID` 找不到 → 落到第一个岗位并回写设置。
2. `combinedQuestions`：本岗位在前；同一问题（大小写、首尾空白不同）只留本岗位那条；两边都空 → 空；`loadPracticeQuestions` 同时读两个文件。
3. 写回：`flush()` 只改当前岗位。
4. 切换：A 的未写回修改在切到 B 前被保存；切到 B 后设置是 B 的；切回 A，A 的修改还在。
5. 删除：只剩一个时拒绝；删当前岗位 → 切到剩下的第一个，设置随之更新。
6. `InterviewSession`：带 `jobID` 往返；没有 `jobID` 的旧 JSON 能解码且 `jobID` 为 nil。
7. 「存入题库」进当前岗位，通用题不变；同一问题再次存入只更新答案。
8. 英文：`testJobStringsHaveEnglishText` 覆盖 9 条新文字。

### 7.3 iOS 构建

```
$ xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-JP-1/dd.noindex build
** BUILD SUCCEEDED **
```

### 7.4 评测工程仍能编译

```
$ cd tools/ondevice-eval && xcodegen generate
$ xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-JP-1/dd.noindex build
** BUILD SUCCEEDED **
```

`Models/` 里没有引用 `JobProfile` / `JobsModel`，`AppSettings` 只多了一个 `String`，所以评测工程（它直接编译 `Models/` 和 `AppSettings.swift`）照常编译。


## 8. 模拟器截图（`docs/handoffs/JP-1-data/`）

设备：复用 `Test - iPhone 18 Pro Max`（`3A6C7AAC-6E98-4124-8916-ADDA5437A7AA`），不新建、不 erase。系统语言是英文，截图界面是英文。

三张图（断言全部通过，`** TEST SUCCEEDED **`，1 test / 0 failures）：

1. `01-target-role-jobs.png`：「目标岗位」分组，岗位菜单展开，能看到两个岗位（`Replenishment Lead (Brisbane)` 打 ✓、`IKEA Country Replenishment & Inventory Leader`）。
2. `02-interview-job-menu.png`：面试训练页顶部岗位菜单展开（标题 + `chevron.down`，当前岗位带 ✓）。
3. `03-question-picker.png`：选题页，「This job」（1 题）和「General」（1 题）两组都有题。

数据：两个岗位（第一个 `Replenishment Lead (Brisbane)` 带 1 道本岗位题、JD 和简历各一段；第二个 `IKEA Country Replenishment & Inventory Leader` 带 JD 和简历），通用题库 1 题。为拍第 3 张图，测试里先把「严格模拟」关掉（严格模拟下选题按钮不显示）。

和规格的一处偏差（说明清楚）：Xcode 27 里**没有 `Simulator.app`，模拟器界面叫 `Device Hub`**（`/Applications/Xcode.app/Contents/Applications/DeviceHub.app`）；这台机器的终端也没有辅助功能权限（`osascript` 报 `-1719`、合成鼠标事件被丢弃），而且这套 iOS 27 运行时上 `xcrun simctl pbcopy` 写完立刻 `pbpaste` 读回是空的。所以截图和点击都通过**仓库外**的临时 XCUITest 工程（`/tmp/isc-uitest`，`xcodegen` 生成，只有 `bundle.ui-testing` 目标，用 `XCUIApplication(bundleIdentifier:)` 驱动已安装的 App）完成，截图用 `XCUIScreen.main.screenshot()` 存成 `XCTAttachment`，再用 `xcrun xcresulttool export attachments` 导出。临时工程不进仓库、不改 `project.yml`。

另外两点（写下来省得再踩）：

- App 的数据目录是 `Documents/InterviewSpeakingCoach/InterviewSpeakingCoach/`（`SessionStore.documentsDirectory()` 已经带一层 `InterviewSpeakingCoach`）。预置 `Jobs.json` / `QuestionBank.json` 必须放到这一层，我第一次少了一层，App 读不到、界面仍是单岗位。
- 菜单式 `Picker` / `Menu` 的第一次点击偶尔不会展开：测试里对同一控件在几个位置重试，并在失败信息里带 `app.debugDescription`。

```
$ xcrun simctl terminate 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios
```

（测试结束时 App 已退出，`simctl` 报 `found nothing to terminate`，属正常。）

## 9. 构建清理（按 1.3）

```
$ du -sh /Users/fredcu/Project-work/isc-JP-1/dd.noindex
3.3G	/Users/fredcu/Project-work/isc-JP-1/dd.noindex
$ echo 'to delete: /Users/fredcu/Project-work/isc-JP-1/dd.noindex'
to delete: /Users/fredcu/Project-work/isc-JP-1/dd.noindex
$ rm -rf /Users/fredcu/Project-work/isc-JP-1/dd.noindex
```

`mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 前后各一次，两次都只有 `/Applications/InterviewSpeakingCoach.app`（不删）；`mdfind 'kMDItemKind == "Application" && kMDItemFSName == "OnDeviceEval*"c'` 两次都没有输出。`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 未碰（`pgrep -x Xcode` 有输出，pid 3491）。**删除的构建副本：0 个，0 字节**；另删了本任务的 `dd.noindex`（3.3G）。

## 10. 未验证的部分

- 真机：Fred 手机上已有数据的迁移没在真机上测（审核方装机时会先备份 App 的数据容器）。真机上的岗位切换、粘贴、存入题库也没测。
- 「生成示范回答」和面试中的模型调用没有联网验证（模拟器里没配模型服务）；本任务没改这些代码路径。
- 0.5 秒防抖写回只在单元测试里用 `flush()` 直接验证，没有在模拟器里等 0.5 秒看磁盘。
- 后台写回（`scenePhase == .background`）没有单独验证。

## 11. 遗留问题

1. 「当前岗位」Picker 在只有 1 个岗位时也显示（规格写的是「第一行 Picker」，没给单岗位例外）。如果觉得多余，可以照面试页的做法在 1 个岗位时隐藏。
2. 新增岗位的默认标题用 `L("新岗位")`（英文 New job），切到中文界面后已存的标题不会跟着变（标题是数据，不是界面文字）。
3. `JobStore.load` 解码失败时返回空数组并按「第一次启动」迁移，会用当前设置再建一个岗位；`Jobs.json` 损坏时的行为没有单独的界面提示。
4. `JobProfile.createdAt` 目前只存不显示（规格没要求）。

## 12. 下一个角色

Claude 主会话审核，写 `docs/handoffs/JP-1-review.md`。本轮四个任务（OD-1a、OD-1b、IM-1、JP-1）都已完成报告，等审核。

完成时间：14:53

