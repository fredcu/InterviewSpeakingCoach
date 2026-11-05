# FB-1 审核：评完不自动换题、回答记录新的在上

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/FB-1-completed.md`（外部执行端，第 1 轮）
- **结论：通过。** 改动在 2.4 节允许的路径内（`RootView`、`InterviewCoach` 的麦克风互斥属于 PR-1，另审）。
- **提交：** FB-1 和 PR-1 改了同一批文件，分不开；等 PR-1 返工通过后一起提交。

## 逐项核对

- 非严格模式评完进入 `.reviewed`，题目不变、不朗读；下一题由第一次回答算出，存在 `pendingNextQuestion`，题库只在算出时消耗一次。
- `.reviewed`：主按钮「下一题」/最后一题「完成面试」，「重答这一题」，「提前结束整场面试」。重答状态的 `.ready` 也有「下一题」/「完成面试」。
- 重答评完回到 `.reviewed`，`nextStep` 对重答原样返回存好的下一题；可以连续重答。
- 严格模式仍立即换题或结束。
- 识别为空回到 `.ready`、评分失败进 `.failed`、重试分析后照常进 `.reviewed`；`start`、`reset`、`endEarly` 清掉存好的下一题。
- RA-1 的暂存、「重答上一题 / 回到下一题」、`.finished` 下的重答按钮已删干净。
- 面试页和历史详情倒序；题号纯函数 `InterviewAnswerNumbering.prefixes` 两页共用，输出 `Q2 · 重答 1` 这样的格式。

## 复跑（审核方，与 PR-1 合并状态）

- macOS `xcodebuild test`：TEST SUCCEEDED，52 项，0 失败（xcresult 读出）。
- iOS `generic/platform=iOS` 构建成功。

## 小问题（不返工）

- `.reviewed` 时弱项汇总里的「练这道题」不可用，要先结束当前面试。符合 WK-1 规格（只在 `.idle` / `.finished` / `.failed` 可用）。
