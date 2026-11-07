# WD-1 审核

- 审核：Claude 主会话（2026-11-07）
- 结论：**返工第 1 次**（外部执行端）。3 处缺陷，其余通过。

## 通过的部分

- 数据模型、`DrillRules` 常量、`PracticeWordList`（去重合并、功能词只过滤自动添加、校验、截断 30、只清练习录音、`origins` 录音不动）、`PracticeWordStore`（ISO8601、原子写、坏文件改名、旧格式可读）符合规格。
- `WordCard.validated`、词卡提示词、`parseWordCard`：音节拼不回、`stressIndex` 越界、例句不含该词、ipa 为空都有处理和测试。
- 反馈提示词原样包含「你不能根据这些文字信息判断音素或口音…」限制句；`.clear` 不调模型。
- `SpeechOutput`：声音选择排序、片段夹取抽成纯函数并有测试；`compare` 用 `pendingComparison` 配合 `didFinish`/`didCancel`，被打断不会接着播录音。
- `MicrophoneOwner.wordDrill` 三方互斥有测试；`LowConfidenceWord.duration` 旧 JSON 可解码有测试。
- 审核方在含 WD-2 半成品的工作区重跑 macOS 全部测试：81 项，0 失败。

## 缺陷（见 `next-execute-prompt.md` 2.0）

1. `WordDrill.evaluate` 的 `heardAs` 找邻词取了紧挨着的位置而不是最近一个已对上的。`I really think so` / `I sink so` 得到 `"I sink"`，应为 `"sink"`（审核方用独立片段复现：前邻为 nil）。现有测试只覆盖单个词没对上，没抓到。
2. `isPassed` 只看最新 3 次是否跨 2 天，规格是整个 streak。第 1 天 1 次 + 第 2 天 3 次会永远不过关。
3. 「最近 5 次 ≥3 次 missed」的附加建议应由代码判断，现在交给模型数。

## 已接受的偏差

- `DrillAttempt.transcript`（可选）是 WD-2 执行端在停下前加的；审核方接受为 WD-1 接口的一部分，WD-2 显示整句对比要用。旧文件缺字段可读，有测试。
- `add` 对已有词只在 `.interview` 来源时 `interviewHitCount += 1`。

## 仍未验证（留给 Fred 试用）

真实麦克风下单个词的识别率；`alternativeSubstrings` 在 en-AU 本地识别下是否有内容；TTS 对比回放衔接；Fred 机器上最终选中的声音。

## 下一个角色

外部执行端：做返工，然后续做 WD-2。主会话每轮都审。

完成时间：15:18
