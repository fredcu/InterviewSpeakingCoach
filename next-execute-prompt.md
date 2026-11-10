# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

**本次只做一个任务：JP-1 返工第 1 次**（下面 JP-1 一节开头的「返工第 1 次」）。不做别的任务，不扩大范围。JP-1 原规格已经做完，这次只改返工里列出的 4 点。

| 顺序 | 任务 | 完成报告 | 临时目录 |
|---|---|---|---|
| 1 | JP-1 返工第 1 次 | `docs/handoffs/JP-1-rework-1-completed.md` | `~/Project-work/isc-JP-1r1/` |

背景：OD-1a、OD-1b、IM-1 已通过（2026-11-10）。JP-1 审核见 `docs/handoffs/JP-1-review.md`。

**1.1 第 2 条在本次的例外：** IM-1 和 JP-1 的改动还没提交（两者改了同一批文件，等 JP-1 通过后一起提交），所以 `git status` 里会有 IM-1 / JP-1 的全部文件（`docs/handoffs/IM-1-*`、`JP-1-*`、`Services/JobStore.swift`、`ViewModels/JobsModel.swift`、`Tests/JobStoreTests.swift` 及各个 `M` 文件），这是预期的。除此之外出现别的路径就停下报告。

OD-3b（Mac 上无人值守跑全量）**取消**（Fred 2026-11-09）：改为 OD-1 通过后装到 Fred 的 iPhone 上，由 Fred 实际使用 13 个模型，审核方读本机日志审核。

已通过任务的状态：

| 任务 | 状态 | 审核 |
|---|---|---|
| JP-1 | **返工第 1 次**（本次唯一任务） | `docs/handoffs/JP-1-review.md` |
| IM-1 | 已通过（未提交，随 JP-1 一起提交） | `docs/handoffs/IM-1-review.md` |
| OD-1b | 已通过（审核通过后装 Fred 的 iPhone 评测） | `docs/handoffs/OD-1b-review.md` |
| OD-1a | 已通过 | `docs/handoffs/OD-1a-review.md` |
| EN-1 | 已通过 | `docs/handoffs/EN-1-review.md` |
| L10N-1 | 已通过（运行中切换语言待 Fred 手动确认） | `docs/handoffs/L10N-1-review.md` |
| OD-3 | 3.4 已通过；其余拆成 OD-3a / OD-3b | `docs/handoffs/OD-3-review.md` |
| OD-3a | 已通过（返工 2 次后） | `docs/handoffs/OD-3a-review.md` |
| OD-3b | 取消（Fred 2026-11-09）：改为 OD-1 之后真机实际使用 | — |
| OD-1 | 已通过（返工 1 次后） | `docs/handoffs/OD-1-review.md` |
| FX-1 | 已通过 | `docs/handoffs/FX-1-review.md` |
| PV-1 | 已通过 | `docs/handoffs/PV-1-review.md` |
| TK-1 | 已通过 | `docs/handoffs/TK-1-review.md` |
| OD-0 | 阶段 A 已通过。Fred 2026-11-09 决定：跳过 LM Studio 对照数据（他没有 token）；阶段 B 待定 | `docs/handoffs/OD-0-review.md` |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1、QS-1、PH-1、BR-1、WD-1、WD-2、WD-3、PV-1、TK-1、EN-1、L10N-1、FX-1、OD-3a、OD-1、OD-1a、OD-1b、IM-1（审核见 `docs/handoffs/<任务>-review.md`）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 只允许出现 `next-execute-prompt.md`（审核方刚写的，尚未提交），以及本批里前面任务的改动（审核通过后才由审核方提交，所以做第 2、3 个任务时状态里会有前一个任务的文件，这是预期的）；其余路径出现就停下，报告实际输出，不要自行修正。该命令只看 `InterviewSpeakingCoach` 目录；上一级仓库里兄弟项目（`Depthrift` 等）的改动不在其中，也不是你的，别动。
3. 临时目录：`~/Project-work/isc-<任务编号>/`。

### 1.2 不做
- 不提交、不推送、不建分支或 worktree、不 `git reset` / `git clean` / `git add -A`。
- 不装真机、不改 LM Studio 设置、不碰兄弟项目。
- 只改任务里"允许改动的路径"；超出时先停下，在报告里说明理由。
- 改了 `project.yml` 或增删文件后运行 `xcodegen generate`，不手改 `project.pbxproj`。

### 1.3 构建清理
按 `AGENTS.md`「构建产物」：
- 每次 `xcodebuild` 传 `-derivedDataPath ~/Project-work/isc-<任务编号>/dd.noindex`；结束时先打印完整字面路径，再删除该路径。
- 运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删除列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删；`/Applications/InterviewSpeakingCoach.app` 是 Fred 在用的，不删）。再跑一次，报告删了几个、共多大。

### 1.4 完成报告
- 写到上表"完成报告"一栏的路径，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
- 不要改本文件；任务状态由审核方更新。
- 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
- 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。

### 1.5 UI 文案
不加不必要的副标题、说明行、提示文字，用分组、顺序、排版说明（`AGENTS.md`「UI 文案」）。下面规格里列出的文字就是全部文字；要多加一行，先想排版能不能解决。

---

## JP-1：多个岗位，切换时 JD、简历、题目一起换

### 返工第 1 次（2026-11-10，审核见 `docs/handoffs/JP-1-review.md`）

只改下面 4 点，其余保持原样。原规格（本节「目标」以下）仍然有效，下面的规则优先。

**R1. `Jobs.json` 读不出来时绝不覆盖（数据安全）**
1. `JobStore` 区分三种情况：文件不存在、读出了岗位、文件存在但读不出来（读文件或解码出错）。写法自定，例如 `enum JobStoreLoad { case missing, loaded([JobProfile]), unreadable }`。文件存在且解码为空数组 `[]` 算「不存在」。
2. `JobsModel` 初始化：
   - 不存在 → 照旧迁移；
   - 读不出来 → 先把原文件**改名**为同目录下的 `Jobs.unreadable-<yyyyMMdd-HHmmss>.json`（不删、不改内容），改名成功后再按「不存在」迁移；**改名失败**就不迁移、本次启动不写 `Jobs.json`（`flush`、增删、存题都不写盘，内存里用设置建一个临时岗位让界面能用）。
   - 读出了岗位 → 照旧。
3. `loadPracticeQuestions` 读不出来时只是不带本岗位题（返回通用题），不写盘。

**R2. 面试进行中不能换岗位**
设置页「目标岗位」里的「当前岗位」Picker、「新增岗位」「删除此岗位」在 `coach.phase` 不是 `.idle` 或 `.finished` 时 `.disabled(true)`，和面试页的岗位菜单一致。不加说明文字。

**R3. 换岗位时示范回答清干净**
`InterviewCoach.clearModelAnswerCache()` 除了清 `modelAnswerCache` 和 `generatingAnswerFor`，还要清 `currentModelAnswer`、`currentModelAnswerSource`、`modelAnswerError`，并把 `isGeneratingModelAnswer` 设为 `false`。正在进行的生成返回后**不得**写回：加一个计数（例如 `answerGeneration: Int`），`clearModelAnswerCache()` 和 `reset()` 时加 1，生成的 `Task` 开始时记下当时的值，返回时值变了就丢掉结果（不写缓存、不改界面状态）。

**R4. 删掉旧词条**（IM-1 审核的小问题）
`Resources/Localizable.xcstrings` 删掉不再使用的「文件中没有以 ## 开头的问题。」。

**允许改动的路径**：`Services/JobStore.swift`、`ViewModels/JobsModel.swift`、`ViewModels/InterviewCoach.swift`、`Views/SettingsView.swift`、`Resources/Localizable.xcstrings`、`Tests/JobStoreTests.swift`、`Tests/LocalizationTests.swift`、`docs/ARCHITECTURE.md`（Jobs 一节补一句读不出来时的处理）、`docs/handoffs/JP-1-rework-1-completed.md`。不增删 Swift 文件，不需要 `xcodegen generate`。不改 `Services/LLMClient.swift`、`Services/AppSettings.swift`、`Services/UsageLog.swift`、`tools/ondevice-eval/`。

**测试**（`Tests/JobStoreTests.swift`，临时目录 + 独立 `UserDefaults(suiteName:)`）：
1. `Jobs.json` 内容是坏 JSON → 初始化后原字节原样出现在一个 `Jobs.unreadable-*.json` 里，新的 `Jobs.json` 有 1 个岗位，字段来自设置。
2. `Jobs.json` 内容是 `[]` → 按第一次启动迁移，不产生 `Jobs.unreadable-*`。
3. 改名失败（例如把测试的临时目录设成只读，或用可注入的改名函数模拟失败）→ `Jobs.json` 字节不变；之后 `flush()`、`addJob()` 也不改它。
4. `clearModelAnswerCache()` 后 `currentModelAnswer`、`currentModelAnswerSource` 为 nil，`isGeneratingModelAnswer` 为 false（需要时用 `@testable` 直接设初值）。
5. `LocalizationTests`：旧词条不在 `Localizable.xcstrings` 里。
6. 已有测试全部保持通过。

**验收**：
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-JP-1r1/dd.noindex test` 全部通过，贴出通过/失败数。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-JP-1r1/dd.noindex build` 成功。
- 评测工程：`tools/ondevice-eval` 里 `xcodegen generate` 后 `xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-JP-1r1/dd.noindex build` 成功。
- 不需要模拟器截图（R2 只加 `.disabled`）。不装真机。
- 构建清理按 1.3（路径用 `isc-JP-1r1`）：结束时先打印字面路径 `~/Project-work/isc-JP-1r1/dd.noindex` 再 `rm -rf`；跑 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 和 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "OnDeviceEval*"c'`，删掉列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删；`/Applications/InterviewSpeakingCoach.app` 不删），再跑一次，报告删了几个、共多大。
- 完成报告按 1.4，写到 `docs/handoffs/JP-1-rework-1-completed.md`，总结用中文，最后一行为 `完成时间：HH:MM`（先运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`）。

### 原规格

### 目标（Fred 2026-11-10）
Fred 同时在面好几个岗位。每个岗位有自己的 JD 和**专门改过的简历**（每份都是定制的，所以简历跟着岗位存，不做共用的简历库）。题库里有不少通用题，所以题目分两层：**通用题**（所有岗位共用，就是现在的题库）和**本岗位题**。选了一个岗位，JD、简历、题目自动跟着换。

### 数据
1. 新文件 `Services/JobStore.swift`：
   - `struct JobProfile: Codable, Identifiable, Equatable { id: UUID; title; jobDescription; jobDescriptionFilename; resumeNotes; resumeNotesFilename; questions: [QuestionBankItem]; createdAt: Date }`。
   - 存在 `Documents/InterviewSpeakingCoach/Jobs.json`（和 `QuestionBank.json` 同一目录，原子写入），提供 `load(in:)` / `save(_:in:)`（带 `in root: URL` 的版本供测试用，写法同 `SessionStore`）。
   - 纯函数 `combinedQuestions(job: [QuestionBankItem], general: [QuestionBankItem]) -> [QuestionBankItem]`：本岗位题在前，通用题在后；同一问题（去掉首尾空白、不分大小写）两边都有时只留本岗位那条。
2. `QuestionBank.json` 不动，它就是通用题。
3. `AppSettings` 只加一个 `activeJobID: String`（UserDefaults，默认空）。**不在 `AppSettings.swift` 里引用 `JobProfile` 或任何新类型**（评测工具会编译这个文件，见 2.2 的约束）。现有的 `jobTitle`、`jobDescription`、`jobDescriptionFilename`、`resumeNotes`、`resumeNotesFilename` 保留，作为**当前岗位的工作副本**：发给模型的提示（`LLMConfiguration(from:)`）照旧读它们，`LLMClient.swift` 不改。
4. `InterviewSession` 加 `jobID: UUID?`（可选，旧的 JSON 没有这个字段也要能读）。开始面试时写入当前岗位的 id。

### 同步（新文件 `ViewModels/JobsModel.swift`）
- `@MainActor final class JobsModel: ObservableObject`，持有 `jobs: [JobProfile]`。在 App 入口创建一次，经 `environmentObject` 传下去（做法同 `OnDeviceModels`）。
- **第一次启动迁移**：`Jobs.json` 不存在时，用 `AppSettings` 现有的五个字段建第一个岗位（`questions` 为空），把 `activeJobID` 设成它的 id，然后保存。`Jobs.json` 已存在就不迁移。`activeJobID` 为空或找不到对应岗位时，设成第一个岗位，并把它的字段写进 `AppSettings`。
- **写回**：监听 `AppSettings` 这五个字段（Combine `$jobTitle` 等合并），变化 0.5 秒后写回 `Jobs.json` 里**当前岗位**那一项。App 进入后台时、切换岗位前，立即写一次（`flush()`）。
- **切换** `select(_ id:)`：先 `flush()`，再设 `activeJobID`，然后把目标岗位的五个字段写进 `AppSettings`。顺序不能反：先改 id，写回才会落到新岗位上，而且值相同，无害。
- **新增** `addJob()`：标题为「新岗位」，其余为空，加到列表末尾并切换过去。
- **删除** `delete(_ id:)`：只剩一个岗位时不允许删。删的是当前岗位时，切到剩下的第一个。练习记录不删（里面存了 `jobTitle`，照常显示）。
- **本岗位题目**的增删改、合并导入，都经 `JobsModel` 改当前岗位的 `questions` 并保存。

### 用到题库的地方
- 一律改用「本岗位题 + 通用题」合并后的列表（`combinedQuestions`）：`InterviewCoach` 开始面试时的 `bankQuestions`、`InterviewView` 的选题、`PronunciationCoach` 和 `WordDrillCoach` 取句子的地方。写一个 `SessionStore` 或 `JobStore` 的静态函数，例如 `loadPracticeQuestions(activeJobID: String) -> [QuestionBankItem]`，读两个文件后合并，这几处调用它（它们都拿得到 `settings`）。
- `QuestionPickerView`：分两组显示，「本岗位」在上，「通用」在下；某一组为空就不显示这一组。
- IM-1 的「存入题库」改为存进**当前岗位**的题目（这条回答是按这个岗位的 JD 和简历生成的）。
- 切换岗位时清空 `InterviewCoach` 的示范回答缓存（`modelAnswerCache`），因为同一个问题换了岗位，答案就不同了。

### 界面
**「岗位与模型」→「目标岗位」分组**（不另做岗位详情页，就地编辑当前岗位）：
1. 第一行 `Picker`「当前岗位」（`.menu` 样式），列出所有岗位的标题，选中即 `select`。
2. 下面照旧：职位名称、JD 一行、简历一行（IM-1 做的粘贴和导入），编辑的都是当前岗位。
3. 再下面两个按钮：「新增岗位」；「删除此岗位」（`role: .destructive`，只剩一个岗位时不显示）。删除前确认，标题「删除「{职位名称}」？」，按钮「删除」「取消」。

**「题库」分组**：原来的一行「题目与示范回答」换成两行导航：「本岗位题目」「通用题目」。两行都进 `QuestionBankView`，给它加一个参数区分范围（本岗位题读写 `JobsModel`，通用题读写 `QuestionBank.json`）。导航标题就是这两个名字。IM-1 做的粘贴导入、生成示范回答、导入导出 Markdown 两边都有。

**面试训练页顶部**：现在显示 `settings.jobTitle` 的标题，在有 2 个及以上岗位时改成 `Menu`：标题文字后面跟一个 `chevron.down`，菜单里列出所有岗位，当前的打 ✓，选中即切换。面试进行中（`phase` 不是 `.idle` 或 `.finished`）不能点。只有 1 个岗位时照旧显示纯文字。

**训练历史**不加筛选：每行已经显示 `jobTitle`。发音练习和单词卡不按岗位区分。

**英文**（`Localizable.xcstrings`）：「当前岗位」→ `Current job`，「新增岗位」→ `New job`，「新岗位」→ `New job`，「删除此岗位」→ `Delete this job`，「删除「{职位名称}」？」→ `Delete "{title}"?`，「本岗位题目」→ `Questions for this job`，「通用题目」→ `General questions`，「本岗位」→ `This job`，「通用」→ `General`。不再用的「题目与示范回答」词条删掉。

除上面列出的文字外不加任何说明行（1.5）。

### 允许改动的路径
`Services/JobStore.swift`（新）、`ViewModels/JobsModel.swift`（新）、`Services/AppSettings.swift`（只加 `activeJobID`）、`Services/SessionStore.swift`、`Models/InterviewModels.swift`、`ViewModels/InterviewCoach.swift`、`ViewModels/PronunciationCoach.swift`、`ViewModels/WordDrillCoach.swift`、`App/InterviewSpeakingCoachApp.swift`、`Views/SettingsView.swift`、`Views/QuestionBankView.swift`、`Views/QuestionPickerView.swift`、`Views/InterviewView.swift`、`Resources/Localizable.xcstrings`、`Tests/JobStoreTests.swift`（新）及受影响的已有测试、`docs/ARCHITECTURE.md`（加一小节）、`docs/handoffs/JP-1-completed.md`、`docs/handoffs/JP-1-data/`（新）。新增文件后运行 `xcodegen generate`。**不改** `Services/LLMClient.swift`、`Services/UsageLog.swift`、`tools/ondevice-eval/`。

### 测试（`Tests/JobStoreTests.swift`，临时目录和独立的 `UserDefaults(suiteName:)`，不碰真实数据）
1. 迁移：没有 `Jobs.json` → 建出 1 个岗位，五个字段和原设置一致，`activeJobID` 指向它，`questions` 为空，`QuestionBank.json` 没变；再启动一次不会重复建。
2. `combinedQuestions`：本岗位在前；同一问题（大小写、首尾空白不同）只留本岗位那条；两边都空 → 空。
3. 写回：改 `settings.jobDescription` 后 `flush()` → `Jobs.json` 里只有当前岗位变了。
4. 切换：A 的未写回修改在切到 B 时被保存；切到 B 后设置里的五个字段是 B 的；切回 A，A 的修改还在。
5. 删除：只剩一个岗位时拒绝；删当前岗位 → 切到剩下的第一个，设置字段随之更新。
6. `InterviewSession`：带 `jobID` 能往返编码；没有 `jobID` 的旧 JSON 能解码，`jobID` 为 nil。
7. 「存入题库」存进当前岗位，通用题不变。
8. 英文界面下新文字都有英文（加到 `LocalizationTests`）。
9. 已有测试全部保持通过。

### 验收
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-JP-1/dd.noindex test` 全部通过，贴出通过/失败数。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-JP-1/dd.noindex build` 成功。
- 评测工程仍能编译：`tools/ondevice-eval` 里 `xcodegen generate` 后 `xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-JP-1/dd.noindex build` 成功。
- **模拟器**：复用 `Test - iPhone 18 Pro Max`（`3A6C7AAC-6E98-4124-8916-ADDA5437A7AA`），不新建、不 erase。装上本次构建，建两个岗位（JD、简历各填一小段，第二个岗位加 1 道本岗位题），截图放 `docs/handoffs/JP-1-data/`：「目标岗位」分组（菜单展开）、面试训练页顶部的岗位菜单（展开）、选题页（两组都有题）。用完 `xcrun simctl terminate 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios`。
- 不装真机。报告「未验证」写明：Fred 手机上已有数据的迁移没在真机上测（审核方装机时会先备份 App 的数据容器）。
- 构建清理按 1.3（路径用 `isc-JP-1`）：结束时先打印字面路径 `~/Project-work/isc-JP-1/dd.noindex` 再 `rm -rf`；跑 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 和 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "OnDeviceEval*"c'`，删掉列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删；`/Applications/InterviewSpeakingCoach.app` 不删），再跑一次，报告删了几个、共多大。
- 完成报告按 1.4，总结用中文，最后一行为 `完成时间：HH:MM`（先运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`）。

### 不做
共用简历库、岗位详情页、面试日期和提醒、按岗位筛选训练历史或弱项、按岗位区分发音练习、岗位的导入导出、从一个岗位复制题目到另一个、iCloud 同步。

---

## 2. OD-1：「本机」模型服务（真机实测用）

### 2.0 开工前先清理
Mac 上的 OD-3b 已取消，`/Users/fredcu/Project-work/isc-OD-0` 不再需要。先打印字面路径和 `du -sh`，再 `rm -rf` 这个字面路径，报告里写明。按 1.3 跑一次 `mdfind`。

### 2.1 目标与规则（Fred 2026-11-09）
Fred 要在 iPhone 17 Pro Max 上**实际使用**这 13 个端侧候选，逐个下载、练习、删除，用完后审核方从手机上拉日志审核。所以：
1. 「模型服务」在「本地 LM Studio」「OpenAI」之外加第三项「本机」。选「本机」后，**六类请求全部**（`firstQuestion`、`modelAnswer`、`evaluate`、`wordCard`、`pronunciationFeedback`、`wordDrillFeedback`）都用选中的端侧模型，不发任何网络请求。这取代原规格里「端侧只服务三类轻量请求」。
2. 模型不打包进 App；只在用户点「下载」时下载。只用 MLX 格式，经 `mlx-swift-lm` 加载；不引入其他推理库。
3. 端侧失败（模型没下载、加载失败、生成出错、被打断）就报错，**不静默回退**到 LM Studio 或 OpenAI。
4. 每次加载、生成、下载、删除都写本机日志（2.8），供审核。
5. iOS 加 `increased-memory-limit` 权限（2.9）。
6. macOS 也能用同一套功能（Mac 冒烟靠它），不另做界面。

### 2.2 允许改动的路径
`project.yml`、`Support/iOS.entitlements`（新）、`Services/OnDeviceCatalog.swift`（新）、`Services/OnDeviceStore.swift`（新，下载与磁盘）、`Services/OnDeviceEngine.swift`（新，MLX 推理）、`Services/OnDeviceLog.swift`（新）、`ViewModels/OnDeviceModels.swift`（新，界面状态）、`Services/LLMClient.swift`、`Services/AppSettings.swift`、`Views/SettingsView.swift`、`App/InterviewSpeakingCoachApp.swift`、`Resources/Localizable.xcstrings`（新文字的英文）、`Tests/OnDeviceTests.swift`（新）及受影响的已有测试、`docs/ARCHITECTURE.md`（加一小节）、`docs/handoffs/OD-1-completed.md`。**不要改** `tools/ondevice-eval/` 的代码（只允许它的 `xcodegen generate` 生成物变化）。新增文件后运行 `xcodegen generate`。

**重要约束：** `tools/ondevice-eval` 直接编译 `Services/LLMClient.swift`、`Services/AppSettings.swift`、`Services/UsageLog.swift`。这三个文件里**不能出现**对新增文件里类型的引用，也不能 `import MLX*`，否则评测工程编译不过。验收里要重新编译评测工程。

### 2.3 依赖
`project.yml` 的两个应用目标（macOS、iOS）加和 `tools/ondevice-eval/project.yml` 同样的包与版本：`mlx-swift-lm` `exactVersion: 3.32.3`（`MLXLLM`、`MLXLMCommon`、`MLXHuggingFace`）、`swift-huggingface`（`HuggingFace`）、`swift-transformers`（`Tokenizers`）。所有 `xcodebuild` 都加 `-skipMacroValidation`；报告里提醒 Fred 第一次在 Xcode 里打开工程时要点一次「信任并启用」宏。iOS 部署版本若因 MLX 需要提高，写明原因和新值。

### 2.4 目录（`OnDeviceCatalog.swift`）
静态数组，**13 项**，和 `tools/ondevice-eval/Sources/Candidates.swift` 的 13 个候选同一顺序、同一 `id` / `repoID` / `revision` / `directoryName`（从那里抄，不要 import 那个目录）。字段：`id`、`displayName`、`repoID`、`revision`、`directoryName`、`thinking`（`enableThinkingFalse` / `noThinkSuffix` / `none`，同 `Candidates.swift`）、`downloadBytes`。
- `displayName` 用简短名字，如「Qwen3.5 4B」「Gemma 4 E4B qat-mobile」「Ternary Bonsai 8B」，不带「(MLX 4-bit)」。
- `downloadBytes`：开工时对每个候选请求 `https://huggingface.co/api/models/<repoID>/revision/<revision>?blobs=true`，把要下载的文件大小相加写进代码。要下载的文件 = 清单里除 `.gitattributes`、`README.md`、以 `.` 开头的文件之外的全部。报告里列出 13 个值。
- 测试保证：13 项；id 唯一；revision 是 40 位十六进制；directoryName 不含 `/` 和 `..`；与评测工具的 13 个候选逐项一致（测试里写死这 13 组 id/repo/revision 比较）。

### 2.5 下载与磁盘（`OnDeviceStore.swift`）
- 位置：Application Support 下 `InterviewSpeakingCoach/Models/<directoryName>/`，`Models` 目录设置 `isExcludedFromBackup = true`。
- 来源只有 `https://huggingface.co/<repoID>/resolve/<revision>/<file>`（固定 revision）；拒绝非 https；不带 token。文件清单、大小、sha256 来自 2.4 的 API（`siblings[].size`、`siblings[].lfs.sha256`）。
- 每个文件下载到临时文件，大小对且（有 sha256 的）sha256 对，才移动到目标目录。sha256 用 CryptoKit 分块计算。全部完成后写 `.complete`（内容为 revision）。**以 `.complete` 为「已下载」的唯一依据。**
- 重新下载时已校验通过的文件跳过。中断（断网、取消、应用被杀、进入后台）不留下假的「已完成」。不做后台下载、不做断点续传（应用挂起则下载失败，下次点「下载」从已校验的文件继续）。
- **同一时间只下载一个**：有下载进行时，其他行的「下载」按钮不可点。
- 开始下载前检查可用存储（`volumeAvailableCapacityForImportantUsage`）≥ `downloadBytes` × 1.1，不够就不下载，行上显示「存储不足」。
- iOS 上网络是蜂窝或低数据模式（`NWPathMonitor` 的 `isExpensive` / `isConstrained`）时先确认（2.7）。
- 下载进行中 iOS 保持屏幕常亮（`isIdleTimerDisabled = true`），结束（成功、失败、取消）后恢复。
- 删除：只删 `Models/<directoryName>/`；路径只由目录项拼出，删除前确认在 `Models` 之内。被删的正是选中的模型时，同时清空选中。
- 这一层不 import MLX。

### 2.6 推理（`OnDeviceEngine.swift`）
- 加载与生成沿用 `tools/ondevice-eval/Sources/MLXBackend.swift` 的做法（参考，不 import）：`loadModelContainer(from:using: #huggingFaceTokenizerLoader())`；每个请求新建 `ChatSession`（空 KV 缓存）；温度 0.35；thinking 按目录项的 `thinking` 关闭（`enable_thinking: false` 或在 user 末尾加 ` /no_think`）。
- 输出上限：`evaluate` 1200 token，其余五类 600 token（和评测工具一致）。
- 输出里如果有 `<think>…</think>` 段，去掉后再交给调用方，日志里记 `hadThinkTags`。
- 一个 `actor` 持有已加载的模型；懒加载（第一次用到时）；换模型先释放旧的；一次只跑一个生成（后来的请求排队）。
- **iOS 进入后台**：GPU 不能在后台提交工作，所以进入后台时取消正在进行的生成（调用方收到 `LLMError.serverError("端侧生成被中断：应用进入后台")`），然后释放模型；写日志事件 `backgrounded`。
- **iOS 内存警告**：没有生成在跑就释放模型；正在生成就不打断，只写日志事件 `memoryWarning`。
- 生成进行中 iOS 保持屏幕常亮，结束后恢复。
- 生成期间每 0.5 秒采样一次 `phys_footprint`（`task_info` + `TASK_VM_INFO`）记峰值；开始和结束各读一次 `os_proc_available_memory()`（iOS）和 `ProcessInfo.thermalState`。

### 2.7 接线（`LLMClient.swift` / `AppSettings.swift` / App 入口）
- `ModelProvider` 加 `case onDevice`（显示名「本机」）。`LLMClient` 里所有按 provider 的 `switch` 补上这一项。
- `LLMClient.swift` 里只加这几样（不 import MLX，不引用新文件的类型）：
  - `typealias OnDeviceGenerator = @Sendable (_ modelID: String, _ task: LLMTask, _ system: String, _ user: String) async throws -> String`；
  - `enum OnDeviceHook { nonisolated(unsafe) static var generator: OnDeviceGenerator? }`（或等价的并发安全写法）；
  - `LLMClient.init` 加参数 `onDevice: OnDeviceGenerator? = OnDeviceHook.generator`；
  - `complete(...)`：`provider == .onDevice` 时，选中的模型 id 为空 → 抛 `LLMError.serverError("请先在设置里选择一个本机模型")`；`onDevice` 为 nil → 抛 `LLMError.serverError("端侧模型不可用：未接线")`；否则返回 `onDevice(...)` 的结果。**不发网络请求，不写 `UsageLog`**。端侧抛出的错误包成 `LLMError.serverError("端侧模型不可用：<原因>")`（后台中断那条原样保留）。
  - `connectivityCheck()`：`.onDevice` 时返回「已选择 <模型名>」；没选就抛上面的「请先选择」错误。模型名由调用方传不进来就只显示 id。
- `AppSettings` 加 `onDeviceModelID`（UserDefaults，默认空）。`LLMConfiguration(from:)` 在 `.onDevice` 时把它放进 `modelID`，`serverURL`、`token` 为空。启动时若这个 id 不在目录里或没有 `.complete`，清空它。
- App 入口：启动时把 `OnDeviceHook.generator` 指向 `OnDeviceEngine`；处理上次被系统终止的标记（2.8）；监听 `scenePhase` 和内存警告（2.6）。

### 2.8 本机日志（`OnDeviceLog.swift`）
- 文件：Application Support 下 `InterviewSpeakingCoach/ondevice-log.jsonl`，一行一个 JSON，追加写，坏行读取时跳过。不受 `UsageLog` 的「只存数字」规则约束（Fred 要审核输出质量），但**不记 system 提示原文**（里面是 JD 和简历），只记它的字符数。
- 事件和字段（缺的字段写 `null`）：
  - 所有事件：`time`（ISO 8601）、`event`、`modelID`、`revision`、`appVersion`、`device`（`utsname.machine`，如 `iPhone18,2`）、`physicalMemoryBytes`。
  - `load`：`seconds`、`outcome`（`ok` / `error`）、`error`、`physFootprintAfterBytes`。
  - `generate`：`task`、`outcome`（`ok` / `error` / `cancelled`）、`error`、`systemPromptCharacters`、`userPrompt`（原文）、`output`（原文，去 think 段之前）、`hadThinkTags`、`promptTokens`、`completionTokens`、`maxTokens`、`hitMaxTokens`、`ttftSeconds`、`totalSeconds`、`tokensPerSecond`、`physFootprintPeakBytes`、`availableMemoryStartBytes`、`availableMemoryEndBytes`、`thermalStateStart`、`thermalStateEnd`、`coldLoad`（这次是否先加载了模型）。
  - `download`：`outcome`、`error`、`bytes`、`seconds`、`megabytesPerSecond`、`filesDownloaded`、`filesSkipped`、`sha256Verified`、`network`（`wifi` / `cellular` / `wired` / `other`）。
  - `delete`：`bytes`。
  - `memoryWarning`、`backgrounded`：`task`（正在跑的，没有就 `null`）。
  - `terminated`：见下。
- **被系统终止的检测**：每次加载或生成开始前写标记文件 `ondevice-inflight.json`（`modelID`、`task`、`phase`（`load` / `generate`）、开始时间、`systemPromptCharacters`、开始时的 `availableMemory`），正常结束（含出错、取消）后删除。应用启动时如果标记还在，说明上次在加载或生成中被杀（多半是内存超限），写一条 `terminated` 事件（带标记里的全部字段），再删标记。
- 设置界面**不**显示日志，审核方用 `xcrun devicectl device copy from --domain-type appDataContainer` 拉取。
- 日志文件只追加，不自动清理，删除模型时也不删日志。

### 2.9 iOS 权限
- 新建 `Support/iOS.entitlements`，只含 `com.apple.developer.kernel.increased-memory-limit` = `true`；`project.yml` 的 iOS 目标设置 `CODE_SIGN_ENTITLEMENTS: Support/iOS.entitlements`。
- 不改 `Support/*-Info.plist`。

### 2.10 设置界面
参考（审核方 2026-11-09 查过）：PocketPal AI、Locally AI（现为 LM Studio 手机版）都把模型管理放在**单独的「模型」页**，下载与已下载分开列，选模型在用的地方选。这里照这个做法，但不另加页签。

**状态归 App 持有（Fred 2026-11-09）：** `OnDeviceModels`（下载进度、错误、选中）在 App 入口创建一次，经 `environment` 传下去，**不挂在任何视图上**。切页签、退出「本机模型」页、切回来，下载都不中断，进度照常显示。只有 App 进入后台时下载才中断（2.5，iOS 限制，不做后台下载）。

**设置页「模型服务」分组：**
- 选择器加第三项「本机」。选「本机」时不显示 LM Studio / OpenAI 的字段，改为一行导航链接：左边「本机模型」，右边是选中模型的名字（没选时右边空）；有下载在进行时，右边改为一个小的环形进度（`ProgressView(value:)` 配 `.progressViewStyle(.circular)`）。点它进入「本机模型」页。
- 连通性检查按钮照旧（用 2.7 的 `connectivityCheck`）。

**「本机模型」页**（导航标题「本机模型」，`List` 分两组，顺序同目录）：
- 「已下载」组：每行左边模型名、下面一行小字是大小；选中的那行右边有 ✓。点一行就选中它（同一时间只能选中一个）。左滑出现「删除」（`swipeActions`），删除前确认。这一组为空时不显示组。
- 「可下载」组：每行左边模型名、下面一行小字是大小（如「3.0 GB」，十进制 GB 一位小数）；右边按状态：
  - 未下载：按钮「下载」（有别的下载在进行时不可点）；
  - 下载中：进度条（按已校验字节数 / `downloadBytes`）和按钮「取消」；
  - 存储不足：行变灰，右侧文字「存储不足」，没有「下载」按钮。
- 下载完成后这一行从「可下载」移到「已下载」；如果当时没有选中任何模型，自动选中它。
- 失败（网络、校验、中断）：该行下面一行红色小字写原因，下一次点「下载」时清除。
- 删除确认：标题「删除 {模型名}？」，按钮「删除」「取消」。
- 蜂窝确认框（仅 iOS）：标题「使用蜂窝网络下载？」，正文「需要下载 {大小}。」，按钮「下载」「取消」。

除上面列出的文字外不加任何说明行。所有新文字在 `Localizable.xcstrings` 里补英文（L10N-1 的规则：英文界面不能出现中文）：「本机」→ `On device`，「本机模型」→ `On-device models`，「已下载」→ `Downloaded`，「可下载」→ `Available`，「下载」→ `Download`，「取消」→ `Cancel`，「删除」→ `Delete`，「存储不足」→ `Not enough storage`，「删除 {模型名}？」→ `Delete {name}?`，「使用蜂窝网络下载？」→ `Download over cellular?`，「需要下载 {大小}。」→ `{size} will be downloaded.`，「已选择 {模型名}」→ `Selected {name}`，三条错误文字自行翻译，意思一致。

### 2.11 不做
HF 导入、13 个以外的模型、Apple Foundation Models、GGUF、后台下载、断点续传、静默回退、界面里的日志查看或导出、用量统计、真机安装（审核方做）、改 `tools/ondevice-eval/` 的代码。

### 2.12 测试（`Tests/OnDeviceTests.swift`，不访问真实网络，不加载真实模型）
1. 目录：见 2.4 的测试保证。
2. 存储门槛：纯函数，覆盖够 / 不够。
3. 下载（`URLProtocol` 桩 + 临时目录）：全部正确 → `.complete`；大小或 sha256 不对 → 失败、没有 `.complete`、错误文件不留在目标目录；重新开始时已校验的文件跳过（桩统计请求数）；拒绝 `http://`；同时第二个下载被拒绝；删除后目录消失，删 `Models` 之外的路径被拒绝；删除选中的模型会清空选中。
4. 路由（给 `LLMClient` 传桩 `onDevice`）：`provider == .onDevice` 且已选模型 → **六类请求**都走桩，桩收到正确的 `task`，**网络桩 0 个请求**，`UsageLog` 不增加；没选模型 → 抛「请先选择」错误，网络 0 请求；桩抛错 → 抛「端侧模型不可用」，网络 0 请求；`.local` / `.openAI` 照旧走网络，桩不被调用。
5. 设置：启动时失效的 `onDeviceModelID` 被清空；下载完成且当时没有选中时自动选中它，已有选中时不变。
5a. 状态归属：`OnDeviceModels` 只在 App 入口创建（测试里构造一个下载中的实例，销毁并重建设置视图后，同一实例的进度和任务仍在；用桩下载器，不联网）。
6. 日志：`generate` 事件字段齐全（用桩生成器）；不含 system 提示原文（测试里放一个特征字符串断言日志里没有）；写了标记后模拟重启 → 产生一条 `terminated` 事件且标记被删；正常结束后没有标记。
7. think 段去除：`<think>x</think>{"a":1}` → `{"a":1}`，`hadThinkTags` 为真。
8. 英文界面下新文字都有英文（加到 `LocalizationTests` 的检查里）。
9. 已有测试全部保持通过。
10. 真实模型冒烟（不进默认测试集）：`OnDeviceSmokeTests`，只有设置了 `ISC_ONDEVICE_SMOKE_DIR` 和 `ISC_ONDEVICE_SMOKE_ID` 才运行，否则 `XCTSkip`。若 MLX 在 XCTest 宿主里跑不起来，把原始错误写进报告，改用 2.13 的手动冒烟。

### 2.13 验收
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex test` 全部通过。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex build` 成功（**正常签名**，确认 `increased-memory-limit` 能签进去：对产物运行 `codesign -d --entitlements - <app>` 贴出结果）。签名失败就原样写进报告，不要去掉权限。
- 评测工程仍能编译：`tools/ondevice-eval` 里 `xcodegen generate` 后 `xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex build` 成功。
- **Mac 上端到端冒烟（必做）**：用产品自己的下载器把 **Qwen3.5 2B**（`qwen3.5-2b-4bit`，1.72 GB）下载到临时的 Application Support 位置（或经 2.12 第 10 条的环境变量），然后用 `OnDeviceEngine` 经 `LLMClient`（provider `.onDevice`）实际生成一次 `wordCard`（词 `replenishment`）和一次 `evaluate`（用 `tools/ondevice-eval/fixtures/evaluate.json` 第 1 条的输入），报告里贴出：下载耗时与平均速度、sha256 校验通过、`wordCard` 能被 `parseWordCard` 解析、`evaluate` 能被产品解析（不能就贴原始输出）、两条 `generate` 日志的原文、网络没有为生成发请求（抓不到就写没抓到）。冒烟完成后删掉下载的模型和冒烟用的日志（先打印字面路径）。
- 不在真机上装；报告的「未验证」写明：iOS 上的下载、加载、内存、首 token、后台中断、被系统终止的检测都没在真机上测；设置界面没在 iPhone 上看过。
- 构建清理按 1.3，另外报告 `~/Project-work/isc-OD-1/` 清理后还剩什么。

---

## 3. OD-3：端侧模型筛选与评分（`evaluate`）可行性测试

### 3.0 拆分（审核方 2026-11-09）
3.4 已完成并通过（`LLMClient.evaluatePrompt` 和快照测试已提交），**不要再改**。剩下的拆成两个任务：

OD-3a（工具和数据准备）已通过，代码在 `tools/ondevice-eval/`，审核见 `docs/handoffs/OD-3a-review.md`。

**OD-3b：完整运行**（**已取消**，Fred 2026-11-09，改为 OD-1 之后真机实际使用；下面保留作记录，不要执行）
- 用下面这条命令跑完 3.2 的阶段 A、B、C 和 3.10，按 3.9 写报告（行为说明见 `docs/handoffs/OD-3a-completed.md` 第 7 节）：

```bash
mkdir -p ~/Project-work/isc-OD-3b
cd /Users/fredcu/Project/InterviewSpeakingCoach/tools/ondevice-eval
xcodegen generate
xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-3b/dd.noindex build
df -h /            # 低于 15 GB 不要开始

~/Project-work/isc-OD-3b/dd.noindex/Build/Products/Debug/OnDeviceEval.app/Contents/MacOS/OnDeviceEval \
  --run-all --pipeline \
  --models-dir ~/Project-work/isc-OD-0/models \
  --output-dir /Users/fredcu/Project/InterviewSpeakingCoach/docs/handoffs/OD-3-data \
  --tasks wordCard,pronunciationFeedback,wordDrillFeedback,evaluate \
  --variants v1,v2,v3,v4 2>&1 | tee ~/Project-work/isc-OD-3b/pipeline.log
```
- 报告里 V1 的温度 0 对照要同时给 `matchesColdAtTemperatureZero` 和 `coldRepeatMatches` 的条数，提示 token 用 `fullPromptTokens`；V2 给每份摘要的 token 数和是否触顶；V3 的检查 4、5 是「不适用」。
- 允许改动的路径：`docs/handoffs/OD-3-data/`、`docs/handoffs/OD-3b-completed.md`。**不改** `tools/ondevice-eval/` 的代码；运行中发现工具有问题就停下报告，不要边跑边改。
- 阶段 A 每条只跑 **1 次**（加每个候选 1 条预热）；只有阶段 B 的 `evaluate` 每条跑 2 次。
- 运行中不要动 LM Studio，不要做别的构建。中途失败（网络、某个模型加载报错）就记下继续下一个，不要整体重来。
- 开工前确认剩余空间 ≥ 15 GB；结束时按 3.2「结束时」删除 `~/Project-work/isc-OD-0`。

### 3.1 目标
Fred 2026-11-09 要求：评分能不能在端侧做，并且在更多端侧模型里选出合适的。目标设备是 Fred 的 **iPhone 17 Pro Max**（12 GB 内存）。

「端侧模型」在本任务里的定义（审核方定，候选都已按此核对过）：
1. 厂商定位为小模型 / 端侧模型（**不要求中文能力**：Fred 2026-11-09 确认这是英语发音和面试 App，EN-1 之后模型输出全是英文），稠密 ≤ 4B 或端侧专用架构；
2. **装得进单个 App 的内存上限**：有开发者实测 iPhone 17 Pro Max 每个 App 约 6 GB，加 `increased-memory-limit` 也不变。所以权重文件 ≤ 约 3.5 GB，给长提示的 KV 缓存和运行时留 ≥ 2 GB；
3. MLX 格式，`model_type` 在 `mlx-swift-lm` 3.32.3 支持列表里，不需要登录；

`evaluate` 和 OD-0 的三个轻量任务不同：system 带完整 JD 和简历（各最多 9000 字符），user 带最近 5 题历史，输出是 11 个字段的严格 JSON，含 4–6 个分数、语法问题列表（`quote` 必须是转写原文的子串）、英文点评、建议回答、下一个问题。

本任务**只出工具和数据，不做选型结论**。

### 3.2 候选与分阶段
**开工前**：确认 `~/Project-work/isc-OD-0/models/` 下只剩 `Qwen3.5-4B-4bit`（它也按流水线规则测完即删）（审核方 2026-11-09 已删掉 Gemma 4 E2B 和 E4B 普通版，Fred 要求腾空间）。多出别的目录就停下报告，不要删。

候选（13 个；revision 固定，不用 `main`；体积为仓库里 safetensors 的大小，审核方 2026-11-09 从 HF API 读取）：

| id | repo | revision | 体积 |
|---|---|---|---|
| `gemma-4-e4b-it-qat-mobile` | `mlx-community/gemma-4-E4B-it-qat-mobile` | `659820526b0c35dc548eca973741b3efe8ae8a35` | 3.46 GB |
| `gemma-4-e2b-it-4bit` | `mlx-community/gemma-4-e2b-it-4bit` | `238767527555cb75a05732a84dff5d6ba0dd6809` | 3.55 GB |
| `gemma-4-e2b-it-qat-mobile` | `mlx-community/gemma-4-E2B-it-qat-mobile` | `0548ff6ddfb85b478bbb7d3294545e8974d47f1c` | 2.40 GB |
| `qwen3.5-4b-4bit` | `mlx-community/Qwen3.5-4B-4bit` | `0e7ffd5c629ef7719d4cbc04069232580bfa9d9c` | 3.03 GB（已下载） |
| `qwen3-4b-2507-4bit` | `mlx-community/Qwen3-4B-Instruct-2507-4bit` | `50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b` | 2.26 GB |
| `qwen3.5-2b-4bit` | `mlx-community/Qwen3.5-2B-4bit` | `674aaa7240b91e8012fcad5d791b7dfe5ba90207` | 1.72 GB |
| `lfm2.5-2.6b-4bit` | `mlx-community/LFM2.5-2.6B-4bit` | `72a08228cf703cd7dc0187abf4edbbd8e935f864` | 1.52 GB |
| `ministral-3-3b-4bit` | `mlx-community/Ministral-3-3B-Instruct-2512-4bit` | `a962dcb09eee4169c890e544c9eb938f1113fdee` | 2.75 GB |
| `phi-4-mini-4bit` | `mlx-community/Phi-4-mini-instruct-4bit` | `ac1c269cb4222a4e136a3d09edad301056c1f36a` | 2.16 GB |
| `granite-4.1-3b-4bit` | `mlx-community/granite-4.1-3b-4bit` | `b1b476b5a17c46b7d6cd663b4a8ed44b66720aef` | 2.13 GB |
| `smollm3-3b-4bit` | `mlx-community/SmolLM3-3B-4bit` | `d3a7e0594d6642dbcfb7d149bed8b0bdf49f95ce` | 1.73 GB |
| `ternary-bonsai-8b-2bit` | `prism-ml/Ternary-Bonsai-8B-mlx-2bit` | `9260b24298e4211e804663e9f519962cf59f34be` | 2.30 GB |
| `ternary-bonsai-4b-2bit` | `prism-ml/Ternary-Bonsai-4B-mlx-2bit` | `e1374ad6bf9b1b56afd743936b8faa33c409a75f` | 1.13 GB |

说明：
- Gemma 4 E2B：Fred 2026-11-09 要求用英文提示重测（OD-0 用中文提示时 wordDrill 只有 66.7%）。普通版和 `qat-mobile` 版都测。
- 两个 Ternary Bonsai（PrismML，三值权重存成 MLX 标准 2-bit，`model_type` `qwen3`）：模型卡说上游 MLX / mlx-swift 直接支持，不需要分支；8B 基于 Qwen3-8B。按 Qwen3 的方式传 `enable_thinking: false`。采样参数仍用本任务统一的温度 0.35，不用 PrismML 推荐值（保持同条件），报告里注明。
- 两个 `qat-mobile` 的量化配置写法不常见（`quantization_config.module_quant_configs`，嵌入层 2 bit），`mlx-swift-lm` 3.32.3 可能加载不了。加载报错就把原始错误写进报告，标「不可用」，继续下一个，**不要自己改配置或换仓库**。
- thinking：Qwen3.5 系列的模板有 `enable_thinking`，传 `false`；SmolLM3 的模板用 `/no_think` 或同名开关关闭思考，按它模板支持的方式关；其他候选模板里如果也有开关，同样关掉，在报告里写明哪些有；没有开关的按原样运行，报告里写明输出里有没有出现思考段。
- **流水线**（Fred 2026-11-09）：测一个的同时下载下一个，测完立即删。具体：
  1. 每个候选测完阶段 A 后，若符合阶段 B 条件，**马上**接着跑它的阶段 B，不等其他候选；
  2. 每个候选测完（阶段 A，以及进入了的阶段 B）就**立即删除**它的模型目录（先打印字面路径和 `du -sh`），不保留任何模型。Mac 上只是取数据，真正使用时手机上再下载；
  3. 当前候选在跑的时候，后台下载下一个候选。**同一时间只下载一个**（OD-0 时两个下载进程写同一批分段文件互相污染过），下载到各自独立的目录，下载完并校验后才算可用；
  4. 所以任何时候 `models/` 下最多 2 个：正在测的 + 正在下载的。
  - 测试和下载同时进行会占用磁盘和 CPU，Mac 上的速度数字可能偏慢一点。每条 sample 记一个 `downloadInProgress` 布尔值，报告里分开给出有下载 / 无下载时的首 token 中位数，看影响大不大。Mac 速度本来就只是参考，iPhone 上的速度要阶段 B 真机测。
- 下载用 `download-models.sh` 或同等方式，固定 revision，不带 token；在 `Sources/Candidates.swift` 里加上。需要登录或许可的停下，报告是哪个。
- 开始每次下载前用 `df -h /` 看剩余空间，低于 15 GB 就停下报告，不要删其他东西腾空间。
- 许可证记进报告（LFM2.5 是 Liquid 的 `lfm1.0` 许可，不是 Apache/MIT，要单独标出）。

**阶段 A：轻量任务筛选。** 13 个候选全部用 EN-1 之后的英文提示跑 OD-0 的三个轻量任务（同样的 fixtures 和参数；OD-0 的数据是中文提示，不能沿用），结果存 `docs/handoffs/OD-3-data/<id>-<任务>.json`，报告里给出和 OD-0 同格式的摘要表，加 Mac 上峰值内存一栏。两个文字任务的检查把「含中文」改成「**不含汉字**」，「无口音判断」只查 `accent`；其余检查不变（3.3 允许改 `Sources/Checks.swift`）。

**阶段 B：评分。** 进入条件（机械判断，不要自己放宽）：阶段 A（或 OD-0）里 `wordCard` 一次通过率 ≥ 95%，且两个文字任务的检查通过率都 ≥ 90%。`qwen3.5-4b-4bit`、`gemma-4-e4b-it-qat-mobile`、`gemma-4-e2b-it-qat-mobile`（后两个若能加载）无论如何都进入。按 3.5–3.7 跑。

**阶段 C：降低成本的对照（3.10）。** 所有候选测完后，按下面的排名取前两名，**重新下载**这两个（同一 revision），跑完 3.10 后再删：先比 JSON 一次解析率，相同再比 strong 对 weak 的配对排序率，再相同取体积小的。报告里写出排序依据。

**结束时**：报告写完后，先打印字面路径 `/Users/fredcu/Project-work/isc-OD-0`，`du -sh` 记下大小，再 `rm -rf` 它（Fred 要求不留测试文件；以后需要时重新下载）。

### 3.3 允许改动的路径
`tools/ondevice-eval/`（含 fixtures）、`docs/handoffs/OD-3-completed.md`、`docs/handoffs/OD-3-data/`，以及 `Services/LLMClient.swift` 和 `Tests/ProviderTests.swift` 里下面 3.4 说的那一处**不改行为**的提取。不改其他产品代码。

### 3.4 复用产品提示词（已完成，不要再改）
`evaluate` 的 user 提示现在写在 `LLMClient.evaluate(...)` 方法体里（历史和指标块也是内联拼的），评测工具没法复用。做法：
1. 先在 `Tests/ProviderTests.swift` 里加一条测试：固定入参（含历史 2 条、有指标 / 无指标各一种、`hasNext` 真假各一种），用现有的 `StubURLProtocol` 抓到发出的 user 消息，和测试里写死的期望字符串逐字比较。**在改产品代码之前先让它通过**。
2. 把拼 user 提示的部分原样提成 `LLMClient` 上的 `static func evaluatePrompt(question:transcript:earlier:hasNext:metrics:) -> String`（签名与 `evaluate` 的入参对应），`evaluate` 调用它。一个字都不要改。
3. 重跑那条测试和全部已有测试，必须仍然通过。评测工具直接调用 `LLMClient.evaluatePrompt`、`PromptLibrary.system(job:)`、`PromptLibrary.extractJSONObject` 和 `CoachReview` 的解码，和产品一致。

### 3.5 测试输入（`tools/ondevice-eval/fixtures/evaluate.json`，30 条）
全部用**虚构**的公司、职位、候选人，不含 Fred 的真实 JD 和简历。
- **JD 与简历**：写 2 份虚构的 JD+简历配对（供应链/库存方向）。每份各做"普通"和"最长"两个版本：普通 = JD、简历各约 2000–3000 字符；最长 = 各填到接近 9000 字符（用真实可读的内容扩写，不要重复灌水）。30 条里 20 条用普通、10 条用最长。
- **水平标签 `tier`**：`strong` 10 条（回答具体、有结构、事实都来自简历）、`mid` 10 条、`weak` 10 条（含空泛、答非所问、语法错误多、编造简历里没有的数字）。标签是构造时就定好的，写进 fixtures。
- **历史**：`earlier` 条数 0 / 2 / 5 各约 10 条，与上面各组交叉。
- **指标**：20 条带语音指标（`SpeechMetrics`，含停顿和置信度），10 条不带（此时 `fluency`、`clarity` 必须是 `null`）。
- **`hasNext`**：真假各 15 条。
- 转写要像语音识别结果（口语、小写、缺标点、偶有识别错误），不是书面文章。

### 3.6 评测工具改动
- `EvalTask` 加 `evaluate`；候选按 3.2 的分阶段规则跑。
- 参数：温度 0.35，**输出上限 1200 token**（轻量任务的 600 装不下这个 JSON），关闭 thinking（Qwen 用 `enable_thinking: false`，Gemma 没有开关，同 OD-0）。
- 每条**跑两次**（用于稳定性）。第一次之前先预热丢弃 1 条。
- 无头命令加一个选项运行 `--tasks evaluate`；结果写 `docs/handoffs/OD-3-data/<候选>-evaluate.json`，每条记：输入摘要（JD/简历/转写字符数、tier、各开关）、两次的原始输出、各项检查结果、提示 token 数、输出 token 数、首 token 延迟、总耗时、`phys_footprint`。
- iOS 目标只要求仍能构建（`CODE_SIGNING_ALLOWED=NO`，同 OD-0），不装不跑。

### 3.7 指标（每个候选，60 次生成）
**逐次检查**（报告通过率，以及每条检查各自的失败数）：
1. 解析：`extractJSONObject` + `CoachReview` 解码首次成功（产品里失败就是 `malformedResponse`，没有重试）；
2. 分数合法：`relevance`、`specificity`、`structure`、`grammar` 都是 1–5 的整数；`fluency`、`clarity`：有指标时是 1–5 的整数，无指标时必须是 `null`；
3. 语法问题：每条 `quote` 是转写的**精确子串**；`type` ∈ {`past_tense`, `agreement`, `article`, `preposition`, `other`}；
4. 下一个问题：`hasNext` 为假时 `nextQuestion` 必须为空；为真时非空；
5. 建议回答不编造数字：`suggestedAnswer` 里出现的每个数字（含百分号、年份、金额），必须在该条输入的 JD、简历、转写或历史里出现过；
6. 点评：`notes` 不含汉字；不含 `accent`；
7. 输出没被截断（输出 token 数 < 1200）。

**质量代理指标**（没有人工标准答案，只做自洽性检查，不等于"评分准确"）：
- 四个核心分数之和（`relevance`+`specificity`+`structure`+`grammar`）按 `tier` 分组的均值和标准差；
- 配对排序率：随机取一条 `strong` 和一条 `weak`，`strong` 总分更高的比例（用全部 10×10 配对算，平局算 0.5）；`strong` 对 `mid`、`mid` 对 `weak` 同样算；
- **稳定性**：同一条两次生成的总分差的平均绝对值，以及总分差 ≤ 1 的比例；
- 编造数字的条数（上面第 5 条）单独列出。

**速度与内存**（按"普通"和"最长"两组分别报告）：提示 token 数（中位 / 最大）；首 token 延迟中位 / P95；总耗时中位 / P95；输出 token/s 中位；`phys_footprint` 峰值。最长组如果因内存或超时失败，记原始错误，不要调参数绕过。

### 3.10 第二部分：降低成本的对照（3.7 跑完之后再做）
背景：Fred 2026-11-09 要求想办法优化"输入太长"。审核方查了 `mlx-swift-lm` 3.32.3 的源码，库里已经有这些能力：`ChatSession.saveCache(to:)` 保存预填充好的 KV 缓存、`loadPromptCacheSnapshot(url:)` 加上 `ChatSession` 带 `promptCache:` 的初始化器恢复它、`GenerateParameters` 的 `kvBits` / `kvGroupSize` / `quantizedKVStart` / `maxKVSize` / `prefill.stepSize`。先读这个版本的源码（SwiftPM 检出目录里）确认接口，再动手；接口和下面描述不符就停下，把原始情况写进报告。

只用 **15 条**：30 条里全部 10 条"最长"加 5 条"普通"（普通的从 strong/mid/weak 各取 1–2 条，写死在 fixtures 里），每条每个变体**跑 1 次**。只跑 3.2 阶段 C 选出的两个候选。所有变体沿用 3.6 的参数，并复用 3.7 的逐次检查和质量代理指标；基线 = 3.7 里这 15 条的第一次生成。

| 变体 | 做法 | 想知道什么 |
|---|---|---|
| V1 前缀缓存 | （审核方 2026-11-09 改：原来的「system + "OK" 生成 1 token 再存」会在上下文里多一轮假对话，作废。）在 token 层面做，不经过 `ChatSession`：每条按产品的 system + user 两条消息、同样的 thinking 开关，用模型的处理器（`context.processor.prepare`）渲染成完整 token；同一份 JD+简历配对（同一长度版本）的所有条目取**最长公共 token 前缀**。用新建的缓存只预填充这段前缀，`savePromptCache(url:cache:state:)` 存到临时目录。每条用 `loadPromptCacheSnapshot` 恢复，把**剩余 token** 交给库的 `generate(input:cache:state:...)` 续写。无缓存的对照用同一个 `generate`、新缓存、完整 token，两条路径只差前缀是否来自缓存。如果库只能边预填充边生成，就生成后用 `trimPromptCache` 退回到前缀长度；缓存不能裁剪（Qwen3.5 这类混合架构可能如此）又找不到只预填充的办法，就停下，把原始情况写进报告。测：恢复缓存的耗时、缓存文件大小、共享前缀 token 数、首 token 延迟与基线对比。**正确性检查**：温度 0，5 条，有缓存与无缓存的输出逐字比较；不相同就写原始差异（预填充分块边界不同可能有浮点差），不要调参数掩盖。 | 重复的 JD/简历前缀能不能只付一次预填充 |
| V2 摘要 | 对每份 JD 和简历，让**同一个候选模型**生成一份摘要（JD 摘要 ≤ 800 字符、简历事实摘要 ≤ 1200 字符；摘要提示由你写，要求只保留原文里有的事实，不新增任何数字；记下摘要提示全文）。然后 system 提示改用摘要版本。测：摘要生成耗时和长度、摘要里出现的数字有没有不在原文里的（编造检查）、system 提示 token 数下降多少、评分各项指标与基线对比。 | 把长文本压成短文本后，输入成本降多少、评分质量掉多少 |
| V3 精简输出 | 同一输入，评分提示只要求 `relevance`、`specificity`、`structure`、`grammar`、`fluency`、`clarity`、`grammarIssues`、`notes`，不要 `suggestedAnswer`、`nextQuestion`、`isFollowUp`。提示文本由你基于产品的 `evaluatePrompt` 删减，不改其余句子。测：输出 token 数、总耗时、各分数与基线（同一条）的差。 | 每次评分的解码时间主要花在哪，砍掉长字段能省多少 |
| V4 KV 缓存量化 | 只在 10 条"最长"上，`kvBits` 设 8 和 4（`kvGroupSize` 64，`quantizedKVStart` 0）。测：`phys_footprint` 峰值、首 token、总耗时、评分各项与基线的差。 | 长提示时内存能省多少、质量掉多少 |

报告里为这四个变体各出一张和基线并排的表，并写明：**每个变体在 Mac 上相对基线的变化量**（首 token、总耗时、提示 token、内存峰值、检查通过率、总分平均绝对差）。不要写"可行"或"推荐"，那是审核方的事。

### 3.8 不做
选型结论、改产品提示词（除 3.4 的原样提取）、真机运行、LM Studio / OpenAI 对照、改 `Services/` 里除 `LLMClient.swift` 以外的产品文件。

### 3.9 验收
- 产品测试：`xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-3/dd.noindex test` 全部通过（含 3.4 的新测试）。
- 评测工具：`tools/ondevice-eval` 里 `xcodegen generate`，macOS 目标构建并无头运行完两个候选；iOS 目标 `CODE_SIGNING_ALLOWED=NO` 构建成功。
- 完成报告：阶段 A 的摘要表（13 个候选，加 Mac 上的峰值内存一栏）；进入阶段 B 的候选和依据；阶段 B 每个候选一张指标表（3.7 全部项）；阶段 C 选出的两个和依据，以及 3.10 四个变体的对比表；所有「不可用」候选的原始错误；每个候选各挑 **3 条原始输出**（strong / mid / weak 各一条）贴在报告里，供审核方人工看；列出所有失败项的原始错误；`fixtures/evaluate.json` 的构造说明（虚构公司名、两份 JD/简历各自的字符数）。
- 「未验证」必须写明：iPhone 上的内存、首 token、发热没测；没有人工标准答案，分数是否"准"没验证；LM Studio 对照没做。
- 构建清理按 1.3，路径用 `isc-OD-3`。

---

## 4. 审核方备注（执行端不用管）
- **OD-2 预案（HF 导入，Fred 2026-11-09 要求过，OD-1 之后再写规格）**：输入 `owner/repo`，先请求 `https://huggingface.co/api/models/<id>` 看文件清单和大小。必须是 MLX 格式（`config.json`、`*.safetensors`、tokenizer 文件齐全）；`model_type` 要在所链接的 `mlx-swift-lm` 版本支持范围内；受限（需登录）仓库不支持；总大小超过内存门槛直接拒绝（iOS 因内存超限被系统杀掉无法捕获，必须在下载前拦）；只允许 `huggingface.co` 的 https，按 HF 给的 sha256 校验；启用前先跑一遍 OD-0 的自动检查，不过关不启用；显示许可证。导入的模型也只服务轻量任务。
- **模型调研结论（审核方 2026-11-09）**：判断依据是 iPhone 17 Pro Max 单 App 约 6 GB（开发者论坛实测，`increased-memory-limit` 不提高；不是 Apple 官方数字）。Gemma 4 E2B 按 Fred 要求回到候选（英文提示重测）。Ternary Bonsai 8B / 4B（第一代，标准 MLX 2-bit）加入候选。排除：Bonsai 2 系列（含 Fred 在 LM Studio 手机版看到的 Ternary Bonsai 2 4B；`model_type` `prism_hadamard_qwen35`，需要激活值 Hadamard 变换，`mlx-swift-lm` 3.32.3 和 2026-11-09 的 main 都不支持，只有 Python 的 mlx-vlm 0.7.8 支持，等上游 Swift 支持再加）、1-bit Bonsai（4B/8B/27B，都要 PrismML 的 mlx-swift 分支）、Bonsai 27B（1-bit，4K 上下文峰值约 5.9 GB，要换 PrismML 的 mlx-swift 分支，iPhone 上解码约 11 tok/s）、Qwen3-8B 和 Qwen3.5 9B（权重 4.6–6 GB）、LFM2.5 8B-A1B（4.76 GB）、Ornith 9B（写代码的 agent 模型，只有 GGUF）、Apple Foundation Models（OD-0 wordCard 26.7%）、LFM3（mlx-community 没有 MLX 版，且 3.32.3 不认这个架构）。
- **OD-1 之后的待决事项**：(1) E4B 普通版在 Mac 上峰值 4.18 GiB，iPhone 单 App 上限约 6 GB，长提示时几乎没有余量，被系统杀掉无法捕获。OD-3 后看 `qat-mobile` 版能否替代。(2) 需要 Fred 在开发者账号给 iOS App ID 打开 Increased Memory Limit capability，然后才能加权限、真机安装。(3) 下载速度：OD-0 时单连接约 1.5 MB/s，Qwen 2.9 GB 要约 30 分钟；OD-1 冒烟会给出产品下载器的真实速度，慢再另立项做分段并行。
- PV-1 已通过，但还需要 Fred 用真实 OpenAI key 试一次（模型 ID 由 Fred 填）；`temperature` 不发是我的保守选择，若 Fred 觉得输出太发散，再单独加。
- `earlier.suffix(5)` 已经只带最近 5 题，`max_tokens` 只是上限不是花费，所以都不动；等 PV-1 的用量日志有真实数据再决定要不要精简 `evaluate` 的历史。
- 旧备注：单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 旧备注：如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
