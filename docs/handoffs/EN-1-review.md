# EN-1 审核

- **结论**：通过（首次提交，无返工）
- **审核方**：Claude 主会话

## 核对

- 4.3 逐条对过当前代码：
  1. `wordCardPrompt`：`tip` ≤ 15 词、`pitfall` ≤ 10 词，英文；"for a Mandarin-speaking learner" 保留；其余规则逐字未动。
  2. `wordDrillFeedbackPrompt`：标签和要求全部英文，含义与原中文一一对应（3 句、引用英文词、hedged wording、一条马上能做的事、三个按钮、不打分、不评口音、识别器没听懂不等于发音错）。missed ≥ 3 时那句提示也翻了。
  3. `pronunciationFeedbackPrompt`：同样一一对应，「秒」→ `s`。
  4. `evaluate` 的 `notes` 说明与规格给的英文一致。
  5. `tip` 截断 80 → 160；`pitfall` 不截断。
  6. 占位词都改成英文。
  7. `lightSystem()`、`system(job:)` 未动。
  8. 旧缓存词卡未迁移。
- 测试：新增 3 条（三段提示除按钮名外不含汉字；`evaluate` user 消息不含汉字；`tip` 150 保留、170 截到 160）。
- 审核方复跑 `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-EN-1-review/dd.noindex test` → `** TEST SUCCEEDED **`，119 条 0 失败。注意：这次跑的是工作区当前状态，已经包含 L10N-1 和 OD-3 的改动（执行端三个任务连着做完了），所以 119 条也覆盖了它们的测试。

## 小问题（不阻塞）

- 英文提示里按钮名仍套着中文书名号「」（如 `the「Listen」button`）。不含汉字，测试能过，但英文里不自然，模型可能照抄这对括号。下次动提示词时换成英文引号。

## 提交

EN-1 和 L10N-1 改的是同一批文件（`Services/LLMClient.swift`、`Models/PracticeWord.swift`、测试），工作区里没法只提交 EN-1 的那部分。代码等 L10N-1 审核后一起提交；本次只提交审核文档和 `next-execute-prompt.md`。
