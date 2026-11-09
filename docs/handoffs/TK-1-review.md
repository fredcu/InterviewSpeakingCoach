# TK-1 审核

- **结论**：通过（首次提交，无返工）
- **审核方**：Claude 主会话

## 核对

- `PromptLibrary.lightSystem()` 与规格给的英文一句逐字一致（142 字符，审核方重新数过）；`wordCard`、`pronunciationFeedback`、`wordDrillFeedback` 改用它；`firstQuestion`、`modelAnswer`、`evaluate` 仍用 `system(job:)`。用户提示和解析没动。
- 三条新测试覆盖规格 3.4 的 1–3：轻量任务 system 等于 `lightSystem()` 且不含 JD/简历标记串；重任务含标记串；两次 `evaluate` 的 system 逐字节相同。
- 字符数对比（9000 + 9000）：18610 → 142，每个轻量请求少付 18468 字符。数字合理。
- 108 条测试审核方复跑通过（见 PV-1 审核）。

## 提醒

- 报告里承认第一次测试失败是桩数据写错，已修；不是产品代码问题。
- 轻量任务去掉职位上下文后输出质量是否变化，没有对真实模型比较过。OD-0 的数据是在 `lightSystem()` 下跑的，对 Gemma/Qwen 候选有效；LM Studio 对照没跑出来（见 OD-0 审核）。
