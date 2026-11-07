# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

只做下表这一件事，不做表外的事；规格没写到的地方先停下，在报告里说明，不要自行扩大范围。

| 顺序 | 任务 | 内容 | 完成报告 |
|---|---|---|---|
| 1 | WD-3 试用问题修复 | Fred 在 iPhone 上试用 WD-2 发现 2 个问题，见第 3 节 | `docs/handoffs/WD-3-completed.md` |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1、QS-1、PH-1、BR-1、WD-1、WD-2（审核见 `docs/handoffs/<任务>-review.md`；WD-1、WD-2 待提交，WD-3 的改动会和它们一起在工作区里，这是预期的）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 里出现的路径，**只要在下面清单内就是预期的，不要停**（这些是已通过审核、尚未提交的 WD-1/WD-2 改动和审核文档，不是别人的工作）：
     - 已修改：`CHANGELOG.md`、`InterviewSpeakingCoach.xcodeproj/project.pbxproj`、`Models/InterviewModels.swift`、`Models/PronunciationPractice.swift`、`Services/LLMClient.swift`、`Services/SpeechInput.swift`、`Services/SpeechMetrics.swift`、`Services/SpeechOutput.swift`、`Tests/PronunciationPracticeTests.swift`、`Tests/SpeechMetricsTests.swift`、`ViewModels/InterviewCoach.swift`、`Views/HistoryView.swift`、`Views/InterviewView.swift`、`Views/PronunciationView.swift`、`Views/RootView.swift`、`Views/WeakPointsView.swift`、`next-execute-prompt.md`；
     - 未跟踪：`Models/PracticeWord.swift`、`Models/WordDrill.swift`、`Services/PracticeWordStore.swift`、`Tests/PracticeWordTests.swift`、`Tests/WordDrillCoachTests.swift`、`Tests/WordDrillTests.swift`、`ViewModels/WordDrillCoach.swift`、`Views/WordDrillView.swift`、`docs/handoffs/WD-1-*.md`、`docs/handoffs/WD-2-*.md`、`docs/handoffs/WD-3-*.md`、`docs/design/`、`docs/SPEECH_ASSESSMENT_PLAN.md`；
     - 只有清单**以外**的路径出现才停下并报告。该命令只看 `InterviewSpeakingCoach` 目录；上一级仓库里兄弟项目（`Depthrift` 等）的改动不在其中，也不是你的，别动。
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

## 3. WD-3：单词训练试用问题修复

审核方查了 LM Studio 服务端日志（`~/.lmstudio/server-logs/2026-11/2026-11-07.1.log`，只读，别改）和代码，原因如下。

### 3.1 词卡经常「无法解析模型返回的内容」
- 日志里 16:28 和 16:30 两次 `health` 词卡请求，模型都返回了合法 JSON，但 `"syllables": "health"` 是**字符串**而不是数组；`WordCard` 按 `[String]` 解码，整条被丢弃（`LLMClient.parseWordCard` → `malformedResponse`）。模型其余字段都对。
- 16:11 还有一次返回 `content` 为空（`finish_reason: stop`，`completion_tokens` 810），会报「空响应」。
- 修法（`Models/PracticeWord.swift`、`Services/LLMClient.swift`、`Tests/`）：
  1. `WordCard` 自定义 `init(from:)`，宽松解码：`ipa` 必须有；`syllables` 数组或字符串都收（字符串按 `·` `-` `/` 空格切，没有分隔符就当一个音节）；`stressIndex` 整数或数字字符串，缺省 0；`tip` 缺省 `""`；`pitfall` 可选；`examples` 数组或单个字符串，缺省 `[]`。编码格式不变（旧存盘文件照常能读）。拼回去对不上的音节仍由 `WordCard.validated` 清空，这条不动。
  2. `wordCardPrompt` 里加一句明确格式：`"syllables" must be an array of strings, e.g. ["re","plen","ish","ment"]; "stressIndex" is an integer.`
  3. `LLMClient.wordCard`：遇到 `malformedResponse` 或 `emptyResponse` 自动再请求**一次**，仍失败才抛出（界面的「重试」按钮保留）。
  4. 新增测试：用日志里那份真实响应（带 ```json 围栏、`syllables` 为字符串）能解析成功；`syllables` 为数组、`stressIndex` 为字符串、缺 `pitfall` 各一例；缺 `ipa` 仍失败。

### 3.2 单词列表一直是空的，没有「训练里识别不清的词」
- 现在词只会通过三个按钮手动进词库（评分卡「练习这些词」、弱项汇总「练习」、句子分段「练习没对上的词」）。空列表上的灰字「训练里识别不清的词会出现在这里」暗示会自动出现，实际不会；而列表按「被标次数」排序的设计也假定了自动累计。这是审核方 3.4 规格的缺口，不怪执行端。
- 修法（`ViewModels/WordDrillCoach.swift`、`ViewModels/InterviewCoach.swift` 或 `Views/RootView.swift`（只接线）、`Tests/`）：
  1. **新回答自动收词**：每条面试回答的评分指标（`metrics.lowConfidenceWords`）生成后，自动走现有 `addInterviewWords(from:)`（过滤功能词、校验、同一条回答不重复计数，这些规则已有，不改）。不跳页、不弹提示。
  2. **升级回填，只做一次**：`WordDrillCoach` 首次启动时（用 `UserDefaults` 键 `wordDrillBackfillDone` 记录），扫 `SessionStore.loadAll()` 里**最近 30 天**的面试回答（和弱项汇总默认范围一致），逐条走 `addInterviewWords(from:)`。做完才置标记；删除的词不会因下次启动被再加回来（新回答里再次识别不清则正常再加）。
  3. 手动添加、三个按钮入口保持不变。
  4. 新增测试（临时目录，不碰真实 `Documents`）：自动收词加入且计数为 1、同一条回答再来一次计数仍为 1；回填只处理 30 天内的回答、功能词被过滤、第二次启动不再回填、回填后删掉的词第二次启动不回来。
- 不改 `PracticeWordList`、`DrillRules`、WD-1 的规则。

### 3.3 验证与范围
- 允许改动：上面列出的文件、`CHANGELOG.md`、`docs/handoffs/WD-3-completed.md`。
- macOS 全部测试全绿（贴总数）；iOS 构建成功；iPhone 模拟器（复用 `Test - iPhone 18 Pro Max`）截图一张：有历史数据时单词列表出现词。模拟器的数据目录没有历史时，可临时放一份测试会话 JSON，验证完恢复并 `cmp`；报告写清做了什么。**不要装真机，不要装 `/Applications`。**
- 报告列出新增界面文字（预期：无）。

## 4. 审核方备注（执行端不用管）
- 单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
