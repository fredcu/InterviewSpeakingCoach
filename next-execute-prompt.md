# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
## 本次要做的

先读 `AGENTS.md` 和第 1 节通用规则，然后做 **WK-1**（第 2 节）。按 2.2 → 2.3 → 2.4 的顺序做，写一份完成报告。

| 任务 | 内容 | 完成报告 |
|---|---|---|
| WK-1 | 跨场弱项汇总；孤儿录音清理防误删 | `docs/handoffs/WK-1-completed.md` |

已通过：PB-1、SA-B、SA-C、RA-1（审核见 `docs/handoffs/<任务>-review.md`）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 无输出。

   任一不符就停下，报告实际输出，不要自行修正。
3. 临时目录：`~/Project-work/isc-<任务编号>/`。

### 1.2 不做
- 不提交、不推送、不建分支或 worktree、不 `git reset` / `git clean` / `git add -A`。
- 不装真机、不改 LM Studio 设置、不碰兄弟项目。
- 只改任务里"允许改动的路径"；超出时先停下，在报告里说明理由。

### 1.3 构建清理
按 `AGENTS.md`「构建产物」：
- 每次 `xcodebuild` 传 `-derivedDataPath ~/Project-work/isc-<任务编号>/dd.noindex`；结束时先打印完整字面路径，再删除该路径。
- 运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删除列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删）。再跑一次，报告删了几个、共多大。

### 1.4 完成报告
- 写到上表"完成报告"一栏的路径，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
- 不要改本文件；任务状态由审核方更新。
- 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
- 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。

---

## 2. 任务 WK-1：跨场弱项汇总

### 2.1 背景（Fred 2026-11-05）

每题的语法问题、识别不清的词、长停顿都已经存在会话 JSON 里（`CoachReview.grammarIssues`、`SpeechMetrics.lowConfidenceWords`、`SpeechMetrics.longPauses`），但只能一场一场翻。Fred 要一个页面把多场的弱项汇总起来，看出哪些错误反复出现，并能直接拿出错的那道题再练。

另外 SA-C 审核留下一个数据安全问题：`SessionStore.cleanOrphanRecordings` 用 `loadAll()` 收集被引用的录音，而 `loadAll()` 静默跳过读不出的会话 JSON，那些会话的录音会在 24 小时后被当成孤儿删掉。

### 2.2 先修：孤儿清理防误删

- `SessionStore` 加一个内部函数，读取 `Sessions` 目录时同时返回「读不出的 JSON 文件数」（文件存在但读取或解码失败）。`loadAll()` 对外行为不变。
- `cleanOrphanRecordings`：只要有一个会话 JSON 读不出，本次**整个跳过**清理，不删任何文件。
- 为了测试，加可传入根目录的内部版本（例如 `cleanOrphanRecordings(in:now:)`），对外接口不变。

### 2.3 弱项汇总

**入口**
- `HistoryView` 列表最上面加一行 `NavigationLink`，`Label("弱项汇总", systemImage: "chart.bar.doc.horizontal")`，进入新页面 `WeakPointsView`。没有任何训练记录时不显示这一行。

**范围**
- 页面顶部一个分段 `Picker`：「最近 7 天」「最近 30 天」「全部」，默认「最近 30 天」，按会话 `startedAt` 过滤。选择存在 `@AppStorage`。
- 统计所有回答，包括重答（`isRetry == true`）和严格模式的会话。

**内容**（三个 `Section`，空的 Section 不显示；三个都空时用 `ContentUnavailableView("这段时间没有记录到弱项", systemImage: "checkmark.circle")`）

1. 「语法」：按 `GrammarIssueType` 分组，每行显示类型中文名和次数，按次数从多到少。中文名：`past_tense` 过去时、`agreement` 主谓一致、`article` 冠词、`preposition` 介词、`other` 其他（写成 `GrammarIssueType` 的计算属性）。点一行进入详情列表，每条显示 `quote → correction`、所属题目、日期（`.abbreviated`），新的在前。
2. 「识别不清的词」：把 `lowConfidenceWords` 的词转小写、去掉首尾标点后按词计数，显示前 20 个，次数从多到少，同次数按字母顺序。每行显示词和次数。不做详情页。
3. 「长停顿」：一行写总次数和平均每段回答几次（保留一位小数，只算有 `metrics` 的回答）；下面列出停顿前最常见的词（`afterWord`，同上规整），前 10 个和次数。

**用这道题练习**
- 语法详情里的每一条，右侧一个 `.borderless` 按钮 `Label("练这道题", systemImage: "arrow.triangle.2.circlepath")`。
- 点了以后：切到「面试训练」标签，开一场新面试，第一题就是这道题，后面照常出题（题库打乱，排除和这道题文字相同的那一题）。如果题库里有文字相同的题（去首尾空白、不分大小写），用题库的示范回答。
- 只有当前没有进行中的面试时（`phase` 是 `.idle` / `.finished` / `.failed`）按钮才可用；否则禁用。
- 实现：`InterviewCoach.start(settings:firstQuestion:)`（`firstQuestion` 默认 `nil`，`nil` 时行为和现在完全一样）；`RootView` 的 `TabView` 加 `selection`，用一个闭包或绑定把"切到面试训练"传给 `HistoryView` → `WeakPointsView`。不引入全局单例。

**写法**
- 汇总写成纯函数（例如 `WeakPointSummary.make(sessions:since:)`），放在 `Models/`，视图只负责显示。
- 不改评分提示词、不调用模型、不新增存储；全部从已有会话 JSON 现算。

### 2.4 允许改动的路径

- `Models/InterviewModels.swift`，可新增 `Models/WeakPointSummary.swift`
- `Services/SessionStore.swift`
- `ViewModels/InterviewCoach.swift`
- `Views/HistoryView.swift`、`Views/RootView.swift`，新增 `Views/WeakPointsView.swift`
- `Tests/`（可新增测试文件）
- 新增文件后运行 `xcodegen generate`；`project.pbxproj` 只允许由它改动。不改 `project.yml`、`Support/`、`Resources/`。

### 2.5 测试（`Tests/`）

- 孤儿清理：临时目录里放一个读不出的会话 JSON 和一个超过 24 小时、未被引用的录音 → 录音还在；去掉坏 JSON 后再清理 → 录音被删。
- 汇总：
  - 语法按类型计数、排序正确；详情新的在前；
  - `since` 过滤只算范围内的会话；`since == nil` 算全部；
  - 识别不清的词：`Inventory,` 和 `inventory` 算同一个词；前 20 截断；同次数按字母排序；
  - 长停顿平均值只算有 `metrics` 的回答；
  - 没有 `review` 或没有 `metrics` 的回答不出错；
  - 重答计入。
- `start(settings:firstQuestion:)` 的选题逻辑写成纯函数并测试：给定题目和题库 → 第一题是给定题目，题库里同名题被排除，同名时带上题库的示范。
- 现有 32 个测试保持通过。

### 2.6 验证（全部要跑，结果写进完成报告）

```
cd /Users/fredcu/Project/InterviewSpeakingCoach
xcodegen generate
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-WK-1/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-WK-1/dd.noindex build
```

- macOS 测试写明测试数和失败数；iOS 只编译。
- 不装真机、不装 `/Applications`、不启动模拟器（Fred 的真实历史在设备上，由审核方安装后用真实数据看）。
- 结束时按 1.3 清理构建产物。
- 报告逐条写出：清理防误删、汇总纯函数、三个 Section、范围过滤、「练这道题」的选题和切换标签分别在哪段代码（文件:行）。

### 2.7 不做

- 不做分数趋势图、不做导出、不做按岗位分组。
- 不给识别不清的词和长停顿做详情页或练习入口。
- 不改 `evaluate` 的提示词和评分逻辑。

