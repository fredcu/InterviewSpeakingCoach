# RA-1 审核：重答上一题

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/RA-1-completed.md`（Sonnet 子进程，Fred 授权，第 1 轮）
- **结论：通过。** 改动只在 2.4 节允许的路径内，行为符合 2.2 节。

## 逐项核对

- 入口：`canRetryPrevious` 只在非严格、有回答、`.ready` 或正常结束的 `.finished` 时为真；重答中显示「回到下一题」。
- 暂存：`retryPrevious` 存下一题的文字和题库项（`.finished` 进来时存 `finishedAt`），题库不重复消耗；`backToNext` 原样恢复。
- 上一题来自题库时恢复它的 `QuestionBankItem`（`lastAnsweredBankItem`），示范照常显示；模型示范按题目缓存复用。
- 评完去向：纯函数 `nextStep` 复用 `selectNextQuestion`；重答时 `hasNext` 取决于有无暂存，忽略模型的下一题。
- 失败路径：识别为空或评分失败时 `isRetrying`、暂存都保留，「重试分析这段录音」仍按重答处理；`start`、`reset`、`endEarly` 清掉暂存。
- 计数：`answeredQuestionCount` 不含重答，用于 `isFinal`、进度和历史；复盘标「· 重答」。旧 JSON（无 `isRetry`）可解码。

## 复跑（审核方）

- macOS `xcodebuild test`：TEST SUCCEEDED，32 项，0 失败（xcresult 读出）。
- macOS、iOS Release 构建成功，已装到 `/Applications` 和 Fred's iPhone。

## 未验证

- 状态机（`retryPrevious` / `backToNext`）没有单测，靠读代码；UI 流程和真实评分往返由 Fred 试用确认。
