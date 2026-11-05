# SA-A 执行交接：自由回答的流利度、清晰度和语法细化

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
- **开发文档：** `docs/dev/SA-A_Speech_Metrics.md`
- **基线：** `main`，HEAD `5529ede` 之后的文档提交（开工时 `git log --oneline -1` 记入完成报告）

## 1. 开工前

1. 读 `AGENTS.md`、`docs/SPEECH_ASSESSMENT_PLAN.md`、开发文档。
2. 读开发文档第 2 节列出的全部源文件和 `Tests/`。
3. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 无输出（本项目没有未提交改动）。

   任一不符就停下，报告实际输出，不要自行修正。
4. 临时目录：`~/Project-work/isc-SA-A/`。

## 2. 实现

按开发文档第 3 节顺序做（3.1 → 3.5）。超出开发文档第 2 节允许路径的改动，先停下在完成报告里说明理由，不要直接改。

## 3. 验证（全部要跑，结果写进完成报告）

```
cd /Users/fredcu/Project/InterviewSpeakingCoach
xcodegen generate
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-SA-A/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-SA-A/dd.noindex build
```

- macOS 测试：写明执行了多少个测试、失败几个。
- iOS 只做编译，不装任何设备、不装模拟器。
- **真实模型请求**：对 `http://127.0.0.1:1234/v1/chat/completions`（模型 `google/gemma-4-26b-a4b-qat`）用新的评估提示词发一次请求。文字稿用：

  `so yesterday we has a supplier who was late many times, I talk to them and the stock become more better`

  配一组假指标（例如开口延迟 2.4 秒、一个 2.1 秒长停顿、`supplier` 置信度 0.31）。把请求脚本放在临时目录，报告里贴出返回的 JSON 原文，并说明：能否被新的 `CoachReview` 解码；`grammarIssues` 每条 `quote` 是否都是文字稿原文。

  LM Studio 没开或模型没加载时，不要改 LM Studio 设置，在报告里写"未验证"及原因。

## 4. 不做

- 不提交、不推送、不建分支、不 `git reset` / `git clean` / `git add -A`。
- 不安装真机，不改 LM Studio，不碰兄弟项目。

## 5. 完成

1. 构建清理：按 `AGENTS.md`「构建产物」执行。先打印 `~/Project-work/isc-SA-A/dd.noindex` 的完整字面路径再 `rm -rf`；运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删除列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删），再跑一次 `mdfind`，报告删了几个、共多大。请求脚本等其他临时文件可以留在 `~/Project-work/isc-SA-A/`。
2. 写 `docs/handoffs/SA-A-completed.md`，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
3. 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
4. 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。
