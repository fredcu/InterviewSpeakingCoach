# WD-4 实测：Fred iPhone 练习数据分析（2026-11-15）

> 审核方（Claude 主会话）。Fred 2026-11-15 决定：不做多模型评审，不找人听写，用 App 已有录音存档做依据。
> 本文取代 `WD-4-pronunciation-intelligibility-multimodel-review.md` 第 5–8 节的阶段与评审流程。

## 数据与方法

- 来源：Fred's iPhone（`00008150-00043C581480401C`）上 `net.icuai.interviewspeakingcoach.ios` 的数据容器，只读复制。
  - 41 段面试回答（2026-11-05 至 11-12），全部有录音；`PracticeWords.json` 共 68 个词，19 次 Word Drill 尝试。
  - Mac 端没有会话数据。
- 对照：本地 `mlx-community/whisper-small-mlx`，**不给任何上下文提示**（`initial_prompt` 为空，`condition_on_previous_text=False`），相当于一个不了解岗位的听者。
- 局限：Whisper 也是 ASR，也有语言模型偏差，不等于真人听感。下面只采用**跨多段回答重复出现**、或 **Apple 与 Whisper 都听错**的词对。

## 发现 1（最严重）：App 只保存了每段回答的最后一小段

| | 词数 |
|---|---|
| Whisper 从 41 段录音听到 | 4845 |
| App 保存的 transcript | 731（**15%**） |
| 保存不到一半的回答 | **39 / 41** |

例：一段 190 秒的回答，Whisper 听到 159 词；App 只保存 `Across the national get a walk`（6 词）。

后果：
- 面试官模型拿到的是碎片，3 次回 "I'm sorry, I didn't quite catch that"。原以为是发音问题，**主要是 App 自己丢了内容**。
- 评分、语速（WPM）、低置信度词、自动收词都基于碎片，不可信。

代码位置：`Services/SpeechInput.swift` 的识别回调每次都用 `self.transcript = text` 覆盖，`finalWords` 也只取最后一次结果。iOS 18 本地识别遇到停顿后，`bestTranscription` 会从新的一句重新开始，前面的内容就被覆盖掉了。（根因是推断，要实现方用录音复现确认。）

## 发现 2：自动收词收的是"听错后的词"，不是 Fred 想说的词

词库 68 个词，例如 `yuppie`（= ERP）、`obtuse`（= Optus）、`appearance`（= experience）、`princess`、`subside`、`wires`、`pass`（= parts）。练 `yuppie` 没有意义。
另有大量功能词、常用词（`not`、`from`、`when`、`have`、`would`），只因为置信度低就被收进来，属于噪音。68 个词里只练过 7 个。

## 发现 3：真实易被听错的词（证据由强到弱）

| Fred 想说 | 被听成 | 次数 / 证据 | 推断的原因 |
|---|---|---|---|
| lead time(s) | need time / near time | Whisper 11 次，`lead time` 只对 1 次 | 词首 /l/ 发成 /n/ |
| led、last (buy) | need、NAST | 多次 | 同上 |
| experience | appearance | Whisper 6 次，Apple 也有 | 弱读的 "ex-" 丢失 |
| inventory | event / eventary / even the | Whisper 约 8 次 | 首音节重音 IN- 太弱 |
| replenishment | replacement；Apple 听成 punishment | Whisper 13 次，`replenishment` 0 次 | 中间音节被吞 |
| ERP system | ERPC team / EIPC teams / IPC team | Whisper 7 次 | "system" 的 /s/ 和尾音 |
| Optus | obtuse / optos / Optis | 两个 ASR 都错 | /p/ 与元音 |
| parts | pass / paths / pairs | 两个 ASR 都错 | 词尾 /ts/ 丢失 |
| master data | mass data | 4 次 | 词尾 /tər/ 丢失 |
| suppliers | supplies | 4 次以上 | 词尾 /ərz/ 太弱 |
| aim | arm | 两个 ASR 都错 | 元音 |
| stocktakes、tied up | stock tax、tight it up | 两个 ASR 都错 | 词尾辅音 |
| health（Word Drill 单词） | House | Apple 6/6 | /lθ/ |
| data（Word Drill 单词） | Tata | Apple 4/6 | 词首 /d/ 清化 |

规律：**词首 /l/→/n/**、**词尾辅音丢失**、**长词弱读音节被吞**。三条都属于"影响第一次听懂"的问题，与口音无关。

注：公司名 Culligan 被听成 Carnegie / Kalingen / Cardigan 等，专有名词 ASR 本就难认，不作为证据。

## 发现 4：Word Drill 假过关在真实数据里还没出现

8 次 `clear` 全部带有效置信度（0.62–0.99），没有 `confidence == nil` 的 `clear`。代码路径的问题仍然存在（见上一份评审），但优先级低于发现 1、2。

## 任务（Fred 2026-11-15 同意，WD-4A/B/D 已写进 `next-execute-prompt.md`；WD-4C 由 Fred 手动做）

1. **WD-4A 修复整段转写（P0）**：识别结果在停顿后重新开始时，把前面已经定稿的文字和词保留下来再拼接；`transcript`、`finalWords`、指标都基于整段。
   验收：用 Fred 的 3 段长录音（190s / 182s / 106s）通过 `SFSpeechURLRecognitionRequest` 走同一套拼接逻辑，保存的词数接近 Whisper 的结果（≥ 80%）。录音只在本地使用，不进仓库。
2. **WD-4B 收词改为收"想说的词"（P0）**：去掉"低置信度就收"的规则，改为面试后让模型对照岗位 JD / 简历 / 题库，把疑似听错的词还原成想说的词（如 `yuppie → ERP`），**由 Fred 确认后**再加入词库；功能词不收。
3. **WD-4C 种子词库（P1，不改代码）**：把发现 3 的 12 个词加进 Word Drill，用 Fred 自己回答里的句子练句子模式。现有功能就能做。
4. **WD-4D 假过关修复（P1）**：同上一份评审——判断不了（无 final、置信度全 0、找不到对应词）时不记录这次尝试，提示重录；改 `Tests/WordDrillTests.swift:30` 的断言。

不做：音素打分、换识别器、多模型评审、自适应复习。等 WD-4A 修好、积累一周完整转写后，再用同样方法复测一次发现 3 的词，看是否减少。
