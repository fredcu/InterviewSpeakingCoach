# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

按下表**顺序**做三个任务，每个任务单独写一份完成报告。不做表外的事；规格没写到的地方先停下，在报告里说明，不要自行扩大范围。

| 顺序 | 任务 | 内容 | 完成报告 |
|---|---|---|---|
| 1 | BR-1 | App 改名为 Interview & Speaking Coach，换新图标 | `docs/handoffs/BR-1-completed.md` |
| 2 | WD-1 | 单词发音训练·底层（数据、判定、模型提示、音频），无界面 | `docs/handoffs/WD-1-completed.md` |
| 3 | WD-2 | 单词发音训练·界面和入口 | `docs/handoffs/WD-2-completed.md` |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1、QS-1、PH-1（审核见 `docs/handoffs/<任务>-review.md`）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 只允许出现 `docs/design/` 和 `next-execute-prompt.md`、`docs/SPEECH_ASSESSMENT_PLAN.md`（审核方刚写的，尚未提交）；出现别的就停下，报告实际输出，不要自行修正。
   - 做第 2、3 个任务时，前一个任务的改动还没提交（审核通过后才由审核方提交），所以状态里会有前一个任务的文件，这是预期的。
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

## 2. BR-1：改名与新图标

### 2.1 目标
- 显示名改为 **Interview & Speaking Coach**（Fred 2026-11-07）。
- 新图标同时表达「面试」和「口语」：一个半透明的提问气泡（带 ?）在后，一个白色的回答气泡（里面是声波）在前，一问一答。配色沿用现在的蓝绿渐变，所以老用户仍认得出。

### 2.2 改名：改什么、不改什么
**改（只改显示名）：**
- `Support/iOS-Info.plist`、`Support/macOS-Info.plist`：`CFBundleName` 改为 `Interview &amp; Speaking Coach`（XML 里 `&` 必须写成 `&amp;`），并新增 `CFBundleDisplayName`，值相同。
- `README.md` 第一行标题和正文里作为产品名出现的 `Interview Speaking Coach`。
- `CHANGELOG.md` 顶部新增一条（0.2.1 之类的版本号不要动 `MARKETING_VERSION`，只写「改名、新图标」）。

**不改（改了会丢数据或弄坏工程）：**
- `PRODUCT_NAME`、`PRODUCT_MODULE_NAME`、Bundle ID、target / scheme 名、`project.yml` 里的 `TEST_HOST` 路径、源码目录名、`App/InterviewSpeakingCoachApp.swift` 的类型名。
- `SessionStore.documentsDirectory()` 里的 `"InterviewSpeakingCoach"` 目录名。**绝对不要改**：它是 Fred 全部训练记录和录音所在的目录，改了就等于清空数据。
- `UserDefaults` 键、Keychain 项、`LICENSE`、`AGENTS.md`、`tools/`、`generate-project.command`。
- 权限说明（`NSMicrophoneUsageDescription` 等）。

### 2.3 新图标
设计参考：`docs/design/icon-v2.svg`（1024×1024 网格，审核方画的）。用下面的数字做，不要自己重新设计；先用 `qlmanage -t -s 1024 -o <临时目录> docs/design/icon-v2.svg` 渲出预览，做完后逐项对照。

**颜色**
- 背景渐变：左上 `#0A9BA8` → 右下 `#1F58B0`（对角线）。
- 回答气泡：白 `#FFFFFF`；声波条：`#1479B0`。
- 提问气泡：白色 55% 不透明；「?」：`#14609F`。

**形状（1024 网格，原点左上）**
- 回答气泡（在前）：圆角矩形 x=330 y=390 宽 530 高 370，圆角 130；尾巴三角形顶点 (700,740) (800,740) (860,850)。
- 提问气泡（在后）：路径 `M260 170 H470 A110 110 0 0 1 580 280 V390 A110 110 0 0 1 470 500 H340 L170 610 L150 440 V280 A110 110 0 0 1 260 170 Z`，白色 55%。
- **隔离缝**：提问气泡要"挖掉"回答气泡外扩 24 的区域（回答气泡轮廓加 48 宽的描边后整体抠掉），这样两个气泡之间露出背景渐变。不要用纯色描边代替（背景是渐变，会露馅）。
- 「?」：描边宽 42、圆头；曲线 `M238 292 C238 252 266 232 296 232 C328 232 352 252 352 284 C352 322 316 326 304 360`；圆点圆心 (302,432) 半径 25。
- 声波条：5 根，描边宽 46、圆头，竖线，x 与 y 范围依次为 435: 520–620；515: 470–680；595: 430–720；675: 485–665；755: 535–615。

**尺寸与文件**（文件名不变，不改 `Contents.json`）
- `ios-1024.png`：满版方形，**不能有透明通道**（用 `sips -g hasAlpha` 确认是 `no`）。
- `mac-1024/512/256/128/64/32/16.png`：透明画布，内容缩放到 0.805 倍居中：背景是 824×824 的圆角矩形（1024 画布上左上角 (100,100)，圆角半径 185），气泡画在其中；四角透明。和现在的 mac 图标是同样的外形。
- **小尺寸简化**：画布 ≤ 64 px 的版本（mac-64、32、16）去掉「?」，声波改 3 根：x=480/595/710，描边宽 66，高度 110/270/160，垂直居中于 y=575。128 及以上用完整版。
- 用一个无依赖的脚本生成：新增 `tools/make-icon.swift`（CoreGraphics 画，`swift tools/make-icon.swift <输出目录>`），把所有数字写成常量，可重复运行。Python 没装 PIL，不要引入依赖。

### 2.4 允许改动的路径
`Support/iOS-Info.plist`、`Support/macOS-Info.plist`、`Resources/Assets.xcassets/AppIcon.appiconset/*.png`、`tools/make-icon.swift`（新）、`README.md`、`CHANGELOG.md`、`docs/handoffs/BR-1-completed.md`。

### 2.5 验证（报告里写实际结果）
1. 两个 plist 经 `plutil -lint` 通过。
2. `xcodebuild`（macOS scheme `build`；iOS scheme `-destination 'generic/platform=iOS' build`），都 `BUILD SUCCEEDED`。
3. 从构建出的 `.app` 里 `plutil -p .../Info.plist`，贴出 `CFBundleName` 和 `CFBundleDisplayName` 两行原文。
4. 用 `Read` 工具看 `ios-1024.png`、`mac-1024.png`、`mac-128.png`、`mac-32.png`，各写一句：和设计预览相比哪里一致、哪里有差异。有任何一处对不上就改到对上再交。
5. `sips -g hasAlpha ios-1024.png`、`sips -g pixelWidth -g pixelHeight` 列出全部 8 个 PNG 的尺寸。
6. 现有全部测试全绿：`xcodebuild ... -scheme InterviewSpeakingCoach-macOS test`。
7. 没验证、留给 Fred 的：iPhone 主屏上名字会被截断（26 个字符，主屏大约只显示前 12 个），是否另设短名由 Fred 看了再定，**不要自行设短名**。

---

## 3. WD-1：单词发音训练·底层

### 3.1 背景与设计（执行端先读）
Fred 的需求：面试训练里被识别成"不清楚"的词，要能反复练，对着标准音听、说、对比，给出意见和示范。

PH-1 已证明，现有手段做不了可靠的音素级评分（误报十倍于可接受水平），SA-B 也证明转写会"顺掉"一部分发音偏差（36 个偏差只暴露 12 个）。所以本功能**不做打分、不判音素**，只用三种可靠的东西：

1. **标准音**：系统 en-AU 语音，单词和句子，正常速度和慢速各一，外加用户自己当时说这个词的原声片段。
2. **对比回放**：标准音和用户的录音连续播放，让耳朵自己比。这是主要的教学信号。
3. **识别器关卡**：让 Apple 识别器听用户说，结果只有三种——认出来了 / 认出来了但不太确定 / 没认出来（并给出它听成了什么）。这只是"别人能不能听懂"的粗略代理，**不等于发音正确**，界面和提示词都不能说"准确""得分""音素""口音"。连续几次认出来才标「已过关」。

模型只做两件事：给每个词生成一次"词卡"（音标、音节重音、中文提示、例句，缓存），以及在某次尝试没认出来时给 1–3 句中文建议。认出来了就不调模型（Gemma 一次 5–9 秒，没必要）。

本任务只做底层和测试，不做界面（界面是 WD-2）。底层要能单元测试。

### 3.2 数据模型

新文件 `Models/PracticeWord.swift`：

```swift
enum DrillMode: String, Codable { case word, sentence }
enum DrillResult: String, Codable { case clear, unclear, missed }   // 认出来 / 认出但不确定 / 没认出

struct WordOrigin: Codable, Equatable {        // 这个词是在哪句话里被标为识别不清的
    var sentence: String                        // 含该词的那句话
    var question: String?
    var recordingFilename: String?              // 面试原录音，只读引用，绝不删除
    var timestamp: Double?                      // 词在录音里的位置（秒）
    var duration: Double?
    var date: Date
}

struct WordCard: Codable, Equatable {
    var ipa: String
    var syllables: [String]                     // 拼写切分，如 ["re","plen","ish","ment"]
    var stressIndex: Int                        // 重读音节下标
    var tip: String                             // 中文，≤40 字
    var pitfall: String?                        // 中文，最可能的错法，≤25 字
    var examples: [String]                      // 0–2 句，含该词
}

struct DrillAttempt: Codable, Equatable {
    var date: Date
    var mode: DrillMode
    var text: String                            // 目标文本（单词或句子）
    var result: DrillResult
    var confidence: Double?
    var heardAs: String?
    var recordingFilename: String?              // 练习录音，可被清理
}

struct PracticeWord: Codable, Identifiable, Equatable {
    var key: String                             // 归一化：小写、去首尾标点；同时是 id
    var word: String
    var addedAt: Date
    var origins: [WordOrigin]                   // 最多 3 条，最新在前
    var interviewHitCount: Int                  // 在面试里被标为识别不清的次数
    var lastFlaggedAt: Date?                    // 最近一次在面试/句子练习里又被标出
    var card: WordCard?
    var attempts: [DrillAttempt]                // 最多 30 条，最新在前
}
```

派生规则（计算属性，不存储，常量集中在一个 `enum DrillRules`）：
- `masteryStreak = 3`、`masteryMinDays = 2`、`reviewAfterDays = 7`、`maxAttempts = 30`、`maxOrigins = 3`、`keepRecordings = 5`。
- `streak`：从最新尝试往前数，连续的 `.clear` 个数；只数 `lastFlaggedAt` 之后的尝试（词在面试里又被标出，就要重新过关）。
- `isPassed`：`streak ≥ 3` 且这些尝试跨 ≥ 2 个自然日（`Calendar.current`）。（所以同一天刷三次不算过关。）
- `isDue`：未过关，或已过关但最新尝试距今 ≥ 7 天。

存储新文件 `Services/PracticeWordStore.swift`，仿 `SessionStore` 的 `root:` 参数写法以便测试：
- 文件 `<documentsDirectory>/PracticeWords.json`，ISO8601 日期，`.sortedKeys`，原子写入。
- `load(in:)`：文件不存在返回空；**解码失败时把坏文件改名为 `PracticeWords.unreadable-<时间戳>.json` 再返回空**，不覆盖、不静默丢弃；返回值里带"是否发生了改名"供界面提示。
- 新字段都可选或有默认值，旧文件必须还能读。
- `add(...)`、`remove(key:)`、`record(attempt:for:)` 等放在一个纯值类型的 `PracticeWordList`（数组包装）上，方便测试：
  - `add`：按 `key` 去重；已存在则合并 `origins`（去重、截断 3）、`interviewHitCount += 1`、`lastFlaggedAt = now`，**不清空已有尝试和词卡**。
  - `record(attempt:)`：插入到最前，截断 30；超过 `keepRecordings` 的更早尝试，把 `recordingFilename` 置 nil 并返回需要删除的文件名列表，由调用方删文件。**只删尝试自己的录音，永远不碰 `origins[].recordingFilename`。**
  - `remove`：返回该词所有尝试录音文件名，由调用方删除。
- 添加词的校验与过滤（纯函数，放 `PracticeWordList` 或同文件）：
  - 归一化后必须只含字母、撇号、连字符，长度 2–30；否则拒绝（返回原因）。
  - 功能词表（`the a an of to and in on for with is are was were it that this i you we he she they at as by be or but so`）：从**面试自动加入**和**句子练习自动加入**时过滤掉（它们低置信度通常是因为弱读，不是发音问题）；**手动添加不过滤**。
- 从面试数据找来源的辅助：`origin(for word:, in exchange: InterviewExchange) -> WordOrigin?`：用 `PronunciationPractice.splitSentences(exchange.transcript)` 找含该词（归一化后按词匹配，不是子串）的那句；`timestamp/duration` 来自 `exchange.metrics?.lowConfidenceWords` 里同一个词。另一个 `latestOrigin(for word:, in sessions:)`：在所有会话里找最新含该词的识别不清记录。

### 3.3 判定逻辑

新文件 `Models/WordDrill.swift`，纯函数，可测：

```swift
struct DrillOutcome: Equatable {
    var result: DrillResult
    var confidence: Double?
    var heardAs: String?
    var alternatives: [String]     // 仅给提示词用，不存盘
}
static func evaluate(word: String, targetText: String, transcript: String,
                     words: [SpeechMetricWord]) -> DrillOutcome
```
- 分词与归一化沿用 `PronunciationPractice`（把它的私有 `tokens(in:)` 改成 internal，不要复制一份）。
- 在 `targetText` 里找第一个归一化等于 `word` 的词（找不到就是调用错误，返回 `.missed`）。
- 用和 `PronunciationPractice.compare` 同样的 LCS 对齐，看目标词有没有对上。
- **对上了**：取对应 ASR 词的置信度。`words` 为空或全部置信度为 0（识别器没给置信度，与 `SpeechMetrics` 的约定一致）→ `result = .clear`、`confidence = nil`；否则置信度 ≥ `SpeechMetrics.lowConfidenceThreshold` 为 `.clear`，小于为 `.unclear`。ASR 词与转写词按顺序一一对应（段通常是一词一段）；数量对不上时，按归一化文字在 `words` 里找第一个同文词，找不到则 `confidence = nil`。
- **没对上**：`.missed`。`heardAs` = 目标词两侧最近的已对上相邻词之间、转写里那段词（最多取前 3 个，用空格连接）；那段为空（识别器什么都没写）则为 nil。
- `alternatives`：对应 ASR 段的 `alternativeSubstrings`；没有就是空。不依赖它。

必须有的测试用例（`Tests/WordDrillTests.swift`）：

| targetText | transcript | word | 期望 |
|---|---|---|---|
| think | think | think | clear，heardAs nil |
| Think. | think | think | clear（大小写、标点不影响） |
| think | sink | think | missed，heardAs "sink" |
| I think so | I sink so | think | missed，heardAs "sink" |
| I think so | I so | think | missed，heardAs nil |
| I think so | （空） | think | missed，heardAs nil |
| think | think，置信度 0.3 | think | unclear，confidence 0.3 |
| think | think，所有置信度 0 | think | clear，confidence nil |
| I think about it | I think a bout it | think | clear |

另外测：`PracticeWordList` 的 add 去重合并、功能词过滤（自动过滤、手动不过滤）、校验拒绝规则、streak / isPassed / isDue（含"同一天三次不过关""lastFlaggedAt 之后重置""已过关满 7 天到期"）、`record` 截断 30 和录音清理清单只含练习录音、`PracticeWordStore` 读写往返、旧格式缺字段仍能读、坏文件改名后返回空、`origin(for:in:)` 按词匹配而不是子串（如 `is` 不匹配 `this`）。

### 3.4 提示词与模型（`Services/LLMClient.swift`）

沿用现有 `complete(system:user:)`、`PromptLibrary.system(job:)` 和 `PromptLibrary.extractJSONObject`。提示词做成 `static func ...Prompt(...) -> String`，和 `pronunciationFeedbackPrompt` 一样可测。

**词卡** `wordCard(word:context:) async throws -> WordCard`
- 提示词要求（英文写指令，输出字段固定）：只输出一个 JSON 对象 `{"ipa","syllables","stressIndex","tip","pitfall","examples"}`；`ipa` 用澳大利亚英语（en-AU）读音；`syllables` 是把该词**拼写**切成音节的数组，拼起来必须等于原词；`stressIndex` 从 0 起；`tip` 用中文、不超过 40 字，针对母语为普通话的学习者说这个词最该注意什么（重音、词尾辅音、容易吞掉的音节等）；`pitfall` 用中文、不超过 25 字，最可能的错法，没有就省略；`examples` 0–2 句，各 8–16 个词，面试场景，必须含该词，不得编造具体经历、数字、成果；不要对用户的发音做任何评价。
- `context` 是来源那句话（可为空），只用来让例句贴近用户的场景。
- 解析后做防线（`WordCard` 上的静态校验函数，可测）：`syllables` 小写拼起来 ≠ 原词（去掉连字符/撇号后比）→ 丢掉 `syllables` 和 `stressIndex`（设为空数组和 0），其余保留；`stressIndex` 越界同样处理；`examples` 里不含该词（按词匹配）的丢掉，多于 2 句只留前 2；`tip` 超过 80 字符截断；`ipa` 为空或超过 60 字符 → 视为失败。JSON 解析失败 → 抛错，由调用方显示重试。

**尝试建议** `wordDrillFeedback(...) async throws -> String`，输入：词、词卡（可为空）、目标文本、转写、结果、`heardAs`、置信度、`alternatives`、最近 5 次结果（如 "clear, missed, missed"）。
- 只在 `.unclear` 或 `.missed` 时调用。
- 输出中文纯文本，不用 Markdown，最多 3 句，必须引用具体英文词，给**一条**可立刻试的做法（放慢、把重音放在第 N 音节、词尾轻轻加上辅音、先单词后整句等），并提示可用「标准音」「慢速」「对比」。
- 措辞用"可能"。**必须原样包含**这段限制（和 PR-1 的一致）：`你不能根据这些文字信息判断音素或口音；不要给口音打分，也不要描述用户的口音像什么。识别器没认出来只说明它没听懂，不一定是发音错误。`
- 如果最近 5 次里已经有 ≥ 3 次 `.missed`，再加一句：建议先听几遍标准音和对比，再录。

测试：两个提示词包含全部输入字段和上面的限制句；词卡解析（正常、被 ``` 包住、音节拼不回原词、stressIndex 越界、例句不含该词、ipa 为空）。

### 3.5 语音输入输出

**`Services/SpeechMetrics.swift`**
- `SpeechMetricWord` 新增 `var alternatives: [String] = []`（不进 Codable，现有调用不用改）。
- `LowConfidenceWord` 新增 `var duration: Double? = nil`（可选，旧会话 JSON 仍能解码；`SpeechMetrics.calculate` 填入）。加一个旧 JSON（没有 `duration`）仍可解码的测试。

**`Services/SpeechInput.swift` / `Models/InterviewModels.swift`**
- 识别回调里 `SpeechMetricWord` 带上 `alternativeSubstrings`；`SpeechInput` 保存最终的词数组；`RecordedAnswer` 新增 `var words: [SpeechMetricWord] = []`，`stop()` 填入。现有调用方不用改。

**`Services/SpeechOutput.swift`**
- `say(_ text:, rate:)`：新增可选 `rate`，默认保持现在的 0.47；加常量 `slowRate = 0.32`。
- **选最好的 en-AU 声音**：`AVSpeechSynthesisVoice.speechVoices()` 里 `language == "en-AU"` 的，按 `quality`（premium > enhanced > default）取最高，缓存；没有则退回 `AVSpeechSynthesisVoice(language: "en-AU")`。`say` 全部走它（面试里念问题的声音也会随之变好，这是预期的，在报告里说一声）。
- `compare(text:, recordingFilename:)`：先用标准速度念 `text`，念完（`AVSpeechSynthesizerDelegate.didFinish`）自动播放该录音。中途被 `stopSpeaking()` 打断（`didCancel`）不能接着播录音；再次点击或切换页面都要能干净停掉。`didFinish` 回到主线程的方式照抄 `audioPlayerDidFinishPlaying` 那里的写法。
- `playRecordedSegment(_ filename:, from:, to:)`：播放录音的一段：`currentTime = from`，进度循环里到 `to` 就 `stopPlayback()`；`from` 夹到 0 以上，`to` 夹到时长以内。供"听当时的原声"用：调用方传 `max(0, timestamp - 0.7)` 到 `timestamp + max(duration ?? 0.8, 0.5) + 0.7`。
- 这三项里依赖真实声音和播放器的部分没法单测；能抽成纯函数的（区间夹取、声音选择排序）要抽出来测，其余在报告里"未验证"里写清楚。

**`ViewModels/InterviewCoach.swift`**：`MicrophoneOwner` 新增 `case wordDrill`；检查现有所有 `microphoneOwner` 判断，保证面试、句子练习、单词训练三者互斥（补一个单元测试，仿 PR-1 的麦克风互斥测试）。

### 3.6 允许改动的路径
`Models/PracticeWord.swift`（新）、`Models/WordDrill.swift`（新）、`Models/PronunciationPractice.swift`（只改 `tokens` 可见性）、`Models/InterviewModels.swift`（只改 `RecordedAnswer`）、`Services/PracticeWordStore.swift`（新）、`Services/LLMClient.swift`、`Services/SpeechInput.swift`、`Services/SpeechMetrics.swift`、`Services/SpeechOutput.swift`、`ViewModels/InterviewCoach.swift`（只改 `MicrophoneOwner`）、`Tests/`（新增 `WordDrillTests.swift`、`PracticeWordTests.swift`，必要时改现有测试）、`InterviewSpeakingCoach.xcodeproj`（xcodegen 生成）、`CHANGELOG.md`、`docs/handoffs/WD-1-completed.md`。**不动 Views/。**

### 3.7 验证
- `xcodegen generate`；`xcodebuild -scheme InterviewSpeakingCoach-macOS test`（全部测试，含已有的）全绿；`xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' build` 成功。报告贴测试总数和失败数。
- 报告里的"未验证"必须写：真实麦克风录音 + Apple 识别器对单个词的实际表现（单个词的识别率可能明显低于整句，这会直接影响"没认出来"的误报，Fred 试用后看）；`alternativeSubstrings` 在 en-AU 本地识别下是否真有内容；TTS 对比回放的实际衔接；最佳声音选择在 Fred 机器上选中了哪个（没有就写"无法确认"，不要猜）。

---

## 4. WD-2：单词发音训练·界面和入口

前置：WD-1 已完成（它的代码在工作区里，还没提交）。只用 WD-1 提供的接口，不改 WD-1 的规则和常量；发现 WD-1 有缺陷，先停下，在报告里写清楚。

### 4.1 页面结构
「发音练习」标签页顶部加分段控件：**单词 | 句子**。「句子」就是现有 `PronunciationView`，内容和行为不变；「单词」是新页面。默认进「单词」。两个分段共用同一套 `SpeechInput` / `SpeechOutput` 和麦克风互斥锁，切换分段或切换标签页都保留各自状态（仿 PR-1 在 `RootView` 里持有 `StateObject` 的做法），离开页面时 `stopSpeaking()`。

新文件：`ViewModels/WordDrillCoach.swift`、`Views/WordDrillView.swift`（可拆成列表和训练卡两个视图，文件数自定）。

### 4.2 单词列表（单词分段的首页）
自上而下：
1. **添加框**：单行输入 + 「添加」。非法输入用 `PracticeWordList` 的校验原因，显示一行橙色错误。
2. **「开始训练」按钮**，带到期个数（`isDue` 的词数）；0 个时禁用。点击按到期词队列依次进训练卡，队列内「下一个」切换，队列空了回列表。
3. **学习中**列表：行内是词；`interviewHitCount > 0` 时右侧灰字「N 次识别不清」；最近尝试的结果圆点（最多 5 个，● 认出来 ○ 其余）。排序：面试里被标次数多的在前，其次最近练习过的在后。
4. **已过关**：折叠组（`DisclosureGroup`），行内同上。
5. 点行进训练卡；删除：iOS 左滑，macOS 右键菜单和左滑都要有。删除时按 WD-1 返回的清单删练习录音文件。
6. 列表为空时显示一行灰字「训练里识别不清的词会出现在这里」。
7. 词库加载时若坏文件被改名，在列表顶部显示一行橙字，写出改名后的文件名。

### 4.3 训练卡
自上而下，一屏内完成，不分步骤向导：
1. **词**（大号）。有词卡时下一行：音标，和音节串（重读音节加粗并大写，如 `re·PLEN·ish·ment`）。旁边一个 ⓘ 按钮，点开 popover 一句话：「音标和提示由本地模型生成，可能有误，以标准音为准。」这是**唯一**的说明文字。词卡没有时显示转圈生成（进卡自动请求一次并存盘）；失败显示「重试」，且不阻塞训练。
2. **听**：「标准音」「慢速」两个按钮（念词本身）；来源有原录音且文件还在时多一个「当时的录音」（`playRecordedSegment`）；原文件不存在时不显示这个按钮。
3. **目标选择**：胶囊按钮「单词」「句 1」「句 2」；句子取：题库示范回答里含该词的句子（`PronunciationPractice.sentences(from:)` 的结果里按词匹配，取前 2 句）；不足的用词卡 `examples` 补；仍不足就少显示。选中句子时，下面显示整句，词高亮，并有「听标准」按钮。默认选「单词」；「单词」一次 `.clear` 后自动切到「句 1」（若有）。**不要用用户自己面试时说的那句话当训练句**（里面可能有语法错误）；它只用于"当时的录音"。
4. **录音**：和句子分段同样的开始/结束按钮和 `SpeechRecordingPanel`。结束后用 WD-1 的 `evaluate` 得出结果，写入 `DrillAttempt`，立刻存盘，并按清单删超额的练习录音。
5. **结果**（最近一次尝试）：
   - `.clear`：绿色「认出来了」。
   - `.unclear`：黄色「认出来了，但不太确定」。
   - `.missed`：橙色「没认出来」，有 `heardAs` 时接「，听成：sink」。
   - 目标是句子时再显示整句对比文字（沿用 `PronunciationView` 的 `comparisonText` 做法，没对上的词标橙；抽成共用函数，不复制）。
   - 按钮：「对比」（`compare`：标准音 → 你的录音）、「回听」（沿用 `PlaybackControls`）、「再来一次」。
6. **建议**：只在 `.unclear` / `.missed` 时自动请求 `wordDrillFeedback`，期间显示转圈但**不阻塞再次录音**；出错显示错误和「重试」；`.clear` 不请求。
7. **进度**：最近 5 次结果圆点 + 过关时一个「已过关」徽标。不显示 streak 数字、不显示任何得分或百分比。
8. 过关那一刻，若在队列中，主按钮变「下一个」。

麦克风互斥：录音中其他两处（面试、句子分段）的录音按钮禁用，反之亦然（沿用 `canStartRecording` 做法）。

### 4.4 入口（都走 `PracticeWordList.add`，并跳到「发音练习 → 单词」）
1. **面试评分卡**（`InterviewView` 里"识别不清：…"那一行）：旁边加一个按钮「练习这些词」，把该条回答里识别不清的词（过滤功能词、校验后）全部加入，来源用 `origin(for:in:)`，然后跳到单词分段并打开第一个词的训练卡。没有可加入的词时不显示按钮。
2. **弱项汇总**（`WeakPointsView`「识别不清的词」每一行）：行右侧加「练习」按钮；来源用 `latestOrigin(for:in:)`。该词已在词库中时按钮改为「继续练」，点击直接打开它。
3. **句子分段的尝试卡**：有「没对上的目标词」时加一个按钮「练习没对上的词」，加入过滤后的词，来源句子为该目标句、`question` 为 `sourceQuestion`，不跳页。
4. 手动添加（4.2 第 1 项）。

跳转经 `RootView`：它已持有 `selectedTab`，给 `InterviewView` 和 `HistoryView`→`WeakPointsView` 各传一个回调（照 `onPracticeQuestion` 的做法）。

### 4.5 允许改动的路径
`ViewModels/WordDrillCoach.swift`（新）、`Views/WordDrillView.swift`（新，可多文件）、`Views/PronunciationView.swift`、`Views/InterviewView.swift`、`Views/WeakPointsView.swift`、`Views/HistoryView.swift`（只传回调）、`Views/RootView.swift`、`Tests/`、`InterviewSpeakingCoach.xcodeproj`、`CHANGELOG.md`、`docs/handoffs/WD-2-completed.md`。

### 4.6 验证
- 全部测试全绿（贴总数）；iOS 构建成功。
- 能单测的写测试：`WordDrillCoach` 里"一次尝试 → 写入记录 → 超额录音清单 → 过关状态"的流程（用临时目录，不碰真实 `Documents`）；队列在词被删除、过关、到期变化时不出错；三方麦克风互斥。
- 启动 macOS App 看一眼界面并截图（用 `Test - iPhone 18 Pro Max` 模拟器看 iOS 版的布局，复用，不新建、不 erase，用完 `xcrun simctl terminate`；Mac 版运行后关闭）。**不要在真机上装。**麦克风录音在模拟器和自动化里没法真实验证，写进"未验证"。
- 报告里列出：所有新增的界面文字（逐条），让审核方对照 1.5 的文案规则。

---

## 5. 审核方备注（执行端不用管）
- 单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
