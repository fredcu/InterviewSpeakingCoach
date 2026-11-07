# WD-3 审核

- 任务：WD-3 单词训练试用问题修复
- 角色：审核方（Claude 主会话）
- 基线 HEAD：`5838f57`
- 结论：**通过**（无需返工）

## 逐条对照规格

| 规格 | 结果 |
|---|---|
| 3.1-1 `WordCard` 宽松解码（`ipa` 必填；`syllables` 数组/字符串；`stressIndex` 整数/数字字符串，缺省 0；`tip` 缺省空；`pitfall` 可选；`examples` 数组/单字符串，缺省空；编码格式不变） | 符合。`Models/PracticeWord.swift` 自定义 `init(from:)`；编码仍走合成的 `encode`，字段类型不变，测试验证 `syllables` 仍编码为数组。`WordCard.validated` 未改。 |
| 3.1-2 提示词加格式句 | 符合，原文一致；提示词测试已更新。 |
| 3.1-3 `malformedResponse`/`emptyResponse` 重试一次 | 符合。`LLMClient.wordCard(word:request:)` 抽成可测的静态函数；第二次仍失败则原样抛出，其他错误不重试，都有测试。 |
| 3.1-4 新测试 | 符合。含日志里真实 `health` 响应（带围栏、`syllables` 为字符串）、数组/数字字符串/缺 `pitfall`、四种分隔符、缺 `ipa` 失败、重试次数。 |
| 3.2-1 新回答自动收词 | 符合。`RootView` 监听 `coach.session?.exchanges.last?.id`，有 `metrics` 才调 `addInterviewWords(from:)`，不跳页不弹提示。已核对 `InterviewCoach.processPendingAnswer`：`exchange` 创建时就带 `metrics`，之后 id 不变，不会漏；`finishInterview` 只改 `finishedAt`，不会重复触发。 |
| 3.2-2 回填一次 | 符合。键 `wordDrillBackfillDone`；范围用 `WeakPointRange.last30Days`，按 `session.startedAt >= since`，和弱项汇总一致；写入无错误才置标记；删除后的词第三次启动不回来（有测试）。 |
| 3.2-3 手动入口不变 | 符合。 |
| 3.2-4 测试用临时目录 | 符合。`WordDrillCoach.init` 新增 `sessionRoot`/`defaults`/`now` 注入，默认值保持生产行为；测试用独立 `UserDefaults` 套件并在 `cleanup` 清掉。 |
| 允许改动范围 | 符合：只动了列出的 7 个文件加报告；`PracticeWordList`、`DrillRules` 未动。 |
| 新增界面文字 | 无。 |

## 我自己跑的验证

- `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-WD-3-review/dd.noindex test`：**95 项通过，0 失败**（与执行端一致）。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' ... build`：`BUILD SUCCEEDED`。
- `git diff --check`：无问题。
- 看了执行端的模拟器截图：单词列表出现 `replenishment`、`stock`，各「1 次识别不清」，「开始训练」显示 2。
- 执行端报告里模拟器恢复步骤（备份、`cmp`、移除新写入的偏好键）描述完整；该模拟器未新建、未 erase。

## 非阻塞意见（不返工）

1. `pitfall` 用 `decodeIfPresent(String.self)`：模型若把它返回成数组或数字，整张词卡仍会解析失败。和这次根因同类，但没有日志证据，后面遇到再改成 `try?`。
2. `RootView` 的 `onChange` 接线没有自动化测试；收词规则本身有测试，接线由模拟器截图间接覆盖。没有用真实模型跑一条新回答做端到端收词，报告已如实写明。
3. `LLMClient.wordCard` 末尾的 `throw LLMError.malformedResponse` 实际走不到，只为满足编译。

## 构建产物

- 执行端：`mdfind` 只列出 `/Applications/InterviewSpeakingCoach.app`（保留）。
- 审核方：构建目录 `/Users/fredcu/Project-work/isc-WD-3-review/dd.noindex`，结束时已删除（见下方报告）。

## 下一个角色

无待办任务。Fred 试用后若再有问题，另立任务写进 `next-execute-prompt.md`。
