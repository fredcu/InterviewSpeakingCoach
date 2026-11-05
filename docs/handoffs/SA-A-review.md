# SA-A 审核：自由回答的流利度、清晰度和语法细化

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/SA-A-completed.md`（外部执行端，第 1 轮）
- **结论：通过。** 规格 3.1–3.5 都已实现，复跑结果和报告一致。两项小问题不阻塞，记为遗留，下次动到这些文件时一并修。

## 通过的部分

- 工作区：只改了开发文档第 2 节允许的路径；`project.pbxproj` 的改动只是 XcodeGen 加入两个新文件。没有提交、没有建分支。
- **3.1 final 结果**：`stop()` 不再固定睡 450 ms，改为等 `isFinal` 或报错，3 秒超时。final 先到时立即返回；超时、报错时仍返回已有文字稿，指标为 nil。`finishAnswer` 有 `phase == .recording` 守卫，`stop()` 不会被并发调用两次，continuation 不会泄漏。
- **3.2 指标**：`SpeechMetrics.calculate` 是纯函数，输入是简单值；阈值 1.5 秒、0.5 是命名常量；空输入返回 nil；全 0 置信度时不列识别不清的词；无 metadata 时语速回退到首末词时间。`InterviewExchange.wordsPerMinute` 优先用指标。
- **3.3 模型**：提示词加了指标块；置信度无效时写 "unavailable"，并要求 clarity 返回 null；保留了 `Never score phoneme pronunciation or accent from text.`；`quote` 必须是原文。`GrammarIssueType` 未知值解码为 `other`。新字段全部可选，旧 JSON 能解码。没改 `temperature`、`max_tokens`、超时。
- **3.4 界面**：评分卡显示六项；识别不清的词、长停顿次数、语法问题三块为空时不显示；历史页复用 `ExchangeCard`，同样显示。两处提示已换成规定的一句。没有加副标题或说明行。
- **3.5 测试**：开发文档列出的情况都有测试，含 1.5 秒边界和未知类型。

## 复跑（审核方）

- `xcodebuild … -scheme InterviewSpeakingCoach-macOS … test`：15 个测试，0 失败。
- `xcodebuild … -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' … build`：成功。唯一警告是界面方向支持（基线就有，不是本次引入）。
- Apple Speech 实测：命令行脚本没有语音识别权限，被 TCC 终止（`__TCC_CRASHING_DUE_TO_PRIVACY_VIOLATION__`）。改为打包成带 `NSSpeechRecognitionUsageDescription` 的小 App（`~/Project-work/isc-SA-A-review/SRCheck.app`），Fred 授权后，用和 App 相同的 `SFSpeechAudioBufferRecognitionRequest`（en-AU、本地识别、partial 开）识别合成语音 "So yesterday we has a supplier who was late many times. I talk to them and the stock become more better."，并用本次的 `SpeechMetrics.calculate` 计算：
  - final 结果在 `endAudio()` 后 0.24 秒到达，3 秒上限足够。
  - 每个片段都有置信度（0.19–0.97），metadata 有值（`speechDuration=5.7`、`averagePauseDuration=0.2535`）。`calculate` 输出正常，识别不清的词：`had a`（0.19）、`them in the`（0.48）。
  - **识别器把语法错误改掉了**：转写为 "we had"、"I talked"，原话是 "we has"、"I talk"；"become more better" 保留。四处错误里两处被藏掉，模型看不到。被改的地方置信度正好最低（`had a` 0.19）。这证实了方案阶段 B 的必要性。
  - 合成语音很标准，Fred 的真实录音结果会不同；麦克风路径仍待 Fred 试用。
- 执行端的真实模型请求：返回 JSON 能被新 `CoachReview` 解码，`quote` 都是原文。模型漏了 "I talk"（应为 "I talked"），并把 "more better" 标成 `past_tense`（应为 `other`）。这是模型判断质量的问题，不是代码问题，先观察 Fred 的实际使用。

## 遗留（不阻塞）

1. **一条格式不全的语法问题会让整份评分失败。** `GrammarIssue.quote`、`correction` 是必填字段。模型只要有一条漏了其中一个键，整个 `CoachReview` 解码失败，用户看到"无法解析模型返回的内容"，只能重试。建议：逐条解码，丢掉坏的条目，其余照常显示。
2. **提示词里的数字没有格式化。** `confidence` 来自 `Float`，转成 `Double` 后会打印成 `0.7400000095367432` 这样的长数字；秒数也一样。不影响结果，但浪费 token、可读性差。建议：秒数保留 1 位小数，置信度保留 2 位。
3. **语速少算。** 实测中 Apple 的一个片段可能含多个词（`had a`、`them in the`），`calculate` 按片段数算 WPM：18 个片段算出 189，实际 21 个词约 221（metadata 的 `speakingRate` 也是 221）。建议：按片段内的空格拆词计数，或有 metadata 时直接用 `speakingRate`。
4. **（观察）旧识别任务的回调可能晚到。** 理论上，上一题 `cancel()` 后的报错回调如果在下一题 `start()` 之后才到，会把 `recognitionFinished` 置为 true，下一题停止时不等 final 就返回，那一题没有指标。两题之间要经过一次模型评估（至少几秒），实际几乎不会发生，不修，记录在案。

## 未验证

- 麦克风实时录音路径和界面显示效果（识别本身已用合成语音验证）。验收：Fred 试用。

## 下一步

审核方提交本次改动。遗留 1–3 并入下一个动到 `Models/InterviewModels.swift`、`Services/LLMClient.swift` 或 `Services/SpeechMetrics.swift` 的任务。阶段 B（防止语法错误被识别器改掉）由实测证实有必要，建议 Fred 优先排。
