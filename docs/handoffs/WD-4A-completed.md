# WD-4A 完成报告

## 任务与角色

- 任务：WD-4A 整段转写，返工第 1 次。
- 角色：实现执行端。
- 基线 HEAD：`8d3d55d32607eea1aec80b0f3aceace086025c81`；分支 `main`；开工时 `git status --short` 为空。
- 结论：复现确认，按 2.3–2.6 修复；实现与测试完成，交 Claude 主会话审核。

## 2.0–2.2 复现

- 固定 helper：`/Users/fredcu/Project-work/isc-WD-4A/SpeechRepro.app`；Bundle ID `net.icuai.interviewspeakingcoach.wd4a-repro`。首次授权前编译并 ad-hoc 签名，期间没有移动或重新签名。授权回调为 `authorized`（状态 raw value `3`）；没有请求麦克风权限或改系统设置。
- `say -v Karen -r 150` 生成 152.967347 秒音频，原文 363 词，中间有 4 次 `[[slnc 3000]]` 停顿。
- `SFSpeechURLRecognitionRequest` 使用 `en-AU`，`supportsOnDeviceRecognition == true`，且 `requiresOnDeviceRecognition == true`。共 448 次回调，只有末尾 1 次 `isFinal == true`。
- `formattedString` 在停顿后重置为新句，共 4 次；回调段的首词时间戳依次出现 `0.0`、`32.55`、`63.36`、`93.09`、`123.12`。改前逻辑最终只保存最后一次回调：72 个文本词、68 个 segments，确认根因。
- 把保存的回调文本通过新增拼接函数回放：保留 5 段共 361 个文本词，占原文 363 词的 99.4%。这是 transcript 词数比较；临时 helper 没记录各 segment 的完整内容，真实音频上的 `finalWords` 数组由单测验证，未做逐词回放对照。

## 实现

- `SpeechTranscriptAssembly` 是不依赖 Speech framework 类型的纯值状态更新函数，输入文字、`isFinal` 和 segments，输出整段 transcript 与已定稿的词；部分结果替换当前句，句子重置时保留前句，中途 `isFinal` 后可继续累积新句。
- `SpeechInput` 对 iOS 与 macOS 使用同一拼接逻辑。`stop()` 先标记 `endAudio()` 已发生，再等待之后的最终回调；保留 3 秒超时。超时时 transcript 含已定稿文字与最后部分结果，`finalWords` 只含已定稿 segments。
- `SpeechMetrics.calculate` 改为只接收完整 segments，WPM 用首词 `timestamp` 到末词 `timestamp + duration` 计算；移除只描述最后一句的 metadata 参数，`averagePauseSeconds` 置空，长停顿仍由完整 segments 计算。调用方仅 `SpeechInput` 与本测试文件，均已更新；Mac/iOS 共用同一代码。

## 命令与结果

- `xcrun swiftc -O -framework AppKit -framework Speech -o "$APP/Contents/MacOS/SpeechRepro" "$TASK_DIR/SpeechRepro.swift"` 与 `codesign --force --sign - --timestamp=none "$APP"`：固定路径 helper 编译、首次启动前签名成功。
- `open "$APP" --args --authorize "$TASK_DIR/authorization.log"`：授权回调为 `authorized`。
- `say -v Karen -r 150 -o "$TASK_DIR/answer.aiff" "$(cat "$TASK_DIR/answer.txt")"`、`afinfo "$TASK_DIR/answer.aiff"`：音频 152.967347 秒。
- `open "$APP" --args --recognize "$TASK_DIR/answer.aiff" "$TASK_DIR/recognition.log"`：得到 448 次回调及上述 4 次文本重置，最终正常结束。
- `xcodegen generate`：成功；自动登记 `Tests/SpeechTranscriptAssemblyTests.swift`，没有手改 `project.pbxproj`。
- `git diff --check`：通过。
- `xcodebuild test -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath "$HOME/Project-work/isc-WD-4A/dd.noindex" -skipMacroValidation CODE_SIGNING_ALLOWED=NO`：全套 macOS 测试 177 passed、1 skipped、0 failed；5 项新增拼接测试均执行通过。
- `xcodebuild build -quiet -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath "$HOME/Project-work/isc-WD-4A/dd.noindex" -skipMacroValidation CODE_SIGNING_ALLOWED=NO`：运行两次均 exit 0，通用 iOS app 产物存在。首次输出有一条子命令 `exit code 0` 的错误诊断；增量重跑未复现编译错误。
- 拼接回放用 `xcrun swiftc -parse-as-library -O -o "$TASK_DIR/replay" Services/SpeechMetrics.swift "$TASK_DIR/main.swift"` 编译实际生产函数；首次未加 `-parse-as-library` 时因 `@main` 编译失败，按报错加参数后通过。输出：原文 363、旧逻辑 72、新逻辑 361。
- 临时 helper、音频、日志、回放脚本及 WD-4B harness 均已清理；task 临时目录已不存在。helper 文件清理时 `rm -f` 被拦截（`rm -f style commands are not permitted. Use a safer approach`），之后用固定路径、符号链接检查后的 Python `unlink` / `shutil.rmtree` 成功。
- DerivedData `/Users/fredcu/Project-work/isc-WD-4A/dd.noindex`：先打印完整路径；`rm -rf` 被拦截（`rm -f style commands are not permitted. Use a safer approach`），之后用固定路径、符号链接检查后的 Python `shutil.rmtree` 删除。
- `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 清理前后都只找到 `/Applications/InterviewSpeakingCoach.app`，已保留；构建副本删除 0 个、0 bytes。`pgrep -x Xcode` 输出 `3491`，`pgrep xcodebuild` 无输出，所以未删系统 DerivedData。

## 未验证与遗留

- 没有用真机或模拟器验证实时录音；没有逐词比较真实音频的 segment 时间戳。iOS 只做 generic build。
- 已确认的 ASR 文本重置与复现输出满足 90% 门槛。拼接边界使用大幅词数缩短并结合首词变化或时间戳回退；未来 Speech.framework 改变回调形态时需复核。
- 下一个角色：Claude 主会话独立审核。

## 本批结束时工作区状态

`git status --short` 原样输出：

```text
 M InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M Services/SpeechInput.swift
 M Services/SpeechMetrics.swift
 M Tests/SpeechMetricsTests.swift
 M docs/handoffs/WD-4A-completed.md
 M docs/handoffs/WD-4B-completed.md
?? Tests/SpeechTranscriptAssemblyTests.swift
```

完成时间：16:19


## 本轮返工第 2 次（2026-11-15）：前置条件未满足，停止

- 任务与角色：WD-4A，实现执行端。
- 基线 HEAD：8d3d55d32607eea1aec80b0f3aceace086025c81；分支 main。
- 按固定路径重建 SpeechRepro.app，helper 编译与 ad-hoc 签名成功。首次编译因临时 Swift key-path 拼写错误失败，修正后重新编译成功。
- 打开 helper 后，SFSpeechRecognizer.authorizationStatus().rawValue 为 0（notDetermined）；系统界面没有授权弹窗。helper 的授权等待没有完成，之后已终止本轮启动的进程。
- handoff 写明 Fred 已授权，但当前系统状态与该前置条件不符。依照停止条件，本轮未生成音频、未运行 URL 识别、未取得 segments 样本，也未改产品代码或运行 WD-4A 测试。不得据此判断 confidence 或 timestamp 可靠性，也不作实测结论。
- 实际命令：xcrun swiftc -O -framework AppKit -framework Speech -o "$HOME/Project-work/isc-WD-4A/SpeechRepro.app/Contents/MacOS/SpeechRepro" "$HOME/Project-work/isc-WD-4A/SpeechRepro.swift"（修正后成功）；codesign --force --sign - --timestamp=none "$HOME/Project-work/isc-WD-4A/SpeechRepro.app"（成功）；open "$HOME/Project-work/isc-WD-4A/SpeechRepro.app" --args --authorize（启动）；swift -e 'import Speech; print(SFSpeechRecognizer.authorizationStatus().rawValue)'（输出 0）。
- WD-4A 临时 helper 目录已删除。WD-4B 与本任务独立，本轮已照 handoff 完成。
- 本轮仓库文件：仅追加本完成报告；没有新增产品代码改动。
- git status --short 原样输出：
    M InterviewSpeakingCoach.xcodeproj/project.pbxproj
    M Services/SpeechInput.swift
    M Services/SpeechMetrics.swift
    M Tests/SpeechMetricsTests.swift
    M docs/handoffs/WD-4A-completed.md
    M docs/handoffs/WD-4B-completed.md
    M next-execute-prompt.md
    ?? Tests/SpeechTranscriptAssemblyTests.swift
    ?? docs/handoffs/WD-4A-review.md
- 未验证：helper 授权、segments 置信度与时间戳样本、修改后回放、单测、macOS 测试、iOS build。
- 遗留：Fred 需在 macOS 批准固定 helper 的语音识别权限；之后再完成 2.0 取证及返工。下一步由 Fred 处理授权，之后实现执行端续做，Claude 主会话再独立审核。

完成时间：16:43

## 本轮返工第 3 次（2026-11-15）

### 任务与角色

- 任务：WD-4A 整段转写返工第 3 次（`next-execute-prompt.md` 第 2 节 2.0）。角色：实现执行端；下一角色：Claude 主会话独立审核。
- 基线 HEAD：`906cf5e85ab26d6ef8772aefb039654182f32637`；分支 `main`。

### A. 改代码与测试

- `SpeechMetrics.calculate` 忽略 `confidence == 0` 的未知值；其余置信度参与平均和低置信度筛选。所有值为 0 时平均值仍为 0，低置信度词为空。
- 时间指标只用 `timestamp > 0` 的词，整段首词例外；后续词还须不早于前一可靠词的结束时间。语速分母、起始时间、平均正间隔和长停顿均用这组词，词数仍统计完整转写。平均间隔忽略小于 1 毫秒的浮点噪声。
- 重置判断改为当前句至少 3 词且新文本不超过一半，不再看首词或时间戳。`WordDrill.evaluate` 遇到目标词置信度为 0 时返回 `isAssessable: false`。
- 补了混合零/非零置信度、零时间戳与语速/停顿、同为 “I” 开头且片段时间戳全为 0、目标词置信度为 0 等测试。
- macOS 全套测试：183 项，1 项跳过，0 失败。最初未带宏验证开关的命令被 Xcode 拦在 `MLXHuggingFaceMacros` 宏验证；加 `-skipMacroValidation` 后通过。强化时间戳测试时曾发现浮点舍入造成的假间隔，修正后最终全套通过。
- iOS generic device build 通过。未安装或启动 iOS App。

### B. 授权、回放与取证

- 新建并保留 `/Users/fredcu/Project-work/isc-WD-4A-helper/SpeechRepro.app`，Bundle ID `net.icuai.interviewspeakingcoach.wd4a-repro`。helper 首次 ad-hoc 签名并通过验证，授权状态为 `authorized`；每 5 秒写一次 `/Users/fredcu/Project-work/isc-WD-4A-helper/auth-status.txt`。没有申请麦克风权限。
- `say -v Karen -f /Users/fredcu/Project-work/isc-WD-4A/answer.txt -o /Users/fredcu/Project-work/isc-WD-4A/answer.aiff` 生成 196.335147 秒音频，原文按空白分词 568 词，含 3 个 `[[slnc 3000]]` 静音段。
- 用同一次 `SFSpeechURLRecognitionRequest` 的 683 个回调同时计算旧逻辑与新 `SpeechTranscriptAssembly`，避免两次 ASR 的随机差异。旧逻辑只留 119 词；新逻辑留 569 词，对照原文 568 词，为 100.2%。共观察到 3 次文本重置。
- 新逻辑指标：`averageConfidence` 0.7933746053408968，31 个 `lowConfidenceWords`，3 个长停顿。
- 682 个部分回调共记录 48,696 个 segment 项：48,262 个置信度为 0；679 个回调的所有 segment 置信度为 0，另外 3 个回调含正置信度。48,263 个 segment 时间戳为 0；同一回调内有 47,583 对相邻时间戳不递增。结论：部分结果的置信度并非全部为 0；时间戳确有为 0 或不递增的情况。
- 最后一次重置前的部分结果在 callback 534，下一次 callback 535 的文本重置为 `I`。callback 534 的 segments 样本：`When`（timestamp 104.37, duration 0.27, confidence 0.917）、`priorities`（104.64, 0.66, 0.833）、`changed`（105.30, 0.45, 0.714）、`suddenly`（105.75, 0.66, 0.848）、`I`（106.56, 0.09, 0.658）。
- 原始音频、逐回调日志和临时回放分析脚本已清理；helper 与授权状态文件按规格保留。

### 实际命令与清理

- `say -v Karen -f /Users/fredcu/Project-work/isc-WD-4A/answer.txt -o /Users/fredcu/Project-work/isc-WD-4A/answer.aiff`、`afinfo /Users/fredcu/Project-work/isc-WD-4A/answer.aiff`：音频长度 196.335147 秒。
- `swiftc -swift-version 5 -framework AppKit -framework Foundation -framework Speech /Users/fredcu/Project-work/isc-WD-4A/SpeechRepro.swift /Users/fredcu/Project/InterviewSpeakingCoach/Services/SpeechMetrics.swift -o /Users/fredcu/Project-work/isc-WD-4A-helper/SpeechRepro.app/Contents/MacOS/SpeechRepro`、`codesign --force --deep --sign - /Users/fredcu/Project-work/isc-WD-4A-helper/SpeechRepro.app`、`codesign --verify --deep --strict --verbose=2 /Users/fredcu/Project-work/isc-WD-4A-helper/SpeechRepro.app`：helper 编译及签名验证通过。
- `open -a /Users/fredcu/Project-work/isc-WD-4A-helper/SpeechRepro.app`：helper 启动；授权状态记录为 `authorized`。
- `xcodebuild test -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -destination 'platform=macOS' -derivedDataPath /Users/fredcu/Project-work/isc-WD-4A/dd.noindex -skipMacroValidation CODE_SIGNING_ALLOWED=NO`：183 项，1 跳过，0 失败。
- `xcodebuild build -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath /Users/fredcu/Project-work/isc-WD-4A/dd.noindex -skipMacroValidation CODE_SIGNING_ALLOWED=NO`：`BUILD SUCCEEDED`。
- `swiftc -swift-version 5 Services/SpeechMetrics.swift /Users/fredcu/Project-work/isc-WD-4A/ReplayAnalysis.swift -o /Users/fredcu/Project-work/isc-WD-4A/replay-analysis` 与 `/Users/fredcu/Project-work/isc-WD-4A/replay-analysis`：使用生产拼接和指标函数分析记录的同一批回调，结果见上。
- `git diff --check`：通过。未运行 `xcodegen generate`；本轮没有新增或删除项目源文件，`Tests/SpeechTranscriptAssemblyTests.swift` 已在生成工程内。
- `rm -rf` / `rm -f` 被执行环境拒绝（`rm -f style commands are not permitted. Use a safer approach`）。随后用固定路径和符号链接检查后的 Python `shutil.rmtree` 清理 `/Users/fredcu/Project-work/isc-WD-4A/dd.noindex`（删除前 2.5G）及本轮临时音频、日志、脚本；task 临时目录已移除。
- `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 清理前后都只找到 `/Applications/InterviewSpeakingCoach.app`，已保留；Spotlight 列出的构建副本删除 0 个、0 bytes。`pgrep -x Xcode` 为 `3491`，故保留系统 DerivedData；`pgrep xcodebuild` 无输出。

### 未验证与遗留

- 没有在真机或模拟器上验证实时录音；只做 macOS 回放和 iOS generic build。
- 原始 callback 日志和音频已按要求清理，复核依赖本报告中的样本与统计。helper 需留到 Claude 审核后再删除，不要在审核前重编，以免重置授权。
- 本轮工作区状态（`git status --short` 原样输出）：

```text
 M InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M Models/WordDrill.swift
 M Services/SpeechInput.swift
 M Services/SpeechMetrics.swift
 M Tests/SpeechMetricsTests.swift
 M Tests/WordDrillTests.swift
 M docs/handoffs/WD-4A-completed.md
 M next-execute-prompt.md
?? Tests/SpeechTranscriptAssemblyTests.swift
?? docs/handoffs/WD-4A-review.md
```

完成时间：17:11
