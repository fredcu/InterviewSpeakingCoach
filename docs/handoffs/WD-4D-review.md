# WD-4D 审核：单词练习"判断不了"时不算通过

- 审核：Claude 主会话，2026-11-15；执行端：Codex（`codex exec`，由审核方启动）
- 结论：**通过**。

## 核对
- 三种情况都返回 `isAssessable: false`：`words` 为空、置信度全为 0、找不到对应词（`asrWord?.confidence` 为 nil）。目标词没对上时仍返回 `.missed`。
- `DrillResult` 没改，`PracticeWords.json` 格式没变。
- `record(answer:)` 判断不了时：不记录这次尝试、删除录音、不请求反馈；界面在结果位置显示"没听清，再录一次"。每个开始、切换、记录的入口都会重置 `needsRecordingRetry`。
- `Tests/WordDrillTests.swift` 原来的全 0 断言已改，新增情况都有测试；Coach 测试覆盖了尝试次数不变、录音被删、`isPassed` 不变。
- 审核方自己跑了 macOS 全部测试：173 个，1 个跳过，0 失败。

## 备注（不需要返工）
- 判断不了时 `result` 仍是 `.clear`，只靠 `isAssessable` 区分。现在 `WordDrill.evaluate` 只有 `WordDrillCoach.record(answer:)` 一个调用方，并且检查了这个标志，所以安全。以后新增调用方时必须先检查 `isAssessable`。
