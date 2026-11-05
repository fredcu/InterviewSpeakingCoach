# PB-1 执行交接：录音回放控制（暂停、停止、进度条）+ SA-A 遗留修正

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
- **开发文档：** `docs/dev/PB-1_Playback_Stop.md`
- **基线：** `main`（开工时 `git log --oneline -1` 记入完成报告）

## 1. 开工前

1. 读 `AGENTS.md`、开发文档、`docs/handoffs/SA-A-review.md`「遗留」。
2. 读开发文档第 3 节列出的全部文件和 `Tests/`。
3. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 无输出。

   任一不符就停下，报告实际输出。
4. 临时目录：`~/Project-work/isc-PB-1/`。

## 2. 实现

按开发文档 2.1 → 2.4 顺序，再补第 4 节测试。超出允许路径的改动先停下说明。

## 3. 验证（全部要跑，结果写进完成报告）

```
cd /Users/fredcu/Project/InterviewSpeakingCoach
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-PB-1/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-PB-1/dd.noindex build
```

- macOS 测试：写明测试数和失败数。
- iOS 只编译，不装真机。
- 在报告里逐条写出：每个停止时机（按钮停止、播完、切标签、返回上一页、进后台、开始录音、开始读题）和暂停、继续、拖动进度条分别由哪段代码负责（文件:行），以及进度更新定时器在哪里停掉。

## 4. 不做

- 不提交、不推送、不建分支、不 `git reset` / `git clean` / `git add -A`。
- 不装真机，不改 LM Studio，不碰兄弟项目，不动 SA-B 的实验目录。

## 5. 完成

1. 构建清理：按 `AGENTS.md`「构建产物」执行。先打印 `~/Project-work/isc-PB-1/dd.noindex` 的完整字面路径再删除；运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删除列出的所有构建副本（`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删），再跑一次，报告删了几个、共多大。
2. 写 `docs/handoffs/PB-1-completed.md`，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
3. 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
4. 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。
