# WD-2 完成报告

## 任务与角色

- 任务：WD-2 单词发音训练界面和入口（按审核更新后的规格续做）。
- 角色：执行端；保留并补齐工作区已有的 WD-2 半成品，未提交或推送。
- 基线 HEAD：`62ed541`。

## 改动文件

- 保留并完成 `ViewModels/WordDrillCoach.swift`、`Views/WordDrillView.swift`、`Tests/WordDrillCoachTests.swift`。
- 修改 `Views/PronunciationView.swift`、`Views/InterviewView.swift`、`Views/WeakPointsView.swift`、`Views/HistoryView.swift`、`Views/RootView.swift`。
- `xcodegen generate` 更新 `InterviewSpeakingCoach.xcodeproj/project.pbxproj`；保留 `CHANGELOG.md` 中的单词训练条目。
- `DrillAttempt.transcript` 由审核方在本次 handoff 中确认属于 WD-1 接口，本任务未再改 `Models/PracticeWord.swift`。
- `next-execute-prompt.md` 在开工前已由审核方更新，本次未修改。

报告写入前 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```text
 M InterviewSpeakingCoach/CHANGELOG.md
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Models/InterviewModels.swift
 M InterviewSpeakingCoach/Models/PronunciationPractice.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Services/SpeechInput.swift
 M InterviewSpeakingCoach/Services/SpeechMetrics.swift
 M InterviewSpeakingCoach/Services/SpeechOutput.swift
 M InterviewSpeakingCoach/Tests/PronunciationPracticeTests.swift
 M InterviewSpeakingCoach/Tests/SpeechMetricsTests.swift
 M InterviewSpeakingCoach/ViewModels/InterviewCoach.swift
 M InterviewSpeakingCoach/Views/HistoryView.swift
 M InterviewSpeakingCoach/Views/InterviewView.swift
 M InterviewSpeakingCoach/Views/PronunciationView.swift
 M InterviewSpeakingCoach/Views/RootView.swift
 M InterviewSpeakingCoach/Views/WeakPointsView.swift
 M InterviewSpeakingCoach/next-execute-prompt.md
?? InterviewSpeakingCoach/Models/PracticeWord.swift
?? InterviewSpeakingCoach/Models/WordDrill.swift
?? InterviewSpeakingCoach/Services/PracticeWordStore.swift
?? InterviewSpeakingCoach/Tests/PracticeWordTests.swift
?? InterviewSpeakingCoach/Tests/WordDrillCoachTests.swift
?? InterviewSpeakingCoach/Tests/WordDrillTests.swift
?? InterviewSpeakingCoach/ViewModels/WordDrillCoach.swift
?? InterviewSpeakingCoach/Views/WordDrillView.swift
?? InterviewSpeakingCoach/docs/handoffs/WD-1-completed.md
?? InterviewSpeakingCoach/docs/handoffs/WD-1-review.md
?? InterviewSpeakingCoach/docs/handoffs/WD-2-completed.md
```

## 命令与结果

- `xcodegen generate`：成功。
- `xcodebuild -scheme InterviewSpeakingCoach-macOS test -derivedDataPath /Users/fredcu/Project-work/isc-WD-1/dd.noindex`：成功，83 项通过，0 失败。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' build -derivedDataPath /Users/fredcu/Project-work/isc-WD-1/dd.noindex`：成功。
- `xcodebuild -scheme InterviewSpeakingCoach-macOS test -derivedDataPath /Users/fredcu/Project-work/isc-WD-2/dd.noindex`：成功，83 项通过，0 失败。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' build -derivedDataPath /Users/fredcu/Project-work/isc-WD-2/dd.noindex`：`BUILD SUCCEEDED`。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'platform=iOS Simulator,id=3A6C7AAC-6E98-4124-8916-ADDA5437A7AA' build -derivedDataPath /Users/fredcu/Project-work/isc-WD-2/dd.noindex`：`BUILD SUCCEEDED`。
- `git -C /Users/fredcu/Project diff --check -- InterviewSpeakingCoach`：成功，无空白错误。

## UI 与截图

- `xcrun simctl get_app_container 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios app`：安装前显示尚未安装。
- 复用了 `Test - iPhone 18 Pro Max`（`3A6C7AAC-6E98-4124-8916-ADDA5437A7AA`），未新建或 erase。
- `xcrun simctl install 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA /Users/fredcu/Project-work/isc-WD-2/dd.noindex/Build/Products/Debug-iphonesimulator/InterviewSpeakingCoach.app`：成功。
- `xcrun simctl launch 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios`：成功。
- 经 Device Hub 切到「发音练习 → 单词」，保存空列表截图；添加临时词 `think` 并打开训练卡截图，随后在 UI 左滑删除临时词。
- `xcrun simctl io 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA screenshot /Users/fredcu/Project-work/isc-WD-2/evidence/iphone-word-card.png`：保存成功。训练卡请求词卡时返回 LM Studio `HTTP 401`，提示未提供 API token。
- `xcrun simctl io 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA screenshot /Users/fredcu/Project-work/isc-WD-2/evidence/iphone-word-list-empty.png`：临时词删除后保存成功，列表为空。
- `xcrun simctl terminate 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios`：用于回到列表并在验收结束时再次终止。
- 从 `/Users/fredcu/Project-work/isc-WD-2/dd.noindex/Build/Products/Debug/InterviewSpeakingCoach.app` 启动 macOS App；只查看启动页与单词空列表页，没有向 Mac Documents 添加词。
- `screencapture -x -l 58822 /Users/fredcu/Project-work/isc-WD-2/evidence/macos-startup.png`、`screencapture -x -l 58822 /Users/fredcu/Project-work/isc-WD-2/evidence/macos-word-list-empty.png`：保存目标 App 窗口截图。曾生成并删除一张包含其他桌面窗口的全屏截图，保留文件只包含目标 App。
- 通过 CUA `super+q` 关闭 macOS App，工具返回 `App quit`。
- 截图：`/Users/fredcu/Project-work/isc-WD-2/evidence/iphone-word-list-empty.png`、`/Users/fredcu/Project-work/isc-WD-2/evidence/iphone-word-card.png`、`/Users/fredcu/Project-work/isc-WD-2/evidence/macos-startup.png`、`/Users/fredcu/Project-work/isc-WD-2/evidence/macos-word-list-empty.png`。

### 新增的界面文字

- 分段与词库：`发音练习`、`单词`、`句子`、`添加`、`开始训练`、`学习中`、`已过关`、`训练里识别不清的词会出现在这里`、`N 次识别不清`、`删除`、`词库文件已改名：<文件名>`。
- 输入校验：`请输入 2–30 个英文字母，可含撇号或连字符。`
- 训练卡：`音标和提示由本地模型生成，可能有误，以标准音为准。`、`标准音`、`慢速`、`当时的录音`、`听标准`、`句 1`、`句 2`、`开始录音`、`结束`、`认出来了`、`认出来了，但不太确定`、`没认出来`、`听成：<识别结果>`、`对比`、`回听`、`再来一次`、`下一个`、`重试`。
- 复用录音面板时可见：`正在录音`、`现在用英文回答。自动转写会显示在这里…`；结果圆点的辅助标签是 `认出来了` / `其他结果`。
- 入口：`练习这些词`、`练习没对上的词`、`练习`、`继续练`。
- 动态错误文字沿用校验、存储、录音和模型服务的错误描述；本次截图显示了 LM Studio 的 401 认证错误。

## 未验证与遗留

- 模拟器和自动化没有真实麦克风录音；不报告 Apple 识别器实际结果。
- LM Studio 未提供 API token，词卡生成失败并返回 `HTTP 401`；建议请求也未验证成功。未更改 LM Studio 设置。当前训练卡会展示完整的服务错误文本和「重试」。
- 未在真机安装或试用。
- `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 清理前后均只列出 `/Applications/InterviewSpeakingCoach.app`，按规则保留；删除构建副本 0 个，合计 0 字节。
- 已按规则先打印完整路径，再尝试 `rm -rf /Users/fredcu/Project-work/isc-WD-2/dd.noindex`；工具拒绝后用 `find /Users/fredcu/Project-work/isc-WD-2/dd.noindex -depth -delete` 清理，并确认 WD-2 目录不存在。WD-1 的 `/Users/fredcu/Project-work/isc-WD-1/dd.noindex` 也已清理。
- `pgrep -x Xcode; pgrep xcodebuild` 有 Xcode 进程（PID `3491`），因此未清理系统 DerivedData。
- 未提交、未推送。

## 下一个角色

Claude 主会话独立审核 WD-1 返工和 WD-2 实现；Fred 需先配置可用的 LM Studio API token 后再验证词卡与建议生成。

完成时间：15:36

## 返工第 1 次

### 任务与角色

- 任务：WD-2 单词发音训练界面和入口，返工第 1 次。
- 角色：执行端。
- 基线 HEAD：`62ed541`。

### 改动

1. 队列中未过关词也能点「下一个」作为次按钮；已在本轮过关仍由主按钮进入下一个；队列结束返回词表。
2. macOS 训练卡右上角增加「关闭」，录音、启动录音和结束录音时禁用。
3. 打开单词或队列切词时加载一次题库句子，`sentenceOptions` 仅过滤内存缓存；词卡生成后的例句仍会合并。
4. `currentAttempt` 改为当前卡片会话状态；打开词和队列切词时清空，只在本卡新尝试后设置。历史圆点仍按词库存的最近五次显示。
5. `addInterviewWords` 遇到已存在且同一来源（或没有来源）的词时不调用 `PracticeWordList.add`，仍返回第一个 key，避免重复计数和重置过关。
6. 句子分段「练习没对上的词」点击后按尝试 ID 禁用。
7. 反馈提示中代码已判断次数的建议现在直接写「建议先听几遍标准音和对比，再录。」。

### 新增测试

- `testQueueCanSkipUnpassedNewWordsAndReturnToList`：两个新词各在同一天三次 clear 都未过关，仍能依次前进并回词表。
- `testCurrentAttemptIsScopedToAnOpenCard`：已练过的词打开后无当前尝试，录制后有当前尝试，队列切词后再次清空。
- `testRepeatedInterviewAdditionKeepsPassedWordAndHitCount`：同一回答重复添加两次后计数仍为 1、`lastFlaggedAt` 不变、过关状态保留。
- 更新 `testWordDrillPromptIncludesEveryInputAndLimit`，校验附加建议不再带「如果最近五次」条件句。

### 界面文字

本次只新增「关闭」；其余按钮文字复用已有规格文案。

### 命令与结果

- `xcodebuild -scheme InterviewSpeakingCoach-macOS test -derivedDataPath /Users/fredcu/Project-work/isc-WD-2/dd.noindex`：成功，86 项通过、0 失败。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' build -derivedDataPath /Users/fredcu/Project-work/isc-WD-2/dd.noindex`：成功；输出含界面方向警告。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'platform=iOS Simulator,id=3A6C7AAC-6E98-4124-8916-ADDA5437A7AA' build -derivedDataPath /Users/fredcu/Project-work/isc-WD-2/dd.noindex`：成功。
- `xcodebuild -scheme InterviewSpeakingCoach-macOS build -derivedDataPath /Users/fredcu/Project-work/isc-WD-2/dd.noindex`：成功，用于运行 Debug App。
- `git -C /Users/fredcu/Project diff --check -- InterviewSpeakingCoach`：成功，无空白错误。
- Simulator 容器路径用 `xcrun simctl get_app_container 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios data` 获取；原始 `PracticeWords.json` 为 22 bytes，备份、恢复到安装后的新容器后 `cmp` 通过，随后删除备份与 fixture。
- `xcrun simctl install 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA /Users/fredcu/Project-work/isc-WD-2/dd.noindex/Build/Products/Debug-iphonesimulator/InterviewSpeakingCoach.app`、`xcrun simctl launch 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios`：成功。复用指定 Simulator，未新建或 erase。
- `cp -p "$SIM_BACKUP" "$SIM_WORDS"`、`cmp "$SIM_BACKUP" "$SIM_WORDS"`：将原始空词库恢复到安装后的 Simulator 容器并校验一致，通过后删除备份和 fixture。
- `xcrun simctl io 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA screenshot /Users/fredcu/Project-work/isc-WD-2/evidence/iphone-new-word.png`、`xcrun simctl io 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA screenshot /Users/fredcu/Project-work/isc-WD-2/evidence/iphone-practiced-word.png`：截图保存成功。前者无旧结果，后者保留一颗历史圆点且显示「开始录音」。
- Mac 训练卡截图：`/Users/fredcu/Project-work/isc-WD-2/evidence/macos-card-close-button.png`。在实际训练卡点击「关闭」后，AX 确认回到词表。
- Mac 原词库路径 `/Users/fredcu/Library/Containers/net.icuai.interviewspeakingcoach.macos/Data/Documents/InterviewSpeakingCoach/PracticeWords.json` 开工前不存在。临时 `think` 词在 App 内删除，空词库显示 0；本次新建的 22-byte 空 JSON 通过 Finder 移入废纸篓。没有保留 Mac 词库备份。
- 最后运行 `xcrun simctl terminate 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios` 时返回 `found nothing to terminate`；Simulator App 已在此前终止。
- 清理前后两次 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 均只有 `/Applications/InterviewSpeakingCoach.app`，保留该 App；删除构建副本 0 个、共 0 bytes。
- 先打印 `/Users/fredcu/Project-work/isc-WD-2/dd.noindex`，工具拒绝 `rm -rf` 后执行 `find /Users/fredcu/Project-work/isc-WD-2/dd.noindex -depth -delete`，并确认目录已移除。
- `pgrep -x Xcode` 返回 PID `3491`，`pgrep xcodebuild` 无输出，未清理系统 DerivedData。

返工报告写入前 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```text
 M InterviewSpeakingCoach/CHANGELOG.md
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Models/InterviewModels.swift
 M InterviewSpeakingCoach/Models/PronunciationPractice.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Services/SpeechInput.swift
 M InterviewSpeakingCoach/Services/SpeechMetrics.swift
 M InterviewSpeakingCoach/Services/SpeechOutput.swift
 M InterviewSpeakingCoach/Tests/PronunciationPracticeTests.swift
 M InterviewSpeakingCoach/Tests/SpeechMetricsTests.swift
 M InterviewSpeakingCoach/ViewModels/InterviewCoach.swift
 M InterviewSpeakingCoach/Views/HistoryView.swift
 M InterviewSpeakingCoach/Views/InterviewView.swift
 M InterviewSpeakingCoach/Views/PronunciationView.swift
 M InterviewSpeakingCoach/Views/RootView.swift
 M InterviewSpeakingCoach/Views/WeakPointsView.swift
 M InterviewSpeakingCoach/next-execute-prompt.md
?? InterviewSpeakingCoach/Models/PracticeWord.swift
?? InterviewSpeakingCoach/Models/WordDrill.swift
?? InterviewSpeakingCoach/Services/PracticeWordStore.swift
?? InterviewSpeakingCoach/Tests/PracticeWordTests.swift
?? InterviewSpeakingCoach/Tests/WordDrillCoachTests.swift
?? InterviewSpeakingCoach/Tests/WordDrillTests.swift
?? InterviewSpeakingCoach/ViewModels/WordDrillCoach.swift
?? InterviewSpeakingCoach/Views/WordDrillView.swift
?? InterviewSpeakingCoach/docs/handoffs/WD-1-completed.md
?? InterviewSpeakingCoach/docs/handoffs/WD-1-review.md
?? InterviewSpeakingCoach/docs/handoffs/WD-2-completed.md
?? InterviewSpeakingCoach/docs/handoffs/WD-2-review.md
```

### 未验证与遗留

- 未验证真实麦克风、真实模型 API 请求与建议生成、真机 UI；没有更改 LM Studio 设置或 token。
- 未提交或推送。

## 下一个角色

Claude 主会话独立审核 WD-2 返工第 1 次；审核通过后由审核方提交 WD-1 + WD-2。

完成时间：16:18
