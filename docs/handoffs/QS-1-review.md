# QS-1 审核：非严格模式自选题库题目

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/QS-1-completed.md`（Sonnet 子进程，Fred 授权，第 1 轮）
- **结论：通过。** 改动只在 3.4 节允许的路径内，没有碰 PH-1 的文件。

## 逐项核对

- 入口：`.idle` 和 `.finished` 各有「从题库选题」，只在非严格模式且题库非空时显示；题库在页面出现和阶段变化时重读，设置页改了题库回来能看到。
- sheet：点行勾选，「全选 / 全不选」，没选时「开始」禁用；选中项按题库顺序传出，不按点击顺序。
- 选题模式：第一题为所选第一题，其余按顺序；`nextStep(isPickedMode:)` 忽略模型的追问和下一题；本场 `targetQuestions` = 所选题数，最后一题评完为「完成面试」；重答仍返回存好的下一题。`AppSettings.targetQuestions` 不变。
- 普通开始、WK-1「练这道题」不受影响；`start` 普通开始和 `reset` 清掉选题模式。

## 复跑（审核方）

- macOS `xcodebuild test`：TEST SUCCEEDED，57 项，0 失败（xcresult 读出）。
- macOS、iOS Release 构建成功，已装到 `/Applications` 和 Fred's iPhone。

## 未验证

- sheet 交互和整场流程没有自动化 UI 测试，由 Fred 在设备上试用。
