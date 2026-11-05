# SA-B 开发文档：逐字转写实验（防止语法错误被识别器改掉）

依据：`docs/SPEECH_ASSESSMENT_PLAN.md` 第 5 节、`docs/handoffs/SA-A-review.md`「复跑」。本文件是实验规格；执行流程、验证和完成步骤见 `docs/handoffs/SA-B-execute.md`。

## 1. 背景

App 现在用 Apple `SFSpeechRecognizer`（en-AU、本地识别）。2026-11-05 实测，它会把语法错误改掉：

| 原话 | 识别结果 |
|---|---|
| we has | we had |
| I talk | I talked |

模型只能看到改过的文字稿，所以过去时、主谓一致这类错误会漏检。

发音也有同样的问题：识别器靠上下文把发错的词"猜"回正确的词（例如把 "sink" 的发音识别成 "think"），文字稿里看不出发音错了。**纠正语法和发音偏差是这个 App 的目的之一（Fred 2026-11-05），识别器不能替用户改对。**

## 2. 目标

**只做实验，不改 App。** 回答四个问题，给出有数据的推荐：

1. 哪种本地识别方式最能保留原话里的语法错误？
2. 哪种方式最能暴露发音错误（不把发错的词猜回正确的词，或能标出来）？
3. 它在 iPhone 上能不能用（模型大小、速度）？
4. 不换识别器时，Apple 的低置信度能不能可靠地标出"被改过的地方"（语法和发音两类）？

## 3. 候选

| 编号 | 方式 | 说明 |
|---|---|---|
| A1 | `SFSpeechRecognizer` 现有配置 | 基线：en-AU、`requiresOnDeviceRecognition`、`SFSpeechAudioBufferRecognitionRequest`，与 `Services/SpeechInput.swift` 一致 |
| A2 | `SFSpeechRecognizer` 调参 | 同 A1，再分别试 `taskHint = .dictation`、`addsPunctuation = false`；只报告有差别的组合 |
| A3 | `SpeechAnalyzer` + `SpeechTranscriber` | macOS/iOS 26 起的新接口，en-AU（不支持则 en-US）。语音资源按系统方式下载。用法以当前 SDK 的 `Speech.swiftinterface` 为准 |
| W1 | WhisperKit `openai_whisper-base.en` | iPhone 可用的小模型 |
| W2 | WhisperKit `openai_whisper-small.en` | 中等 |
| W3 | WhisperKit `openai_whisper-large-v3-v20240930_turbo` | Mac 上的上限参考 |
| W1p–W3p | 同 W1–W3，加提示词 | 用 WhisperKit 的 prompt（`DecodingOptions` 里的提示 token，名称以所用版本源码为准），提示词：`Umm, so I go there and we has, uh, many problem. He don't know.`（示范"保留原话错误和口头禅"）|

| P1 | 音素识别器（只测发音，第 4.3 节） | Hugging Face `facebook/wav2vec2-lv-60-espeak-cv-ft`（输出 IPA 音素，不经过词语言模型，不会"猜"成正确的词）。实验可用 Python（`transformers`、`torch`，装在 `~/Project-work/isc-SA-B/venv`）。期望音素用 `espeak-ng` 由**意图词**生成（`brew install espeak-ng`，如未安装），与识别出的音素对齐比较，标出发错的词。这是"用文字稿作参照"的自由回答发音检查思路，先验证是否可行；能否上 iPhone 另议 |

WhisperKit：GitHub `argmaxinc/WhisperKit`，Swift Package，用最新的正式版本；模型从 Hugging Face `argmaxinc/whisperkit-coreml` 下载。开工前在仓库确认许可证（预期 MIT），写进报告。只下载上表 3 个模型，不下载其他。

## 4. 测试音频

### 4.1 句子（共 12 句，原文即标准答案，一字不改）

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

每句里的错误位置（"错误点"）在报告里列成表，共计数（第 12 句为 0）。

### 4.2 声音

每句用以下 4 种声音各合成一次（`say -v <声音> -o <文件>.wav --data-format=LEI16@16000 "<句子>"`），共 48 段：

- `Karen`（en_AU）
- `Samantha`（en_US）
- `Daniel (English (UK))`
- `Flo (Chinese (China mainland))`（用中文声音读英文，模拟中文口音）

### 4.3 发音偏差句（共 8 句）

用中文母语者常见的发音偏差，把错误读音**拼成另一个词**让 `say` 读出（文件里同时记下"意图句"和"实际读音句"）。意图句是用户想说的，实际读音句是合成时传给 `say` 的：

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

用 4.2 的 4 种声音各合成一次，共 32 段。

测量：
- **发音偏差暴露率**：转写是否写出了实际读音对应的词（例：P1 转写含 "sink" 记为暴露；写成 "think" 记为被隐藏）。
- 被隐藏时，覆盖该词的片段置信度是否 < 0.5（A1）或词概率是否偏低（WhisperKit 的词级概率，如可得）。
- P1 候选：识别出的音素与意图词的期望音素对齐后，偏差位置是否被标出；同时统计对照句（第 12 句和每句里读对的词）的误报率。

P6、P7 同时是语法问题（过去时丢失），两种统计都计入。

### 4.4 Fred 的真实录音（可选）

如果 `~/Project-work/isc-SA-B/fred/` 下有音频文件（文件名为句子编号，例如 `03.m4a`；发音句用 `P1.m4a`–`P8.m4a`，按意图句自然地读），一并测试，单独成表。没有就跳过并在报告里写明。不要向 Fred 索要录音。

## 5. 测量

每个候选、每段音频记录：

- 转写原文（全部写进报告附录的 CSV）；
- **错误保留率**：每个错误点，转写是否保留了原话的错误形式（例：第 1 句转写含 "we has" 记为保留）。判断规则：转写与原文统一小写、去标点后，按词比对错误点所在的词。
- WER（词错误率），以原文为准；
- 耗时：从送入音频到拿到最终结果；WhisperKit 另记模型首次加载耗时；
- 模型或资源占用的磁盘大小。

另外针对第 3 个问题（只对 A1）：

- 记录每个片段的 `confidence`；
- 对每个"被改掉的错误点"，看覆盖它的片段置信度是否 < 0.5；
- 对没被改的词，统计 < 0.5 的比例（误报率）。

## 6. 实现要求

- 实验代码全部放在 `~/Project-work/isc-SA-B/`，**不放进仓库**。建议：一个 Swift Package 可执行目标，或一个小 macOS App 工程。
- Apple 语音识别需要权限：命令行进程直接调用会被系统终止（`__TCC_CRASHING_DUE_TO_PRIVACY_VIOLATION__`）。做法：打包成带 `NSSpeechRecognitionUsageDescription` 的 `.app`，Bundle ID 用 `net.icuai.isc.srcheck`，用 `open` 启动，结果写到文件。第一次运行时系统可能弹出授权框，需要 Fred 点"允许"：此时在给 Fred 的消息里说明并等待，不要绕过。
- 所有识别都在本机完成；不调用任何云端识别（A1–A3 设置为本地识别，确认 `supportsOnDeviceRecognition` 为 true，否则报告）。
- 判分写成脚本（Python 或 Swift 均可），输入转写 CSV，输出表格；同一份 CSV 重跑结果必须一致。

## 7. 输出

仓库内只新增一个文件：`docs/research/SA-B-asr-verbatim.md`，包含：

1. 环境：机器、系统版本、Xcode、WhisperKit 版本与许可证、模型名与磁盘大小。
2. 总表：候选 × 声音的错误保留率、WER、平均耗时。
3. 按错误类型（过去时、主谓一致、比较级、介词、复数、其他）的保留率。
4. 发音偏差总表：候选 × 声音的暴露率；P1 的标出率和误报率；按偏差类型（th、v/w、r/l、词尾、sh）分列。
5. 第 4 个问题的结论：语法和发音两类各自的命中率、误报率。
6. 推荐：语法和发音分别选哪个方案进 App（可以是组合，例如"转写用 X，发音检查用 Y"），理由，iPhone 上的预期速度和体积；如果都不理想，直说。
7. 附录：判分脚本的路径和运行命令、全部转写 CSV（或其路径 + `shasum -a 256`）。

合成语音的发音偏差是"拼成另一个词"造出来的，比真人的偏差更明显。报告里要写明这个局限，结论以真人录音（4.4）为准。

## 8. 不做

- 不改 App 的任何源文件、`project.yml`、工程。
- 不把 WhisperKit 加进项目依赖。
- 不装真机、不用模拟器。
- 不下载第 3 节以外的模型和工具。
