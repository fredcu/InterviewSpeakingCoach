# 发音与语法评估方案

状态：2026-11-05 定稿第一版。阶段 A（SA-A）已完成，见 `docs/handoffs/SA-A-review.md`。阶段 B 实验已派发：任务 SA-B，规格在 `next-execute-prompt.md` 第 3 节（也测发音偏差是否被识别器隐藏）。C 待 Fred 决定。

## 1. 目标

面试练习时，除了现有的内容评分（岗位相关性、具体证据、回答结构、语法时态），还要检查**发音清晰度、流利度和语法**。目标是让澳大利亚招聘经理能轻松听懂，不是消除口音。

## 2. 基本原则

- **自由回答（面试题）没有标准句子**，不做音素级评分。只测清晰度（识别置信度）、流利度（停顿、开口延迟、语速）和文字稿里的语法。
- **跟读练习（有标准句子）** 才做音素级评分（阶段 C）。
- 全部本地运行：录音不出设备/局域网。LLM 继续用 LM Studio（当前 `google/gemma-4-26b-a4b-qat`，Thinking 关）。
- 优先用 Apple 原生能力，确实不够再引入依赖。
- 自动评分只是参考，界面上不能宣称是音素级或口音评分。

## 3. 已确认的事实（2026-11-05 实测）

- LM Studio 的 `/v1/chat/completions` 只接受 `text` 和 `image_url`，传 `input_audio` 返回 HTTP 400。**Gemma 不能直接听录音**，声学指标必须在 App 内算好后以文字交给模型。
- Gemma 关思考时一次评分 5–9 秒；开思考 33–47 秒，质量无明显差别。保持关闭。
- 现有 `SpeechInput.stop()` 在 `endAudio()` 后只等 450 ms 就 `cancel()`，**可能拿不到 final 结果**。Apple 的词级 `confidence` 和 `speechRecognitionMetadata` 只在 final 结果里才有值，阶段 A 必须改成等待 final。

## 4. 阶段 A：自由回答的流利度、清晰度和语法细化（已派发）

数据来源全部是 Apple Speech 的 final 结果，不加依赖。

| 指标 | 来源 |
|---|---|
| 开口延迟 | 第一个 `SFTranscriptionSegment.timestamp`（从开始录音算） |
| 语速 WPM | 词数 / `speechRecognitionMetadata.speechDuration`，无 metadata 时回退到首末词时间差 |
| 平均停顿 | `speechRecognitionMetadata.averagePauseDuration` |
| 长停顿 | 相邻词间隔 ≥ 1.5 秒，记录前一个词和时长 |
| 识别不清的词 | `confidence` < 0.5 的词（阈值做成常量） |
| 平均置信度 | 全部词 `confidence` 平均 |

模型侧：
- 评分 JSON 新增 `fluency`、`clarity`（1–5）和 `grammarIssues` 数组（每项 `quote`、`correction`、`type`：`past_tense` / `agreement` / `article` / `preposition` / `other`）。
- 指标作为文字块放进评估提示词；明确告诉模型：清晰度来自识别置信度，只代表"是否容易被听懂"，不是口音或音素判断。

界面：评分卡显示六项；列出识别不清的词和语法问题（原句 → 改正）。不加说明性副标题；现有两处"没有发音评分"的提示改成准确描述。

数据：新字段全部可选，旧会话 JSON 必须仍能读取。

## 5. 阶段 B：防止语法错误被识别器"顺掉"（待定，已证实有必要）

Apple 识别器带语言模型，会把语法错误改掉。2026-11-05 实测（合成语音，en-AU 本地识别）："we has" 被转成 "we had"，"I talk" 被转成 "I talked"，四处错误藏掉两处；被改的片段置信度最低（0.19）。详见 `docs/handoffs/SA-A-review.md`。

做法：先做一次**实验**，不进主代码。
1. 用 `say` 或 Fred 的真实录音准备 10 段含典型错误的音频。
2. 分别用 Apple Speech 和 WhisperKit（Swift 包，Core ML，本地）转写，统计哪个保留错误更多。
3. 只有 WhisperKit 明显更忠实，才提议加入依赖（模型下载和体积要 Fred 同意）。

## 6. 阶段 C：跟读练习（Pronunciation Lab，音素级）

Fred 2026-11-05 决定：发音练习页（PR-1，基于识别转写，非音素级）完成并审核通过后，开始做本阶段，先调研音素评分引擎，再接入 PR-1 的发音练习页。

2026-11-06：PR-1 已通过。第一步 PH-1（离线实验，规格在 `next-execute-prompt.md` 第 2 节）：用 speechocean762 真人语料比较 4 种判法，按门槛决定是否做 PH-2（Mac 本地服务 + 接入发音练习页）。

- 内容：Fred 工作经历里的高频句（例："I was responsible for inventory planning and replenishment."），听标准读音 → 跟读 → 逐词/音素反馈 → 重练。
- 候选引擎：OpenPronounce（Python，据称 MIT），作为 Mac 本地服务运行，iPhone 经局域网调用，和 LM Studio 同一种用法。
- 先做调研：核实仓库、许可证、接口、M 系列芯片上的速度和对中文母语口音的误判情况，再写设计。之前 GPT 方案中的项目信息（星数、许可证）尚未核实。

## 7. 不做

- 不根据文字稿评口音或音素。
- 不把录音上传云端（Azure 等）；如以后需要，单独征求 Fred 同意。
- 不做实时打断、全双工对话（路线图 P2）。
