# PB-1 开发文档：录音回放可停止 + SA-A 遗留修正

执行流程、验证和完成步骤见 `docs/handoffs/PB-1-execute.md`。

## 1. 问题（Fred 2026-11-05 在 iPhone 上发现）

点「回听」后：没有暂停或停止按钮；切到其他标签页或离开页面，录音继续播放。

### 原因（审核方已查明）

`Services/SpeechOutput.swift`：

- `playRecorded(_:)` 创建 `AVAudioPlayer` 播放，但类里**没有任何停止播放的方法**，也不记录正在播哪一段。
- `stopSpeaking()` 只停语音合成（读题），不停录音回放。`InterviewCoach` 的 `beginAnswer`、`endEarly`、`reset` 都只调 `stopSpeaking()`，所以**开始录下一题时上一段回放还在播**，声音会被麦克风录进去。
- `ExchangeCard`（`Views/InterviewView.swift`）的「回听」按钮只有一种状态。
- `InterviewView`、`SessionDetailView`（`Views/HistoryView.swift`）都没有在消失时停播；`TabView` 切标签时页面不会被销毁，播放器一直活着。

## 2. 要做的

### 2.1 `SpeechOutput`
- 新增 `@Published private(set) var playingFilename: String?`：正在回放的录音文件名，没在播为 nil。
- 新增 `stopPlayback()`：停止并释放播放器，`playingFilename = nil`。
- `stopSpeaking()` 改为同时停止读题和录音回放（所有现有调用点因此一并修好）。如改名为 `stopAll()`，同步改全部调用点。
- `say(_:)` 开始读题前停止回放；`playRecorded(_:)` 开始前停止读题和上一段回放（已有一半）。
- 播放自然结束或解码出错时 `playingFilename` 回到 nil：实现 `AVAudioPlayerDelegate`（`audioPlayerDidFinishPlaying`、`audioPlayerDecodeErrorDidOccur`），回调里切回主线程更新。

### 2.2 回听按钮
- `ExchangeCard` 增加 `isPlaying: Bool` 参数。
  - 没在播：`Label("回听", systemImage: "play.circle")`，点了开始播放。
  - 正在播这一段：`Label("停止", systemImage: "stop.circle")`，点了停止。
- 两个调用点（`InterviewView`、`SessionDetailView`）传入 `isPlaying: player.playingFilename == exchange.recordingFilename`（`InterviewView` 用 `coach.audio`），按钮动作改为"在播就停，不在播就播"。
- 只做播放/停止，不做暂停/继续、不做进度条。

### 2.3 自动停止
- `InterviewView`、`SessionDetailView` 加 `.onDisappear` 停止回放（切标签页、返回上一页都会触发）。
- App 进入后台时停止回放和读题：在 `App/InterviewSpeakingCoachApp.swift` 或 `RootView` 用 `@Environment(\.scenePhase)`，变为非 `.active` 时调用。两处 `SpeechOutput` 实例（`InterviewCoach.audio` 和 `SessionDetailView` 的 `player`）都要停到：可用通知（`NotificationCenter`）或在各自视图里监听 `scenePhase`，选最简单的一种。
- `InterviewCoach.beginAnswer` 开始录音前必须已停止回放（2.1 改好后自然满足，确认一下）。

### 2.4 SA-A 遗留（见 `docs/handoffs/SA-A-review.md`「遗留」1–3）
1. **语法问题逐条容错**：`CoachReview.grammarIssues` 解码时逐条解码，缺 `quote` 或 `correction`（或类型不对）的条目丢掉，其余保留；整份评分不能因此失败。
2. **提示词数字格式化**：`LLMClient.evaluate` 的指标块里，秒数保留 1 位小数，置信度保留 2 位。
3. **语速按词数**：`SpeechMetrics.calculate` 的词数按每个片段 `word` 里以空白分隔的词计数（`had a` 算 2 个），不是片段数。

## 3. 允许改动的路径

- `Services/SpeechOutput.swift`、`Services/LLMClient.swift`、`Services/SpeechMetrics.swift`
- `Models/InterviewModels.swift`
- `ViewModels/InterviewCoach.swift`
- `Views/InterviewView.swift`、`Views/HistoryView.swift`、`Views/RootView.swift`
- `App/InterviewSpeakingCoachApp.swift`
- `Tests/`

不改 `project.yml`、`Support/`、`Resources/`。不新增源文件（不需要 `xcodegen generate`）；确需新增时先在报告说明理由。

## 4. 测试（`Tests/`）

- `SpeechOutput` 的状态逻辑不易单测，不强求；如抽出纯逻辑可测。
- `CoachReview`：`grammarIssues` 中一条缺 `quote`、一条完整 → 解码成功，只剩完整那条。
- `SpeechMetrics`：片段 `"had a"`、`"them in the"` 时词数按 5 个词计算 WPM。
- 现有 15 个测试保持通过；第 3 条若改变了原有测试的预期值，改预期并在报告里说明。

## 5. 不做

- 不做暂停/继续、进度条、倍速。
- 不改识别、评分流程；不做 SA-B 的内容。
