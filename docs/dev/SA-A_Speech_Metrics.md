# SA-A 开发文档：自由回答的流利度、清晰度和语法细化

依据：`docs/SPEECH_ASSESSMENT_PLAN.md` 第 2–4 节。本文件是实现规格；执行流程、验证和完成步骤见 `docs/handoffs/SA-A-execute.md`。

## 1. 目标

面试答题结束后，除了现有四项内容评分，再给出：

- **表达流利度**：开口延迟、语速、停顿；
- **语音清晰度**：识别器对每个词的置信度（代表"容易听懂"，不是口音或音素评分）；
- **语法问题清单**：原文片段 → 改正，标注类型。

全部数据来自 Apple Speech 的 final 结果，不加依赖。

## 2. 允许改动的路径

- `Services/SpeechInput.swift`、`Services/LLMClient.swift`
- `Models/InterviewModels.swift`
- `ViewModels/InterviewCoach.swift`
- `Views/InterviewView.swift`、`Views/HistoryView.swift`、`Views/SettingsView.swift`
- `Tests/`（可新增测试文件）
- 可新增 `Services/SpeechMetrics.swift`（指标结构和纯函数）
- 新增文件后运行 `xcodegen generate`，因此 `InterviewSpeakingCoach.xcodeproj/` 会随之变化，属允许范围

其他路径（`project.yml`、`Support/`、`Resources/`、文档以外的 `docs/`）不改。

## 3. 要做的

### 3.1 拿到 final 识别结果（先做，后面都依赖它）

现状：`SpeechInput.stop()` 在 `endAudio()` 后固定睡 450 ms 就 `cancel()`，经常拿不到 final 结果。Apple 只在 final 结果里填 `SFTranscriptionSegment.confidence` 和 `speechRecognitionMetadata`。

- `endAudio()` 后等待 `result.isFinal == true` 或回调报错，最长 3 秒，超时才 `cancel()`。不要固定睡眠。
- 保存最后一个 `SFSpeechRecognitionResult` 的 `bestTranscription.segments` 和 `speechRecognitionMetadata`。
- 超时或报错时仍返回已有的文字稿，指标为 nil；不能因此丢答案。

### 3.2 计算指标

新增 `struct SpeechMetrics: Codable, Equatable`：

| 字段 | 含义 |
|---|---|
| `speechStartSeconds: Double` | 第一个词的 `timestamp`（从开始录音算） |
| `wordsPerMinute: Int` | 词数 / `metadata.speechDuration` × 60；无 metadata 时用 首词开始到末词结束 |
| `averagePauseSeconds: Double?` | `metadata.averagePauseDuration`；无 metadata 时为 nil |
| `longPauses: [LongPause]` | 相邻词间隔（后词 `timestamp` − 前词 `timestamp + duration`）≥ 1.5 秒；`LongPause { afterWord: String, seconds: Double }` |
| `lowConfidenceWords: [LowConfidenceWord]` | `confidence` < 0.5 的词；`LowConfidenceWord { word: String, confidence: Double, timestamp: Double }` |
| `averageConfidence: Double` | 所有词置信度平均 |

- 阈值 1.5 秒、0.5 写成命名常量。
- 计算写成**纯函数**，输入是简单值数组（每个词的 `word`、`timestamp`、`duration`、`confidence`）加可选的 `speechDuration`、`averagePauseDuration`，不依赖 Speech 框架对象，方便单测。
- 没有词时返回 nil。所有 `confidence` 都是 0（非 final 结果的特征）时，`lowConfidenceWords` 为空、`averageConfidence` 为 0，并且不把它当作"不清楚"传给模型（见 3.3）。
- `RecordedAnswer`、`InterviewExchange` 新增可选 `metrics: SpeechMetrics?`。`InterviewExchange.wordsPerMinute`：有 metrics 用 metrics 的值，否则保持原逻辑。

### 3.3 模型评估

- `LLMClient.evaluate` 增加 `metrics: SpeechMetrics?` 参数。有值且置信度有效时，在评估提示词里加一个文字块，列出：开口延迟、语速、平均停顿、长停顿（前一个词 + 秒数）、识别不清的词（词 + 置信度）。
- 评分 JSON 新增键：
  - `fluency`、`clarity`：1–5；
  - `grammarIssues`：数组，每项 `{"quote": "...", "correction": "...", "type": "past_tense|agreement|article|preposition|other"}`。
- 提示词明确：
  - clarity 依据识别置信度，只代表是否容易被听懂；没有指标数据时 clarity 返回 null。
  - `grammarIssues[].quote` 必须是文字稿里的原文片段；没有问题返回空数组。
  - 保留现有 `Never score phoneme pronunciation or accent from text.`（意思不变）。
- `CoachReview` 新增可选字段 `fluency`、`clarity`、`grammarIssues`；`dimensions` 加「表达流利度」「语音清晰度」（值为 nil 时不显示，和现有逻辑一致）。
- `grammarIssues[].type` 遇到未知值时解码为 `other`，不能让整份评分解码失败。
- 不改 `temperature`、`max_tokens`、超时。
- 旧会话 JSON（没有新键）必须仍能解码。

### 3.4 界面

- 评分卡显示六项分数。下面依次列：识别不清的词、长停顿次数、语法问题（`原文 → 改正`）。空的部分整块不显示。历史页同样显示。
- 不加副标题、说明行、提示文字（见 `AGENTS.md` UI 文案）。
- `Views/InterviewView.swift:29` 和 `Views/SettingsView.swift:66` 两处现有提示改成一句准确说法："清晰度基于语音识别置信度，不是音素级发音评分。"

### 3.5 测试（`Tests/`）

- 指标纯函数：长停顿识别（含正好 1.5 秒的边界）、低置信度筛选、空输入返回 nil、无 metadata 时的语速回退、全 0 置信度。
- `CoachReview` 解码：含全部新键；不含新键（旧格式）；`grammarIssues` 缺失；`type` 为未知值。
- `InterviewExchange` 旧 JSON（无 `metrics`）能解码；新 JSON 编码后再解码相等。

## 4. 不做

- 不加第三方依赖；不改 LM Studio；不做方案阶段 B、C。
- 不改提问、追问、会话保存等现有流程，除非为传递 metrics 所必需。
