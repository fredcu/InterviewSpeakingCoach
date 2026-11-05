# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
## 本次要做的

先读 `AGENTS.md` 和第 1 节通用规则，然后只做 **PR-1 返工第 1 次**：第 3.9 节列的 3 处。不改别的。

| 任务 | 状态 | 完成报告 |
|---|---|---|
| FB-1 | 已通过（`docs/handoffs/FB-1-review.md`），尚未提交 | — |
| PR-1 | 返工第 1 次（`docs/handoffs/PR-1-review.md`） | 在 `docs/handoffs/PR-1-completed.md` 末尾追加「返工第 1 次」一节 |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1。

之后（不在本次）：PR-1 审核通过后做音素评分（`docs/SPEECH_ASSESSMENT_PLAN.md` 阶段 C），规格由审核方届时写入本文件。本次不要做。

**工作区说明**：FB-1 和 PR-1 第 1 轮的改动都还没提交，留在工作区里，是本次的起点。1.1 节第 2 条（工作区无输出）本次不适用；改为确认 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 和 `docs/handoffs/PR-1-completed.md` 里记的那份一致（多出 `docs/handoffs/FB-1-review.md`、`docs/handoffs/PR-1-review.md` 和本文件的改动是正常的）。不一致就停下报告。不要 reset 或丢弃任何改动。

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

## 3. 任务 PR-1：发音练习（返工第 1 次，见 3.9）

### 3.1 背景（Fred 2026-11-05）

Fred 要一个单独练发音和口音的地方：看一句英文 → 录音（录的同时显示转写）→ 回放 → 模型点评 → 重试。

**能力边界（必须照此实现，并写进提示词）**：现在只有 Apple 识别的转写、词级置信度和停顿，没有音素级评分（音素引擎是 `docs/SPEECH_ASSESSMENT_PLAN.md` 阶段 C，未做）。所以点评只能基于「识别器听成了什么、哪些词没把握、语速停顿」，推断"哪些词可能不容易被听懂"，不能声称判断了口音或音素。

### 3.2 练习句的来源

- 从题库示范回答里随机抽**一句**（不是整段）。示范回答整段有 120–180 词，太长：转写对比会变乱，点评也抓不住重点；一句话正好能反复练，而且是 Fred 面试里真要说的话。
- 拆句写成纯函数：按 `.`、`?`、`!` 后跟空白或结尾拆分（不在 `e.g.`、`i.e.`、`Mr.`、`Dr.`、数字小数点处拆）；去首尾空白；只保留 6–30 个词的句子。
- 题库没有可用句子时，用代码里固定的 5 句（取自 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 6 节的方向，供应链/库存工作经历，例如 "I was responsible for inventory planning and replenishment."），不显示额外说明文字。
- 句子下方显示它来自哪道题（题库题目，`.footnote`、`.secondary`）；用固定句时不显示。
- 按钮 `Label("换一句", systemImage: "shuffle")`：随机换另一句（不和当前句重复，只有一句时不变）。换句时清空本句的尝试记录。

### 3.3 页面（新标签页）

- `RootView` 新增一个标签，放在「面试训练」和「训练历史」之间：`Label("发音练习", systemImage: "waveform.and.mic")`，新视图 `Views/PronunciationView.swift`，新视图模型 `ViewModels/PronunciationCoach.swift`。
- 从上到下：练习句（`.title3`，可选中文字）→ 来源题目 → 「换一句」「听标准读音」（用现有 `SpeechOutput.say` 朗读这句）→ 录音按钮 → 录音中的实时转写面板 → 尝试记录。
- 录音：`Label("开始录音", systemImage: "mic.fill")` / 录音中 `Label("结束", systemImage: "stop.circle.fill")`（`.tint(.red)`）。录音中实时显示转写，复用 `SpeechRecordingPanel`：把它改成 internal 共用，加一个参数控制是否显示"当前为按回合录制"那行提示（面试页显示，发音练习页不显示）。
- 麦克风共用：`PronunciationCoach` 使用 `InterviewCoach` 的同一个 `SpeechInput` 和 `SpeechOutput` 实例（通过初始化传入）。面试正在录音或评分时，发音练习的录音按钮禁用；发音练习录音时，面试页的「开始说话」禁用。
- 结束录音后生成一条**尝试**（attempt），新的在最上面，每条显示：
  - 转写文字；目标句和转写的逐词对比：漏掉或被听成别的词的目标词用强调色标出（对比写成纯函数：两边转小写、去标点，按最长公共子序列对齐，输出每个目标词是「对上 / 没对上」）；
  - 识别不清的词（`lowConfidenceWords`）、WPM；
  - 回放控件：复用 PB-1/SA-C 的 `playbackControls` + `PlaybackProgressTrack`（把它们从 `ExchangeCard` 抽成 internal 视图共用，`ExchangeCard` 外观不变）；
  - 模型点评：加载中显示 `ProgressView`；失败显示错误和「重试」。
- 「重试」= 再录一次同一句，生成新的尝试；旧尝试保留在下面。
- 尝试记录只在内存里，不写会话 JSON，不进训练历史和弱项汇总。录音文件照常写进 `Recordings`，由现有孤儿清理在 24 小时后删除。切走标签不清空，只有换句才清空。

### 3.4 模型点评

- `LLMClient.pronunciationFeedback(target:transcript:mismatchedWords:metrics:)`，用现有系统提示，`temperature`、超时沿用。
- 用户提示必须包含：目标句；转写（注明来自语音识别，可能有识别错误）；没对上的目标词；识别不清的词和置信度；WPM、长停顿。要求：
  - 用简短中文写，最多 3 条，每条引用具体的英文词；
  - 重点是"哪些词可能没被听清、怎么说更清楚"（重音位置、词尾辅音、连读、语速、停顿位置），措辞用"可能"；
  - 明确告诉模型：不能据此判断音素或口音，不要给口音打分、不要说"你的口音像……"；
  - 全部对上且没有识别不清的词时，简短肯定，再给一条最值得注意的节奏或重音建议；
  - 纯文本，不要 markdown。
- 每次尝试结束都自动请求一次点评。

### 3.5 允许改动的路径

- 新增 `Views/PronunciationView.swift`、`ViewModels/PronunciationCoach.swift`，可新增 `Models/PronunciationPractice.swift`（拆句、对比纯函数）
- `Views/RootView.swift`、`Views/InterviewView.swift`（只为抽出共用的回放控件和录音面板）、`ViewModels/InterviewCoach.swift`（只为共享 `SpeechInput`/`SpeechOutput` 和录音互斥）、`Services/LLMClient.swift`、`Tests/`
- 新增文件后运行 `xcodegen generate`。不改 `project.yml`、`Support/`、`Resources/`。

### 3.6 测试

- 拆句：缩写和小数不拆；6–30 词过滤；`?`、`!` 结尾；没有标点的整段。
- 随机抽句：排除当前句；只有一句时不变；题库为空时用固定句。
- 逐词对比：完全一致；漏词；替换词；大小写和标点不同算一致；转写为空。
- 现有测试保持通过。

### 3.7 验证

```
cd /Users/fredcu/Project/InterviewSpeakingCoach
xcodegen generate
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-PR-1/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-PR-1/dd.noindex build
```

- 写明测试数和失败数。不装真机、不装 `/Applications`、不启动模拟器。按 1.3 清理。
- 报告写出抽句、对比、录音互斥、回放复用、点评请求和提示词分别在哪段代码（文件:行），并贴出点评提示词全文。

### 3.8 不做

- 不做音素级评分、不加新依赖、不调 LM Studio 设置。
- 不保存练习历史；不做"自定义输入句子"。

### 3.9 返工第 1 次（审核 2026-11-05，见 `docs/handoffs/PR-1-review.md`）

只改这 3 处，其余保持第 1 轮的样子：

1. **点评失败的「重试」只重新请求点评。** `PronunciationView` 的 `feedbackError` 分支现在调用 `coach.beginRecording()`，改成调用新的 `PronunciationCoach.retryFeedback(for: attempt.id)`：用这条尝试已有的转写、没对上的词和 `metrics` 重新请求，期间显示 `ProgressView`，成功后显示点评。不重新录音，不新增尝试。为此 `PronunciationAttempt` 需要保存目标句和没对上的词（或能从已有字段算出）。
2. **题库改了要能抽到新句子。** 不要在 `init` 里只读一次：每次「换一句」时重新读题库并拆句；发音练习页出现时（`onAppear`），如果当前句已不在新的句子列表里（题目被删或示范被改），换一句。当前句仍在列表里时不换，尝试记录不清空。
3. **尝试编号**：仍然新的在最上面，但第一次录的是「尝试 1」，最新的编号最大（编号 = `attempts.count - index`）。

测试：
- `retryFeedback` 的状态变化不好单测，至少把"用尝试已有字段组装点评请求参数"写成纯函数并测试；
- 重新读题库后的选句逻辑写成纯函数测试：当前句仍在列表中 → 不换；不在 → 换成列表里的另一句；列表为空 → 用固定句。
- 现有 52 个测试保持通过。

验证命令同 3.7（`-derivedDataPath ~/Project-work/isc-PR-1/dd.noindex`），按 1.3 清理。报告写出 3 处改动的文件:行，以及实际运行的命令和结果。

