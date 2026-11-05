# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
## 本次要做的

先读 `AGENTS.md` 和第 1 节通用规则，然后**按顺序做完下表两个任务**：先 PB-1，再 SA-B。每个任务单独写一份完成报告。PB-1 做完不用等审核，直接开始 SA-B。

| 顺序 | 任务 | 内容 | 完成报告 |
|---|---|---|---|
| 1 | PB-1 | 录音回放控制（暂停、停止、进度条）+ SA-A 遗留修正（第 2 节） | `docs/handoffs/PB-1-completed.md` |
| 2 | SA-B | 逐字转写实验：防止识别器把语法和发音改对（第 3 节） | `docs/handoffs/SA-B-completed.md` |

SA-B 开工检查时，工作区里会有 PB-1 的未提交改动，这是正常的（见 1.1）。PB-1 中途停下（开工检查不符、超出允许路径等）时，写完 PB-1 的报告说明原因，仍继续做 SA-B。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 无输出。做 SA-B 时，允许出现 PB-1 允许路径（2.3 节）下的改动和 `docs/handoffs/PB-1-completed.md`，此外不能有改动。

   任一不符就停下，报告实际输出，不要自行修正。
3. 临时目录：`~/Project-work/isc-<任务编号>/`。

### 1.2 不做
- 不提交、不推送、不建分支或 worktree、不 `git reset` / `git clean` / `git add -A`。
- 不装真机、不改 LM Studio 设置、不碰兄弟项目。
- 只改任务里"允许改动的路径"；超出时先停下，在报告里说明理由。

### 1.3 构建清理
按 `AGENTS.md`「构建产物」：
- 每次 `xcodebuild` 传 `-derivedDataPath ~/Project-work/isc-<任务编号>/dd.noindex`；结束时先打印完整字面路径，再删除该路径。
- 运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`（SA-B 再加一条 `... == "SRCheck*"c`），删除列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删）。再跑一次，报告删了几个、共多大。

### 1.4 完成报告
- 写到上表"完成报告"一栏的路径，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
- 不要改本文件；任务状态由审核方更新。
- 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
- 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。

---

## 2. 任务 PB-1：录音回放控制（暂停、停止、进度条）+ SA-A 遗留修正

### 2.1 问题（Fred 2026-11-05 在 iPhone 上发现）
点「回听」后：没有暂停或停止按钮；切到其他标签页或离开页面，录音继续播放。

原因（审核方已查明），`Services/SpeechOutput.swift`：
- `playRecorded(_:)` 创建 `AVAudioPlayer` 播放，但类里**没有任何停止播放的方法**，也不记录正在播哪一段。
- `stopSpeaking()` 只停语音合成（读题），不停录音回放。`InterviewCoach` 的 `beginAnswer`、`endEarly`、`reset` 都只调 `stopSpeaking()`，所以**开始录下一题时上一段回放还在播**，声音会被麦克风录进去。
- `ExchangeCard`（`Views/InterviewView.swift`）的「回听」按钮只有一种状态。
- `InterviewView`、`SessionDetailView`（`Views/HistoryView.swift`）都没有在消失时停播；`TabView` 切标签时页面不会被销毁，播放器一直活着。

### 2.2 要做的

**`SpeechOutput`**
- 新增发布状态，全部 `@Published private(set)`：
  - `playingFilename: String?`：当前加载的录音（播放中或暂停中），没有为 nil；
  - `isPaused: Bool`；
  - `currentTime: TimeInterval`、`duration: TimeInterval`。
- `stopPlayback()`：停止并释放播放器，状态复位（`playingFilename = nil`、`isPaused = false`、时间归 0）。
- `pausePlayback()`、`resumePlayback()`：`AVAudioPlayer.pause()` / `play()`，更新 `isPaused`。
- `seek(to: TimeInterval)`：设 `player.currentTime`（夹在 0…duration），并立即更新 `currentTime`。暂停中拖动后保持暂停。
- 播放中每 0.2 秒更新一次 `currentTime`（`Timer` 或 `Task` 循环均可）；暂停、停止、播完时停掉这个更新，不能泄漏。
- `stopSpeaking()` 改为同时停止读题和录音回放（所有现有调用点因此一并修好）。如改名为 `stopAll()`，同步改全部调用点。
- 下文所有"停止回放"都是 `stopPlayback()`（复位，不是暂停）。
- `say(_:)` 开始读题前停止回放；`playRecorded(_:)` 开始前停止读题和上一段回放。
- 播放自然结束或解码出错时调用 `stopPlayback()`：实现 `AVAudioPlayerDelegate`（`audioPlayerDidFinishPlaying`、`audioPlayerDecodeErrorDidOccur`），回调里切回主线程。

**回放控件**
- `ExchangeCard` 不再只收一个 `replay` 闭包，改为收这一段的播放状态和动作（传 `SpeechOutput` 本身或一个小的状态/动作结构，选最简单的）。
- 这一段**没加载**时：只显示 `Label("回听", systemImage: "play.circle")`，点了从头播放（同时停掉其他段）。
- 这一段**已加载**（播放中或暂停中）时，显示一行：
  - 播放/暂停切换按钮：播放中 `pause.circle`，暂停中 `play.circle`；
  - 停止按钮：`stop.circle`；
  - 进度条：`Slider`，范围 0…`duration`，值为 `currentTime`，可拖动跳转（`seek`）；拖动过程中不被每 0.2 秒的更新抢回位置（`onEditingChanged` 期间暂存拖动值）；
  - 时间：`当前 / 总长`，格式 `m:ss`，等宽数字（`.monospacedDigit()`）；
  - 图标按钮有无障碍标签「播放」「暂停」「停止」；进度条无障碍值读出当前时间。
- 两个调用点（`InterviewView` 用 `coach.audio`，`SessionDetailView` 用 `player`）都接上。

**自动停止**
- `InterviewView`、`SessionDetailView` 加 `.onDisappear` 停止回放（切标签页、返回上一页都会触发）。
- App 进入后台（`scenePhase` 变为非 `.active`）时停止回放和读题。两处 `SpeechOutput` 实例（`InterviewCoach.audio` 和 `SessionDetailView` 的 `player`）都要停到：用通知（`NotificationCenter`）或在各自视图监听 `scenePhase`，选最简单的。
- `InterviewCoach.beginAnswer` 开始录音前必须已停止回放（改好 `stopSpeaking()` 后自然满足，确认一下）。

**SA-A 遗留**（见 `docs/handoffs/SA-A-review.md`「遗留」1–3）
1. 语法问题逐条容错：`CoachReview.grammarIssues` 逐条解码，缺 `quote` 或 `correction`（或类型不对）的条目丢掉，其余保留；整份评分不能因此失败。
2. 提示词数字格式化：`LLMClient.evaluate` 的指标块里，秒数保留 1 位小数，置信度保留 2 位。
3. 语速按词数：`SpeechMetrics.calculate` 按每个片段 `word` 里以空白分隔的词计数（`had a` 算 2 个），不是片段数。

### 2.3 允许改动的路径
- `Services/SpeechOutput.swift`、`Services/LLMClient.swift`、`Services/SpeechMetrics.swift`
- `Models/InterviewModels.swift`
- `ViewModels/InterviewCoach.swift`
- `Views/InterviewView.swift`、`Views/HistoryView.swift`、`Views/RootView.swift`
- `App/InterviewSpeakingCoachApp.swift`
- `Tests/`

不改 `project.yml`、`Support/`、`Resources/`。不新增源文件（因此不需要 `xcodegen generate`）。

### 2.4 测试（`Tests/`）
- 时间格式（`0` → `0:00`、`65.4` → `1:05`、`599.9` → `9:59`）抽成纯函数并测试。
- `seek` 夹取（负数 → 0，超过总长 → 总长）抽成纯函数并测试。
- `SpeechOutput` 其余与 `AVAudioPlayer` 相关的状态逻辑不强求单测。
- `CoachReview`：`grammarIssues` 中一条缺 `quote`、一条完整 → 解码成功，只剩完整那条。
- `SpeechMetrics`：片段 `"had a"`、`"them in the"` 时按 5 个词计算 WPM。
- 现有 15 个测试保持通过；遗留第 3 条若改变了原有测试的预期值，改预期并在报告里说明。

### 2.5 验证（全部要跑，结果写进完成报告）
```
cd /Users/fredcu/Project/InterviewSpeakingCoach
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-PB-1/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-PB-1/dd.noindex build
```
- macOS 测试：写明测试数和失败数。iOS 只编译。
- 逐条写出：每个停止时机（按钮停止、播完、切标签、返回上一页、进后台、开始录音、开始读题）和暂停、继续、拖动进度条分别由哪段代码负责（文件:行），以及进度更新在哪里停掉。

### 2.6 不做
- 倍速、波形、后台继续播放。
- 不改识别、评分流程；不做 SA-B 的内容。

---

## 3. 任务 SA-B：逐字转写实验（防止识别器把语法和发音改对）

**只做实验，不改 App。**

授权：Fred 派发本任务即同意下载 3.3 节列出的内容：WhisperKit Swift 包和 3 个 Whisper 模型；PH 用的 `facebook/wav2vec2-lv-60-espeak-cv-ft` 模型、Python 包 `transformers` / `torch`（装在 `~/Project-work/isc-SA-B/venv`）、`brew install espeak-ng`。不下载其他内容。开工前另确认 `df -h ~` 可用空间 ≥ 10 GB。

### 3.1 背景
App 现在用 Apple `SFSpeechRecognizer`（en-AU、本地识别）。2026-11-05 实测，它会把语法错误改掉：

| 原话 | 识别结果 |
|---|---|
| we has | we had |
| I talk | I talked |

模型只能看到改过的文字稿，过去时、主谓一致这类错误会漏检。发音也一样：识别器靠上下文把发错的词"猜"回正确的词（例如把 "sink" 的发音识别成 "think"），文字稿看不出发音错了。**纠正语法和发音偏差是这个 App 的目的之一（Fred 2026-11-05），识别器不能替用户改对。**

先读：`docs/SPEECH_ASSESSMENT_PLAN.md` 第 5 节、`docs/handoffs/SA-A-review.md`「复跑」、`Services/SpeechInput.swift`（A1 基线必须与它的识别配置一致）。

### 3.2 要回答的问题
1. 哪种本地识别方式最能保留原话里的语法错误？
2. 哪种方式最能暴露发音错误（不把发错的词猜回正确的词，或能标出来）？
3. 它在 iPhone 上能不能用（模型大小、速度）？
4. 不换识别器时，Apple 的低置信度能不能可靠地标出"被改过的地方"（语法和发音两类）？

### 3.3 候选

| 编号 | 方式 | 说明 |
|---|---|---|
| A1 | `SFSpeechRecognizer` 现有配置 | 基线：en-AU、`requiresOnDeviceRecognition`、`SFSpeechAudioBufferRecognitionRequest`，与 `Services/SpeechInput.swift` 一致 |
| A2 | `SFSpeechRecognizer` 调参 | 同 A1，再分别试 `taskHint = .dictation`、`addsPunctuation = false`；只报告有差别的组合 |
| A3 | `SpeechAnalyzer` + `SpeechTranscriber` | macOS/iOS 26 起的新接口，en-AU（不支持则 en-US）。语音资源按系统方式下载。用法以当前 SDK 的 `Speech.swiftinterface` 为准 |
| W1 | WhisperKit `openai_whisper-base.en` | iPhone 可用的小模型 |
| W2 | WhisperKit `openai_whisper-small.en` | 中等 |
| W3 | WhisperKit `openai_whisper-large-v3-v20240930_turbo` | Mac 上的上限参考 |
| W1p–W3p | 同 W1–W3，加提示词 | 用 WhisperKit 的 prompt（`DecodingOptions` 里的提示 token，名称以所用版本源码为准），提示词：`Umm, so I go there and we has, uh, many problem. He don't know.`（示范"保留原话错误和口头禅"）|
| PH | 音素识别器（只测发音句） | Hugging Face `facebook/wav2vec2-lv-60-espeak-cv-ft`，输出 IPA 音素，不经过词语言模型，不会"猜"成正确的词。用 Python。期望音素用 `espeak-ng` 由**意图词**生成，与识别出的音素对齐比较，标出发错的词。这是"用文字稿作参照"的自由回答发音检查思路，先验证可行性；能否上 iPhone 另议 |

WhisperKit：GitHub `argmaxinc/WhisperKit`，Swift Package，用最新正式版本；模型从 Hugging Face `argmaxinc/whisperkit-coreml` 下载。开工前确认许可证（预期 MIT），写进报告。

某个候选跑不起来（资源下载失败、模型加载失败等）：记录报错原文，跳过继续，不要为它改系统设置。

### 3.4 测试音频

**语法句（12 句，原文即标准答案，一字不改）**
1. `Yesterday we has a meeting with the supplier.`
2. `I talk to them last week and they agree.`
3. `The stock become more better after we change the forecast.`
4. `He don't know the replenishment process.`
5. `We discuss about the delivery problem many time.`
6. `I am responsible for inventory planning since three years.`
7. `There is many SKU in the warehouse.`
8. `She go to the store every Monday and check the shelf.`
9. `Last year I lead a project for ERP migration.`
10. `The supplier was late, so I call them and ask for reason.`
11. `We have reduce the stock out by improve the forecast.`
12. `I was responsible for inventory planning and replenishment.`（无错误，对照句）

每句的错误位置（"错误点"）在报告里列成表并计数（第 12 句为 0）。

**发音句（8 句）**：用中文母语者常见的发音偏差，把错误读音**拼成另一个词**让 `say` 读出。意图句是用户想说的，实际读音句是传给 `say` 的；两者都记进文件。

| # | 意图句 | 实际读音句（传给 `say`） | 偏差 |
|---|---|---|---|
| P1 | `I think the forecast was wrong.` | `I sink the forecast was wrong.` | th → s |
| P2 | `We have three warehouses.` | `We have tree warehouses.` | th → t |
| P3 | `It was a very busy week.` | `It was a wery busy week.` | v → w |
| P4 | `I reviewed the stock report.` | `I lewiewed the stock report.` | r → l |
| P5 | `The truck arrived late.` | `The truck allived late.` | r → l |
| P6 | `We checked the price.` | `We check the plice.` | 词尾 -ed 丢失 + r → l |
| P7 | `I worked with the supplier.` | `I work with the supplier.` | 词尾 -ed 丢失 |
| P8 | `The shelf was full.` | `The self was full.` | sh → s |

P6、P7 同时是语法问题（过去时丢失），两类统计都计入。

**声音**：语法句和发音句都用以下 4 种声音各合成一次（`say -v <声音> -o <文件>.wav --data-format=LEI16@16000 "<句子>"`），共 48 + 32 = 80 段：
- `Karen`（en_AU）
- `Samantha`（en_US）
- `Daniel (English (UK))`
- `Flo (Chinese (China mainland))`（中文声音读英文，模拟中文口音）

**Fred 的真实录音（可选）**：如果 `~/Project-work/isc-SA-B/fred/` 下有音频（语法句用 `01.m4a`–`12.m4a`，发音句用 `P1.m4a`–`P8.m4a`，按意图句自然地读），一并测试，单独成表。没有就跳过并在报告里写明。不要向 Fred 索要录音。

### 3.5 测量
每个候选、每段音频记录：
- 转写原文（全部写进 CSV）；
- **语法错误保留率**：每个错误点，转写是否保留了原话的错误形式（例：第 1 句转写含 "we has" 记为保留）。规则：转写与原文统一小写、去标点后，按词比对错误点所在的词；
- **发音偏差暴露率**：转写是否写出了实际读音对应的词（例：P1 含 "sink" 记为暴露；写成 "think" 记为被隐藏）；
- WER（词错误率），语法句以原文为准，发音句以实际读音句为准；
- 耗时：从送入音频到拿到最终结果；WhisperKit 另记模型首次加载耗时；
- 模型或资源占用的磁盘大小。

置信度（问题 4）：
- A1 记录每个片段的 `confidence`；WhisperKit 记录词级概率（如可得）；
- 对每个"被改掉的错误点"或"被隐藏的发音偏差"，看覆盖它的片段置信度是否 < 0.5（命中率）；
- 对没被改的词，统计 < 0.5 的比例（误报率）。

PH：偏差位置是否被标出（标出率）；对照句和每句里读对的词的误报率。

### 3.6 实现要求
- 实验代码全部放在 `~/Project-work/isc-SA-B/`，**不放进仓库**。建议：一个 Swift Package 可执行目标或一个小 macOS App 工程，加 PH 的 Python 脚本。
- Apple 语音识别需要权限：命令行进程直接调用会被系统终止（`__TCC_CRASHING_DUE_TO_PRIVACY_VIOLATION__`）。打包成带 `NSSpeechRecognitionUsageDescription` 的 `.app`，Bundle ID 用 `net.icuai.isc.srcheck`，用 `open` 启动，结果写到文件。系统弹出授权框时，告诉 Fred 并等待，不要绕过。
- 所有识别都在本机完成，不调用任何云端识别（A1–A3 设为本地识别，确认 `supportsOnDeviceRecognition` 为 true，否则报告）。
- 判分写成脚本（Python 或 Swift），输入转写 CSV，输出表格；同一份 CSV 重跑结果必须一致。

### 3.7 输出
仓库内只新增 `docs/research/SA-B-asr-verbatim.md`（和完成报告），包含：
1. 环境：机器、系统版本、Xcode、WhisperKit 版本与许可证、模型名与磁盘大小。
2. 语法总表：候选 × 声音的错误保留率、WER、平均耗时。
3. 按错误类型（过去时、主谓一致、比较级、介词、复数、其他）的保留率。
4. 发音总表：候选 × 声音的暴露率；PH 的标出率和误报率；按偏差类型（th、v/w、r/l、词尾、sh）分列。
5. 问题 4 的结论：语法和发音两类各自的命中率、误报率。
6. 推荐：语法和发音分别选哪个方案进 App（可以是组合，例如"转写用 X，发音检查用 Y"），理由，iPhone 上的预期速度和体积；如果都不理想，直说。
7. 附录：判分脚本路径和运行命令、全部转写 CSV（或其路径 + `shasum -a 256`）。

合成语音的发音偏差是"拼成另一个词"造出来的，比真人的偏差更明显。报告里写明这个局限，结论以真人录音为准。

### 3.8 允许改动的路径
- 仓库内：只新增 `docs/research/SA-B-asr-verbatim.md`、`docs/handoffs/SA-B-completed.md`。
- 仓库外：`~/Project-work/isc-SA-B/`。

### 3.9 验证（结果写进完成报告）
- 判分脚本对同一份转写 CSV 跑两次，输出一致（贴两次输出的 `shasum -a 256`）。
- 手工抽查：从 CSV 随机挑 5 行，人工判断错误点或偏差是否保留，与脚本结果对照，写出 5 行原文和两边结论。
- `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 比 SA-B 开工时只多出 3.8 节的两个文件。
- 完成报告另写：跳过的候选及原因。

### 3.10 保留与不做
- **保留**：音频、转写 CSV、判分脚本、实验源码留在 `~/Project-work/isc-SA-B/`，供审核复跑；下载的模型也保留，报告写明路径和大小，由 Fred 决定是否删除。
- 不改 App 源码、`project.yml`、工程；不把 WhisperKit 加进项目依赖。
- 不用模拟器；不调用云端识别；不下载 3.3 节以外的模型和工具。
