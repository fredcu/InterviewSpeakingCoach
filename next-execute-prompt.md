# 当前交接：SA-A 自由回答的流利度、清晰度和语法细化

执行：Fred 派发的外部执行端。审核：Claude 主会话（作者不得自签通过）。

## 1. 必读

1. `docs/SPEECH_ASSESSMENT_PLAN.md`（第 2–4 节是本次范围）
2. `Services/SpeechInput.swift`、`Services/LLMClient.swift`、`Models/InterviewModels.swift`、`ViewModels/InterviewCoach.swift`、`Views/InterviewView.swift`、`Views/HistoryView.swift`、`Tests/`
3. `project.yml`（工程由 XcodeGen 生成：改了文件结构就运行 `xcodegen generate`，不要手改 `project.pbxproj`）

工作目录 `/Users/fredcu/Project/InterviewSpeakingCoach`（git 根在上一级 `/Users/fredcu/Project`）。不切分支、不 reset、不 clean、不提交、不推送；不碰兄弟项目。

## 2. 要做的

### 2.1 拿到 final 识别结果（先做，后面都依赖它）
- `SpeechInput.stop()`：`endAudio()` 后等待 `result.isFinal`（或回调报错）再结束，最长等 3 秒，超时才 `cancel()`。不要再固定睡 450 ms。
- 保存最后一个 `SFSpeechRecognitionResult` 的 `bestTranscription.segments` 和 `speechRecognitionMetadata`。

### 2.2 计算指标
- 新增 `struct SpeechMetrics: Codable`，字段见方案第 4 节表格：`speechStartSeconds`、`wordsPerMinute`、`averagePauseSeconds`、`longPauses`（`[{afterWord, seconds}]`，间隔 ≥ 1.5 秒）、`lowConfidenceWords`（`[{word, confidence, timestamp}]`，`confidence` < 0.5）、`averageConfidence`。阈值写成命名常量。
- 计算写成**纯函数**：输入 `[(word, timestamp, duration, confidence)]` 和可选的 metadata 数值，输出 `SpeechMetrics`，不依赖 Speech 框架对象，方便单测。
- 没有词（空回答）时返回 nil，不崩溃。
- `RecordedAnswer`、`InterviewExchange` 新增可选 `metrics: SpeechMetrics?`。现有 `wordsPerMinute` 计算属性：有 metrics 用 metrics，没有保持原逻辑。

### 2.3 模型评估
- `LLMClient.evaluate` 增加 `metrics` 参数；有值时在提示词中加一段文字块列出这些数字和识别不清的词。
- JSON 新增键：`fluency`、`clarity`（1–5）、`grammarIssues`（数组，每项 `quote`、`correction`、`type`，`type` 取 `past_tense` / `agreement` / `article` / `preposition` / `other`）。
- 提示词写明：clarity 依据识别置信度，只代表是否容易听懂；不评口音和音素；`grammarIssues` 的 `quote` 必须是文字稿里的原文片段；没有问题返回空数组。
- 把 `Never score phoneme pronunciation or accent from text.` 保留（意思不变）。
- `CoachReview` 新字段全部可选；`dimensions` 加「表达流利度」「语音清晰度」。旧会话 JSON 必须仍能解码。
- 不改 `temperature`、`max_tokens`、超时。

### 2.4 界面
- 评分卡显示六项；下面列识别不清的词、长停顿次数、语法问题（`原文 → 改正`）。历史页同样显示。
- 遵守全局 UI 规则：不加副标题、说明行、提示文字，用分组和排版说明。
- `Views/InterviewView.swift:29` 和 `Views/SettingsView.swift:66` 的提示改为准确说法："清晰度基于语音识别置信度，不是音素级发音评分"，一句即可。

### 2.5 测试（`Tests/`）
- 指标纯函数：长停顿识别、低置信度筛选、空输入、无 metadata 回退。
- `CoachReview` 解码：含新键；不含新键（旧格式）；`grammarIssues` 缺失。
- `InterviewExchange` 旧 JSON（无 `metrics`）能解码。

## 3. 不做
- 不加任何第三方依赖、不改 LM Studio、不做方案阶段 B/C。
- 不安装到任何真机，不碰 Simulator 上的其他 App。验收由 Fred 试用。

## 4. 验证（必须全部跑并贴结果摘要）

`<TMP>` 用你本次任务自己的临时目录。

```
xcodegen generate
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath <TMP>/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath <TMP>/dd.noindex build
```

另外：用 LM Studio（`http://127.0.0.1:1234/v1`，已加载 Gemma）对新提示词发一次真实请求，带一段含 "they was"、"more better" 的文字稿和一组假指标，贴出返回的 JSON，确认能解码、`grammarIssues` 引用的是原文。

## 5. 完成时

1. 打印 `<TMP>/dd.noindex` 的字面路径后 `rm -rf` 删除。然后运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删除列出的所有构建副本（只删 `Build/Products` 上一级的构建目录；`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删）。先打印字面路径再删，删完重跑 `mdfind`，报告删除数量和大小。
2. 在 `docs/reviews/SA-A-report.md` 写执行报告：改了哪些文件、为什么、验证命令和结果、没做或不确定的地方。
3. 给 Fred 的总结用**中文**写；代码、命令、路径、报错保持原样。
4. 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不能估计；无法运行命令时写 `完成时间：无法读取`。
