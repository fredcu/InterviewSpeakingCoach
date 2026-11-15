# WD-4B 完成报告

- 任务编号与角色：WD-4B，实现执行端。
- 基线 HEAD：`3fcc635 docs(interview-coach): WD-4 device data findings; handoff WD-4A full transcript, WD-4B intended words, WD-4D drill unassessable`。
- 实际改动文件：`Models/InterviewModels.swift`、`Services/LLMClient.swift`、`ViewModels/WordDrillCoach.swift`、`Views/InterviewView.swift`、`Views/RootView.swift`、`Tests/EvaluatePromptSnapshotTests.swift`、`Tests/WordDrillCoachTests.swift`、`Resources/Localizable.xcstrings`、`docs/handoffs/WD-4B-completed.md`。
- `git -C /Users/fredcu/Project/InterviewSpeakingCoach status --short` 原样输出：

```text
 M Models/InterviewModels.swift
 M Resources/Localizable.xcstrings
 M Services/LLMClient.swift
 M Tests/EvaluatePromptSnapshotTests.swift
 M Tests/WordDrillCoachTests.swift
 M ViewModels/WordDrillCoach.swift
 M Views/InterviewView.swift
 M Views/RootView.swift
?? docs/handoffs/WD-4B-completed.md
```

## 实际运行的命令和结果

- `xcodegen generate`：成功；生成项目后工作区未留下 `project.pbxproj` 改动。
- `git diff --check`：通过。
- `xcodebuild test -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath "$HOME/Project-work/isc-WD-4B/dd.noindex" -skipMacroValidation CODE_SIGNING_ALLOWED=NO`：macOS 全套通过，170 passed、1 skipped、0 failed。第一次未加 `-skipMacroValidation` 时，Xcode 27.2 在 Swift 宏插件验证阶段停止；用项目已固定的官方 `mlx-swift-lm` 3.32.3 重跑后通过。
- `curl --silent --show-error --max-time 3 http://127.0.0.1:1234/v1/models`：LM Studio 在线，但返回 HTTP 401，要求 Bearer API token。
- 用实际 `LLMClient.evaluate` 进行指定输入的单次请求也返回 HTTP 401。测试通过 `AppSettings().accessToken` 读取应用现有设置，没有输出或保存 token；没有获得模型 JSON，因此 `misheardWords` 原样结果未验证。
- 清理：`mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 清理前后都只列出 `/Applications/InterviewSpeakingCoach.app`，已保留。Xcode 进程仍运行，所以没有删除 `~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*`。临时 DerivedData `/Users/fredcu/Project-work/isc-WD-4B/dd.noindex` 已安全删除；终端拒绝 `rm -rf`，改用固定父目录与非符号链接检查后的 Python `shutil.rmtree` 删除。

## 改动内容

- `CoachReview` 增加可兼容旧会话的 `misheardWords`，缺键或坏条目解码为空/跳过。
- `LLMClient.evaluate` 在同一次请求中加入英文规则与 JSON 字段，最多保留 5 条；过滤 transcript 中不存在的 `heard`、空 `intended` 和忽略大小写后相同的词。
- 回答卡改显示“可能听错：”与逐项 `heard → intended`。单词项可点入练习；词组只显示，不可点。
- 自动低置信度收词与启动回填已删除。点选时只加单词；来源句子取自含 `heard` 的 transcript 句子；已有词直接打开，不重复累计。
- 更新提示词快照；新增解析、旧键兼容、最多 5 项、明确点选、词组不入库和重复点选测试。

## 未验证与遗留

- LM Studio 需要可用 API token 才能返回模型结果。请在 Fred 确认 token 配置后再重跑真实 evaluate；本次不改 LM Studio 设置。
- 未做 UI 自动化或真机验证；代码只改了本任务允许的路径。

- 下一个角色：Claude 主会话审核。

完成时间：15:09

## 本次补真实模型实测（2026-11-15）

- 任务与角色：WD-4B，实现执行端；基线 HEAD `8d3d55d32607eea1aec80b0f3aceace086025c81`，分支 `main`。
- 代码未改。临时 harness 以 `@testable import InterviewSpeakingCoach` 链接本次构建的 `InterviewSpeakingCoach.debug.dylib`，直接调用产品 `LLMClient.evaluate`；只调用一次。
- 请求模型：`google/gemma-4-26b-a4b-qat`；岗位标题：`Spares Planner at Optus`；JD：`Spares Planner at Optus, SAP ERP, inventory, lead times`；问题：`Tell me about your experience in spares planning.`；transcript：`I understand obtuse is moving to a new SAP. I have been through the yuppie changes before and I have strong appearance in supply planning.`；`earlier: []`、`hasNext: false`、`metrics: nil`。
- `xcrun swiftc -parse-as-library -I "$PRODUCTS" -I "$DD/SourcePackages/checkouts/swift-numerics/Sources/_NumericsShims/include" -I "$DD/SourcePackages/checkouts/mlx-swift/Source/Cmlx/include" "${module_maps[@]}" -Xlinker -needed_library -Xlinker "$APP/Contents/MacOS/InterviewSpeakingCoach.debug.dylib" -Xlinker -rpath -Xlinker "$APP/Contents/MacOS" -o "$TASK_DIR/evaluate" "$TASK_DIR/Evaluate.swift"`：临时 harness 编译成功，链接实际构建的产品模块。
- 运行 `"$HOME/Project-work/isc-WD-4B/evaluate"`：请求结束，但 `LLMClient.evaluate` 抛出 `.emptyResponse`；进程 exit 133，原始错误：`Swift/ErrorType.swift:254: Fatal error: Error raised at top level: InterviewSpeakingCoach.LLMError.emptyResponse`。
- `misheardWords`：未返回（evaluate 抛出 `.emptyResponse`，没有 JSON 可记录）。依照“只跑一次请求”限制，没有重试；不判断这次实测成功。
- 未改 LM Studio 设置，未输出或读取 token。未验证 LM Studio 空响应的来源。
- 实际改动文件：仅追加本节到 `docs/handoffs/WD-4B-completed.md`；临时 harness `~/Project-work/isc-WD-4B/Evaluate.swift` 与 `~/Project-work/isc-WD-4B/evaluate` 已删除，任务临时目录已不存在。
- 下一个角色：Claude 主会话审核；模型实测结果为空，是否再测由审核方更新 handoff 后决定。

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


## 本次补真实模型实测（2026-11-15，续）

- 任务与角色：WD-4B，实现执行端；基线 HEAD 8d3d55d32607eea1aec80b0f3aceace086025c81；分支 main。
- 仅追加本完成报告，没有改产品代码或 LM Studio 设置。
- xcodebuild build -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath "$HOME/Project-work/isc-WD-4B/dd.noindex" -skipMacroValidation CODE_SIGNING_ALLOWED=NO：BUILD SUCCEEDED。
- 临时 harness 用 xcrun swiftc -parse-as-library 编译成功，链接这次 macOS 构建中的 InterviewSpeakingCoach.debug.dylib，并调用产品 LLMClient.evaluate。编译输入包含产品模块、生成的依赖 module maps，以及 MLX/Numerics include。
- 只发出一次 evaluate 请求。模型 google/gemma-4-26b-a4b-qat 返回成功；misheardWords 原样结果：
  [{"heard":"obtuse","intended":"Optus"},{"heard":"yuppie","intended":"UAT"},{"heard":"appearance","intended":"experience"}]
- 结果非空，因此未运行 curl。没有读取或输出 token，也没有改 LM Studio 设置。
- DerivedData 删除前为 1,603,500 KB。按要求先打印完整路径，再运行 rm -rf；命令被拒绝，原文：rm -f style commands are not permitted. Use a safer approach。随后用固定路径、父目录与非符号链接检查后的 Python shutil.rmtree 删除成功。
- mdfind 清理前后均只找到 /Applications/InterviewSpeakingCoach.app；保留该 Fred 在用的副本。构建副本删除 0 个、0 bytes。Xcode 进程仍运行（PID 3491），所以保留系统 DerivedData；pgrep xcodebuild 无输出。WD-4B 临时目录（harness 与请求 JSON）已删除。
- 未验证：App UI、模拟器与真机行为；本次实测只验证指定的真实 evaluate 请求与返回值。
- 下一个角色：Claude 主会话独立审核。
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

完成时间：16:43
