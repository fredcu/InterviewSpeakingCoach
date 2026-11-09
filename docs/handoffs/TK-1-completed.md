# TK-1 完成报告

- **任务**：TK-1 单词和发音这三类轻量请求不再带 JD 和简历
- **角色**：外部执行端（实现）；审核为 Claude 主会话
- **基线 HEAD**：`f3f85a0 docs(interview-coach): OD-1 rules, models not bundled and MLX only`
- **分支**：`main`

## 实际改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 的输出（含 PV-1 的改动，按交接文档 1.1，前一个任务未提交时出现前序文件是预期的；本文件写在这次输出之后，所以不在列表里）：

```
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Services/AppSettings.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Views/SettingsView.swift
 M InterviewSpeakingCoach/docs/ARCHITECTURE.md
?? InterviewSpeakingCoach/Services/UsageLog.swift
?? InterviewSpeakingCoach/Tests/ProviderTests.swift
?? InterviewSpeakingCoach/docs/handoffs/PV-1-completed.md
```

本任务自身只改了两处：

- `Services/LLMClient.swift`：新增 `PromptLibrary.lightSystem()`（固定英文一句，不含职位/JD/简历）；`wordCard`、`pronunciationFeedback`、`wordDrillFeedback` 的 system 改为 `lightSystem()`。`firstQuestion`、`modelAnswer`、`evaluate` 仍用 `PromptLibrary.system(job:)`；各任务 user 提示和解析未动。
- `Tests/ProviderTests.swift`：追加 3 条测试。
- `docs/handoffs/TK-1-completed.md`：本文件。

`lightSystem()` 全文：

```
You are a concise English pronunciation and vocabulary coach for a Mandarin-speaking learner who is preparing for job interviews in Australia.
```

## system 消息字符数（9000 字符 JD + 9000 字符简历）

用脚本从 `Services/LLMClient.swift` 取出 `PromptLibrary.system(job:)` 的字符串模板，把 `jobTitle` 换成 `Country Replenishment Leader`、JD 与简历各填 9000 字符后计算（Swift 多行字符串按 8 空格去缩进）：

| 项目 | 字符数 |
|---|---|
| 改前 `system(job:)`（9000 + 9000） | 18610 |
| 改后 `lightSystem()` | 142 |
| 每个轻量请求少付的输入字符 | 18468 |

三个轻量任务共用同一段 `lightSystem()`，所以三者的「改后」数值相同。

## 实际运行的命令和结果

1. 开工检查：`git log --oneline -1` → `f3f85a0`；`git branch --show-current` → `main`；`git status --short InterviewSpeakingCoach` 只有 PV-1 的文件，无其他路径。
2. `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-TK-1/dd.noindex test`
   → `** TEST SUCCEEDED **`，`Executed 108 tests, with 0 failures`（PV-1 的 105 条 + TK-1 新增 3 条）。
3. `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-TK-1/dd.noindex build`
   → `** BUILD SUCCEEDED **`。

新增测试（`Tests/ProviderTests.swift`）：

- `testLightTasksUseLightSystemWithoutJobContext`：三个轻量任务的 system 等于 `PromptLibrary.lightSystem()`，且不含 JD/简历标记串 `JOB-DESCRIPTION-MARKER-1234` / `RESUME-NOTES-MARKER-5678`。
- `testHeavyTasksKeepJobContext`：`firstQuestion`、`modelAnswer`、`evaluate` 的 system 含这两个标记串。
- `testEvaluateSystemPromptIsByteIdenticalAcrossCalls`：同一配置连续两次 `evaluate`，system 按 UTF-8 字节逐字节相同。

第一次跑这 3 条时失败：桩把带引号的 JSON 直接拼进 `content`，报 `DecodingError.dataCorrupted ... Unexpected character '"'`。改成用 `JSONSerialization` 生成桩响应后重跑，108 条全过。

## 未验证的部分

- 没有对真实模型（LM Studio / OpenAI）跑过这三个任务，实际省下的 token 数未测量；字符数只是输入规模的下界估计。
- 没有验证「去掉 JD/简历后，轻量任务的输出质量不变」——按规格这是设计意图，质量对比留给 OD-0 的自动检查。

## 遗留问题

- `lightSystem()` 是英文固定句；若以后发现单词卡需要更具体的风格约束，再单独立项调整（会影响 OD-0 的基线，需重跑）。

## 下一个角色

Claude 主会话审核 `docs/handoffs/TK-1-review.md`。

## 构建清理

- 删除（先打印后删除）：`/Users/fredcu/Project-work/isc-TK-1/dd.noindex`（357 MB）。
- `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 之后只剩 `/Applications/InterviewSpeakingCoach.app`（Fred 在用，未删）。
- `~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-gapxmkpigihosjgxsdfixdgrlazx` 未删：`pgrep -x Xcode` 有输出（Xcode 正在运行）。
