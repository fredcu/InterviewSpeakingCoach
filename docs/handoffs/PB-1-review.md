# PB-1 审核：录音回放控制 + SA-A 遗留修正

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/PB-1-completed.md`（外部执行端，第 1 轮）
- **结论：通过。** 第 2.2 节全部实现，测试和 iOS 编译复跑通过。界面行为没有在设备上跑过，留给 Fred 试用（见「待试用」）。

## 通过的部分

- 工作区：只改了 2.3 节允许的路径，没有新增源文件，没有改 `project.yml`、`Support/`、`Resources/`。
- **`SpeechOutput`**：四个状态都是 `@Published private(set)`。`stopPlayback()` 先取消进度任务、清掉 delegate，再停止并释放播放器，状态全部复位。`stopSpeaking()` 同时停读题和回放，`InterviewCoach` 的 `beginAnswer`（`ViewModels/InterviewCoach.swift:50`）、`endEarly`、`reset` 因此一并修好。`say(_:)` 和 `playRecorded(_:)` 开始前都调 `stopSpeaking()`。
- **delegate 回调**：`nonisolated`，只把 `ObjectIdentifier` 带回主线程，再确认还是当前播放器才停，旧播放器的迟到回调不会误停新的一段。
- **进度更新**：`Task` 每 0.2 秒更新；`[weak self]`，每轮重新取强引用，睡眠期间不持有 `self`。暂停、停止、播完、解码错误、重新开始播放都会取消；播放器不在播放时循环自行退出。不泄漏。
- **`seek`**：用纯函数 `clampedTime` 夹取，立即更新 `currentTime`；暂停中拖动保持暂停。
- **控件**：未加载时只有「回听」；已加载时播放/暂停、停止、`Slider`、`m:ss` 等宽时间。拖动期间用本地值，不被定时更新抢回。无障碍标签「播放」「暂停」「停止」，进度条值读出当前时间。两处调用点都接上。
- **自动停止**：`InterviewView` 和 `SessionDetailView` 都有 `.onDisappear` 和 `scenePhase` 监听，两个 `SpeechOutput` 实例都能停到。
- **SA-A 遗留**：
  1. `grammarIssues` 逐条容错。审核方另测了 `[null, 3, "x", {缺字段}, {完整}]`，只留下完整那条，不会整份失败。自定义 `CodingKeys` 列全了 11 个字段，编码不受影响。
  2. 秒数 `%.1f`、置信度 `%.2f`，用 `en_US_POSIX`，不受系统地区的小数点影响。
  3. WPM 按片段内空白分词计数。原有测试预期值没有变。

## 复跑（审核方）

- `xcodebuild … -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-PB-1-review/dd.noindex test`：19 个测试，0 失败（原 15 个 + 新 4 个）。
- `xcodebuild … -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' … build`：成功。两条警告（界面方向、AppIntents 元数据）基线就有，不是本次引入。

## 待试用（不阻塞，Fred 在 iPhone 上确认）

1. **进度条可能很短。** 播放控件和「秒 · WPM」在同一行，后面还有 `Spacer`；`Spacer` 和 `Slider` 都可伸缩，会平分剩余宽度。iPhone 上进度条估计只有 60 pt 左右，不好拖。如果确实太短，改法是加载后把控件放到下一行，或去掉这时的 `Spacer`。
2. 拖动进度条时，右侧时间显示的仍是播放位置，不跟着手指走；松手后才更新。
3. 播放被系统打断（来电等）时，`isPaused` 仍为 false，界面显示暂停图标但按了没反应，只能点停止。一般打断会让 `scenePhase` 变为非活动并直接停播，所以实际很少遇到。
4. 切标签、返回、进后台、开始录音时停播，这些只能在设备上确认。

## 遗留

无代码遗留。上面第 1 条如果 Fred 试用觉得进度条太短，作为新的小任务写进 `next-execute-prompt.md`。
