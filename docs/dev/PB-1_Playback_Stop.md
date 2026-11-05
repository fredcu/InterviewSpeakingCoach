# PB-1 开发文档：录音回放控制（暂停、停止、进度条）+ SA-A 遗留修正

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
- 新增发布状态：
  - `playingFilename: String?`：当前加载的录音（播放中或暂停中），没有为 nil；
  - `isPaused: Bool`；
  - `currentTime: TimeInterval`、`duration: TimeInterval`。
  全部 `@Published private(set)`。
- 新增 `stopPlayback()`：停止并释放播放器，四个状态复位（`playingFilename = nil`、`isPaused = false`、时间归 0）。
- 新增 `pausePlayback()`、`resumePlayback()`：`AVAudioPlayer.pause()` / `play()`，更新 `isPaused`。
- 新增 `seek(to: TimeInterval)`：设 `player.currentTime`（夹在 0…duration），并立即更新 `currentTime`。暂停中拖动后保持暂停。
- 播放中每 0.2 秒更新一次 `currentTime`（`Timer` 或 `Task` 循环均可）；暂停、停止、播完时停掉这个更新，不能泄漏。
- `stopSpeaking()` 改为同时停止读题和录音回放（所有现有调用点因此一并修好）。如改名为 `stopAll()`，同步改全部调用点。
- 下面所有"停止回放"都是 `stopPlayback()`（复位，不是暂停）。
- `say(_:)` 开始读题前停止回放；`playRecorded(_:)` 开始前停止读题和上一段回放（已有一半）。
- 播放自然结束或解码出错时调用 `stopPlayback()` 复位：实现 `AVAudioPlayerDelegate`（`audioPlayerDidFinishPlaying`、`audioPlayerDecodeErrorDidOccur`），回调里切回主线程更新。

### 2.2 回放控件
- `ExchangeCard` 不再只收一个 `replay` 闭包，改为收这一段的播放状态和动作（传 `SpeechOutput` 本身或一个小的状态/动作结构，选最简单的）。
- 这一段**没加载**时：只显示 `Label("回听", systemImage: "play.circle")`，点了从头播放（同时停掉其他段）。
- 这一段**已加载**（播放中或暂停中）时，显示一行控件：
  - 播放/暂停切换按钮：播放中 `pause.circle`，暂停中 `play.circle`；
  - 停止按钮：`stop.circle`；
  - 进度条：`Slider`，范围 0…`duration`，值为 `currentTime`，可拖动跳转（`seek`）；拖动过程中不被每 0.2 秒的更新抢回位置（用 `onEditingChanged` 期间暂存拖动值）；
  - 时间：`当前 / 总长`，格式 `m:ss`，等宽数字（`.monospacedDigit()`）。
  - 图标按钮要有无障碍标签：「播放」「暂停」「停止」；进度条无障碍值读出当前时间。
- 两个调用点（`InterviewView` 用 `coach.audio`，`SessionDetailView` 用 `player`）都接上。
- 不做倍速、不做波形。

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

- 时间格式函数（如 `0` → `0:00`、`65.4` → `1:05`、`599.9` → `9:59`）抽成纯函数并测试。
- `seek` 的夹取逻辑（负数 → 0，超过总长 → 总长）抽成纯函数并测试。
- `SpeechOutput` 其余与 `AVAudioPlayer` 相关的状态逻辑不强求单测。
- `CoachReview`：`grammarIssues` 中一条缺 `quote`、一条完整 → 解码成功，只剩完整那条。
- `SpeechMetrics`：片段 `"had a"`、`"them in the"` 时词数按 5 个词计算 WPM。
- 现有 15 个测试保持通过；第 3 条若改变了原有测试的预期值，改预期并在报告里说明。

## 5. 不做

- 不做倍速、波形、后台继续播放。
- 不改识别、评分流程；不做 SA-B 的内容。
