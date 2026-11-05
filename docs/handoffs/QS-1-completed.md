# QS-1 完成报告

- 任务编号与角色：QS-1，实现（Sonnet 子进程）
- 基线 HEAD：633057f

## 实际改动的文件
- `ViewModels/InterviewCoach.swift`
- `Views/InterviewView.swift`
- `Views/QuestionPickerView.swift`（新增）
- `Tests/SessionStoreAndQuestionBankTests.swift`
- `InterviewSpeakingCoach.xcodeproj/project.pbxproj`（`xcodegen generate` 生成）

## 代码位置
- 入口：`Views/InterviewView.swift:245` `pickButton`（仅非严格模式且题库非空），`.idle` 在 :187，`.finished` 在 :237；sheet 在 :44，题库在 `onAppear` 和 phase 变化时重新读取。
- 选题 sheet：`Views/QuestionPickerView.swift`（点行切换勾选、行尾 checkmark、取消/全选全不选/开始，未选时「开始」禁用；本地 `@State`，按题库顺序而非点击顺序传出）。
- 选题模式出题：`ViewModels/InterviewCoach.swift:53-59` `nextStep(... isPickedMode:)` 取 `bankQuestions.first`，忽略 `nextQuestion`/`isFollowUp`；最后一题后为 nil（`isLastQuestion`）；重答仍走 `isRetry` 分支返回已存的 `pendingNextQuestion`。调用处 :308。首题与剩余题：`start` :117-128（按所选顺序，不 shuffle）。
- `targetQuestions`：`InterviewCoach.swift:141`，仅本场 session 用所选题数，`AppSettings.targetQuestions` 不变。
- 选题标记 `isPickedMode`：:31 声明，`start` :117 设置，`reset` :391 清除；普通开始（`selectedQuestions == nil`）会把它置 false。
- 单测：`Tests/SessionStoreAndQuestionBankTests.swift` `testPickedModeFollowsBankOrderIgnoresFollowUpAndKeepsNextOnRetry`（按序、不追问、末题后空、题库耗尽为空、重答不改已存下一题）。

## 实际运行的命令和结果
- `xcodegen generate`：成功。
- macOS `xcodebuild ... test`：`Executed 57 tests, with 0 failures`，`TEST SUCCEEDED`（原 56 + 新增 1）。
- iOS `xcodebuild ... -destination 'generic/platform=iOS' build`：`BUILD SUCCEEDED`。
- 以上均用 `-derivedDataPath ~/Project-work/isc-QS-1/dd.noindex`；已删除 `/Users/fredcu/Project-work/isc-QS-1/dd.noindex`。
- `mdfind`：仅列出 `/Applications/InterviewSpeakingCoach.app`（Fred 的安装，未删）。Xcode 正在运行（`pgrep -x Xcode` 有输出），未动 `~/Library/Developer/Xcode/DerivedData`。

## 未验证的部分
- 未在模拟器或真机上手动点过 UI（规格不允许）；sheet 交互、按钮显示条件只经编译和单测间接验证。
- `start` 与 `processPendingAnswer` 的整体流程无自动化测试，只测了 `nextStep` 纯函数。

## 遗留问题
- `.finished` 阶段点「从题库选题」时，先 `reset()` 再 `start`。
- 工作区另有 PH-1 的未跟踪文件，不属于本任务。

## 下一个角色
Claude 主会话审核。

完成时间：01:02
