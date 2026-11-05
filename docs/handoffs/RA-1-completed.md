# RA-1 完成报告

- 任务编号与角色：RA-1，实现（外部执行端）
- 基线 HEAD：e927f3b（main，InterviewSpeakingCoach 工作区干净）

## 实际改动的文件
`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：
```
 M InterviewSpeakingCoach/Models/InterviewModels.swift
 M InterviewSpeakingCoach/Tests/SessionStoreAndQuestionBankTests.swift
 M InterviewSpeakingCoach/ViewModels/InterviewCoach.swift
 M InterviewSpeakingCoach/Views/HistoryView.swift
 M InterviewSpeakingCoach/Views/InterviewView.swift
```
（`xcodegen generate` 已运行；工程文件无 git 变化。新增测试加在已有测试文件里，没有新文件。）

## 代码位置
- 入口按钮：`Views/InterviewView.swift:186-193`（ready：重答上一题 / 回到下一题）、`:219-224`（finished：重答上一题）；显示条件 `ViewModels/InterviewCoach.swift:53` `canRetryPrevious`（非严格模式、有回答、ready，或正常结束的 finished）。
- 暂存与恢复：`InterviewCoach.swift:159` `retryPrevious`（暂存下一题 + bank 项，finished 时清 finishedAt，换回上一题，朗读）；`:175` `backToNext`（恢复下一题，或回到 finished 并恢复 finishedAt）；暂存状态 `stashedNext`、`lastAnsweredBankItem`，`start`/`reset`/`endEarly` 清除。
- 重答评完去向：纯函数 `InterviewCoach.swift:42` `nextStep`（复用 `selectNextQuestion`）；调用与分支 `:261` 起（`.stashed` / `.finish` / `.question`）；`hasNext` 取自暂存；重答存为新 `InterviewExchange`，`isRetry: true`（`:257`）；模型的 nextQuestion/isFollowUp 在重答时被忽略。
- 计数：`Models/InterviewModels.swift:13` `answeredQuestionCount`；用于 `processPendingAnswer`（isLast）、`InterviewView.swift:69,73`、`HistoryView.swift:23`。严格模式「已保存 N 段回答」未改。
- 复盘标注：`Views/InterviewView.swift:286`（标题 `Q2 · 重答. 题目`）；新字段 `Models/InterviewModels.swift:102` `isRetry: Bool?`。
- 失败重试：`phase=.failed` 时 `isRetrying` 保持，「重试分析这段录音」仍按重答处理。

## 实际运行的命令和结果
- `xcodegen generate`：成功。
- macOS `xcodebuild ... test`（derivedDataPath `~/Project-work/isc-RA-1/dd.noindex`）：Executed 32 tests, 0 failures，TEST SUCCEEDED（原 30 + 新增 2：`testNextStepAfterRetryAndNormalAnswers`、`testAnsweredQuestionCountExcludesRetriesAndIsRetryRoundTrips`，在 `Tests/SessionStoreAndQuestionBankTests.swift:146,159`）。
- iOS `xcodebuild ... -destination 'generic/platform=iOS' build`：BUILD SUCCEEDED（仅一条既有的 interface orientations 警告）。

## 清理
- 先打印并删除 `/Users/fredcu/Project-work/isc-RA-1/dd.noindex`。
- `mdfind` 之后只剩 `/Applications/InterviewSpeakingCoach.app`（所有者安装的副本，未删）。本次无其他构建副本，删除 0 个。`pgrep -x Xcode` 显示 Xcode 在运行（3491），故未动 `~/Library/Developer/Xcode/DerivedData/`。

## 未验证
- 没有运行 App，UI 流程（按钮显示、暂存/恢复、朗读、finished 往返）只靠代码阅读和编译，未实机/模拟器验证。
- 与 LM Studio 的真实评分往返未测。
- `InterviewCoach` 状态机本身（retryPrevious/backToNext）没有单测，只测了纯函数和模型。

## 遗留问题 / 取舍
- 上一题的 bank 项靠 `lastAnsweredBankItem` 记录，应用重启后不保留（会话内有效）。
- 重答时若在 ready 状态点「提前结束」，暂存丢弃，按提前结束处理，且结束后不显示「重答上一题」。
- 复盘中题号按条目位置编号（重答条目占一个序号）。

## 下一个角色
Claude 主会话审核。

完成时间：22:34
