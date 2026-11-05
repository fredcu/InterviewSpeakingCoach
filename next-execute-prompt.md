# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
## 本次要做的

先读 `AGENTS.md` 和第 1 节通用规则，然后做 **RA-1**（第 2 节），写一份完成报告。

| 任务 | 内容 | 完成报告 |
|---|---|---|
| RA-1 | 非严格模式下重答上一题 | `docs/handoffs/RA-1-completed.md` |

已通过：PB-1、SA-B、SA-C（审核见 `docs/handoffs/<任务>-review.md`）。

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

## 2. 任务 RA-1：重答上一题

### 2.1 背景（Fred 2026-11-05）

非严格模式下，一题评完后 App 立刻换到下一题。Fred 想看完反馈后自己选：再答一次刚才那道题，还是进入下一题。可以反复重答。

### 2.2 行为

- **只在非严格模式**（`session.strictMode == false`）。严格模式下不出现任何新按钮，行为不变。
- **入口**：`phase == .ready` 且本场至少有一条回答时，`actionPanel` 里「开始说话」下面加一个 `.bordered` 按钮 `Label("重答上一题", systemImage: "arrow.uturn.backward")`。`phase == .finished` 且不是「提前结束」时（最后一题评完正常结束），也显示这个按钮，用来重答最后一题。
- **点了以后**：
  - 把当前的下一题（题目文字 + 对应的 `QuestionBankItem?`）暂存起来，不丢、不重新出题，也不再消耗题库。
  - 题目换回上一题（最后一条回答的题目）；如果上一题来自题库，恢复它的 `QuestionBankItem`，示范照常显示（模型生成的示范按题目文字缓存，直接复用）。
  - `phase` 回到 `.ready`；`finished` 时点的，清掉 `session.finishedAt`。朗读设置开着时朗读题目。
  - 按钮换成 `Label("回到下一题", systemImage: "arrow.uturn.forward")`，点了恢复暂存的下一题（从 `finished` 进来的就回到 `finished` 并恢复 `finishedAt`）。
- **重答评完以后**：
  - 存成一条新的 `InterviewExchange`，标记为重答（新增可选字段 `isRetry: Bool?`，旧 JSON 必须仍能解码）。原来那条保留。
  - 调 `evaluate` 时 `hasNext` = 有没有暂存的下一题；忽略模型返回的 `nextQuestion` / `isFollowUp`。
  - 有暂存的下一题 → 换到它，`.ready`；没有（重答的是最后一题）→ `.finished`，设 `finishedAt`。
  - 评完仍然可以再点「重答上一题」，再答同一题。
- **计数**：重答不算题数。新增计算属性（例如 `InterviewSession.answeredQuestionCount`，统计 `isRetry != true` 的回答），用于：`processPendingAnswer` 里的 `isFinal`、`InterviewView` 的进度（`InterviewView.swift:69-74`）、`HistoryView.swift:23`。严格模式那行「已保存 N 段回答」不变。
- **复盘**：`ExchangeCard` 标题里，重答的那条在题号后加「· 重答」。其他不变。
- 识别为空、评分失败、重试分析、提前结束、`reset` 在重答状态下都要正常：评分失败后「重试分析这段录音」仍按重答处理；`reset` 和 `start` 清掉暂存。
- 不改 `evaluate` 的提示词和评分逻辑。

### 2.3 写法要求

- "评完之后下一步去哪"写成纯函数（输入：是否重答、是否有暂存的下一题、是否最后一题、模型评审结果、剩余题库；输出：下一题来源或结束），原来的 `selectNextQuestion` 保留并复用，单测覆盖。
- 状态放在 `InterviewCoach`，不新建类型以外的文件。

### 2.4 允许改动的路径

- `Models/InterviewModels.swift`、`ViewModels/InterviewCoach.swift`、`Views/InterviewView.swift`、`Views/HistoryView.swift`、`Tests/`。
- 不改 `project.yml`、`Support/`、`Resources/`。新增测试文件后运行 `xcodegen generate`。

### 2.5 测试（`Tests/`）

- 计数：有重答时 `answeredQuestionCount` 不含重答。
- 下一步：普通回答沿用原规则；重答且有暂存 → 暂存的题；重答且没暂存 → 结束；普通回答在最后一题 → 结束。
- `InterviewExchange` 旧 JSON（无 `isRetry`）能解码；新字段能来回编码。
- 现有 30 个测试保持通过。

### 2.6 验证（全部要跑，结果写进完成报告）

```
cd /Users/fredcu/Project/InterviewSpeakingCoach
xcodegen generate
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-RA-1/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-RA-1/dd.noindex build
```

- 不装真机、不装 `/Applications`、不启动模拟器。
- 结束时按 1.3 清理构建产物。
- 报告逐条写出：入口按钮、暂存与恢复、重答评完的去向、计数、复盘标注分别在哪段代码（文件:行）。

