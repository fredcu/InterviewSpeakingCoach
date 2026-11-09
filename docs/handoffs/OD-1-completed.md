# OD-1 完成报告（返工第 1 次）

- **任务**：OD-1「本机」模型服务 — 返工第 1 次（R1–R4）
- **角色**：实现端（Fred 派发的外部执行端）
- **基线 HEAD**：`3e62a04 docs(interview-coach): OD-1 review — rework 1 (think-tag regex, shared idle timer, delete failure, background during load); commit Package.resolved`（`main`）
- **审核**：Claude 主会话（未自签通过），见 `docs/handoffs/OD-1-review.md`
- 本文件覆盖上一轮的报告；上一轮已核对通过的部分没有改动，这里只写本轮。

## 1. 本轮改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出（文件集合与上一轮相同）：

```
 M InterviewSpeakingCoach/App/InterviewSpeakingCoachApp.swift
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Resources/Localizable.xcstrings
 M InterviewSpeakingCoach/Services/AppSettings.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Tests/LocalizationTests.swift
 M InterviewSpeakingCoach/Views/SettingsView.swift
 M InterviewSpeakingCoach/docs/ARCHITECTURE.md
 M InterviewSpeakingCoach/project.yml
?? InterviewSpeakingCoach/Services/OnDeviceCatalog.swift
?? InterviewSpeakingCoach/Services/OnDeviceEngine.swift
?? InterviewSpeakingCoach/Services/OnDeviceLog.swift
?? InterviewSpeakingCoach/Services/OnDeviceStore.swift
?? InterviewSpeakingCoach/Support/iOS.entitlements
?? InterviewSpeakingCoach/Tests/OnDeviceTests.swift
?? InterviewSpeakingCoach/ViewModels/OnDeviceModels.swift
?? InterviewSpeakingCoach/docs/handoffs/OD-1-completed.md
```

**本轮实际修改的只有 4 个文件**：`Services/OnDeviceEngine.swift`、`Services/OnDeviceLog.swift`、`ViewModels/OnDeviceModels.swift`、`Tests/OnDeviceTests.swift`。

其它文件本轮未碰：`project.yml`、`Views/SettingsView.swift`、`Services/LLMClient.swift`、`Services/AppSettings.swift`、`App/InterviewSpeakingCoachApp.swift`、`Resources/Localizable.xcstrings`、`docs/ARCHITECTURE.md`、`Support/iOS.entitlements`、`Services/OnDeviceCatalog.swift`，以及 `Services/OnDeviceStore.swift` 的下载/校验/删除实现。`next-execute-prompt.md` 未改（`git status` 对它无输出）。

## 2. R1：think 段去不掉（必须修）

### 原因（用字节确认过，和审核一致）

上一轮的模式是 `"think[\\s\\S]*?</think>"` —— 开标签丢了 `<`；测试又照着同一个错写法造输入，所以两边一起错、测试是绿的。

### 改法（`Services/OnDeviceEngine.swift` 的 `OnDeviceThinkStripper.strip`）

1. 完整块：`let pattern = "<think[\\s\\S]*?</think>"`（开标签 `<think`）。
2. 新增「只有开标签、没有闭标签（被输出上限截断）」的处理：`if let unclosed = cleaned.range(of: "<think")` → 从开标签删到结尾，`hadThinkTags = true`（后面的内容是推理，不是答案）。
3. `hadThinkTags` 只要出现过标签就为真，日志里能看出哪些模型输出了思考段。

### 测试（`testThinkTagsAreStrippedAndReported`，三种输入 + 一个纯文本对照）

| 输入 | 期望 `text` | 期望 `hadThinkTags` |
|---|---|---|
| `<thinkreasoning</think>{"a":1}` | `{"a":1}` | true |
| `pre\n<think\na\nb\n</think>\n{"a":1}`（多行） | `pre\n\n{"a":1}` | true |
| `answer<thinknever closed`（只有开标签） | `answer` | true |
| `  just text  ` | `just text` | false |

### 验证：文件里确实是 `<`、`t`、`h`、`i`、`n`、`k`、`>`

```
$ grep -n 'let pattern' Services/OnDeviceEngine.swift | od -c
0000000    6   9   :                                   l   e   t       p
0000020    a   t   t   e   r   n       =       "   <   t   h   i   n   k
0000040    [   \\   s   \\   S   ]   *   ?   <   /   t   h   i   n
0000060    k   >   "  \n
```

```
$ grep -n 'range(of:' Services/OnDeviceEngine.swift | od -c
0000000    7   7   :                                   i   f       l   e
0000020    t       u   n   c   l   o   s   e   d       =       c   l   e
0000040    a   n   e   d   .   r   a   n   g   e   (   o   f   :       "
0000060    <   t   h   i   n   k   "   )       {  \n
```

```
$ grep -n 'OnDeviceThinkStripper.strip' Tests/OnDeviceTests.swift | od -c   （截取）
0000060    .   s   t   r   i   p   (   "   <   t   h   i   n   k   r   e
0000100    a   s   o   n   i   n   g   <   /   t   h   i   n   k   >   {
0000120    \   "   a   \   "   :   1   }   "   )
```

计数（这个环境的 shell 载荷会把字面 `<` 吃掉，所以用 `printf` 生成那个字符再 grep，等效于 `grep -c '<think'`）：

```
$ grep -c "$(printf '\074')think" Services/OnDeviceEngine.swift
2
$ grep -c "$(printf '\074')think" Tests/OnDeviceTests.swift
3
$ python3 -c "print(open('Services/OnDeviceEngine.swift').read().count(chr(60)+'think'), ...)"
engine open-tags: 2 close-tags: 1
```

（开标签 2 处 = 正则 1 处 + 截断检查 1 处；测试 3 处 = 三个输入。）


## 3. R2：屏幕常亮的开关互相打架

### 改法

新增 `@MainActor enum OnDeviceScreenAwake`（放在 `Services/OnDeviceEngine.swift`，因为下载和生成两侧都要用，而 §2.2 没有给新文件）：

```swift
static func begin() { holders += 1; apply() }
static func end()   { holders = max(0, holders - 1); apply() }
static var activeCount: Int { holders }        // 给测试读
private static func apply() {
    #if os(iOS)
    UIApplication.shared.isIdleTimerDisabled = holders > 0
    #endif
}
```

调用点：

- **下载**：`OnDeviceModels.download()` → `OnDeviceScreenAwake.begin()`；`endDownload()` → `OnDeviceScreenAwake.end()`。成功和失败都走 `endDownload()`，所以 begin/end 一定配对。
- **生成**：`OnDeviceEngine.generate()` 在 `await acquire()` 之后 `await OnDeviceScreenAwake.begin()`，在**成功出口**和 **catch 出口**各 `await OnDeviceScreenAwake.end()`。
- 删掉了原先两处直接写 `UIApplication.shared.isIdleTimerDisabled` 的私有 `setIdleTimer`（`OnDeviceEngine` 和 `OnDeviceModels` 各一处），`OnDeviceModels` 也不再需要 `import UIKit`。

于是「一边下载下一个模型、一边用当前模型练习」时，生成结束只把计数从 2 减到 1，屏幕仍然常亮；反过来也一样。

### 验证

`testScreenAwakeCounterSurvivesOneSideFinishing`（只测计数器，不碰 `UIApplication`）：

- 记下 baseline → `begin()`（下载）→ `begin()`（生成）→ `end()`（生成结束）→ 断言计数 = `baseline + 1`（下载还在）。
- 再 `end()`（下载结束）→ 断言 = `baseline`。
- 再 `end()` 一次 → 断言 = `max(0, baseline - 1)`（不会变负），然后 `begin()` 把计数还原给后续用例。

## 4. R3：删除失败被吞掉

### 改法

- `OnDeviceLog.delete` 增加 `error` 字段：成功写 `null`，失败写原因（`bytes` 失败时为 `null`）。
- `OnDeviceModels.delete` 不再用 `try?`：
  - **成功**：从 `downloadedIDs` 移除、清该行错误、清空选中（若被删的是选中项）、`delete` 事件记实际 `bytes`。
  - **失败**：**保留**在「已下载」组、`errors[model.id]` 写错误（行下面那行红色小字，`OnDeviceModelsView` 的行本来就渲染 `onDevice.error(for:)`，两组都渲染，所以界面不用改）、`delete` 事件写 `bytes: null` + `error`。
- 这样下次启动 `.complete` 还在时，模型仍然出现在「已下载」，而且失败原因已经写进日志，不会再出现「界面说没了、文件还在、日志也看不出为什么」。

### 验证

`testFailedDeleteKeepsTheModelAndReportsTheError`，用**真的删不掉**的目录（不用桩）：把 `Models/` 的权限改成 `0o500`，于是 `FileManager.removeItem` 返回「没有权限」。

断言：

1. 该行仍在 `downloadedIDs`（不会从「已下载」消失）；
2. 选中项没被清空；
3. 目录和 `.complete` 还在；
4. 日志里 `delete` 事件 `bytes` 是 `null`、`error` 等于界面上显示的那条错误；
5. `defer` 恢复 `0o755` 并删临时目录。

记录一次踩坑：这个用例第一条版本把日志文件放在被改成只读的 `Models/` 里，日志写不进去导致 `delete` 事件断言失败（`rework-test1.log`）；日志改到独立临时目录后通过（`rework-test2.log`）。


## 5. R4：加载期间进入后台没有处理

### 改法

- `handleBackground()`：`if busy { interruptedByBackground = true }`。`busy` 覆盖「正在加载」和「正在生成」两种情况（两者都从 `acquire()` 拿锁），所以加载中切后台也会被标记；正在进行的那次生成照旧 `cancel()`，随后释放 `runner`。
- `acquire()`：在**从空闲拿到执行权**的分支里清标记（`busy = true; interruptedByBackground = false`）。按要求不在加载之后清。
- `generate()`：`load` 返回后立刻检查标记——被设置就 `runner = nil`（丢弃刚加载的权重）并 `throw OnDeviceEngineError.interruptedByBackground`，**不会开始生成**；`catch` 里照旧把 `outcome` 记成 `cancelled`、`error` 记 `null`，并把错误原样抛给调用方（`LLMClient` 透传，Fred 看到「端侧生成被中断：应用进入后台」）。
- 为了能在测试里卡住「加载」，加了最小注入点（只在测试用，生产不传）：
  - `protocol OnDeviceModelRunner: Sendable`（`generate(system:user:maxTokens:)`），`MLXRunner` 是生产实现；
  - `OnDeviceEngine.init(store:logURL:loader:)`，`loader` 默认为 `nil`，`nil` 时才走 `MLXRunner.load`；
  - `var isWorking: Bool { busy }` 让测试能等到「引擎已经开工」。

### 验证

`testBackgroundDuringLoadStopsBeforeGenerating`：

1. 临时目录里放一个只有 `.complete` 的模型目录（桩 loader 不读文件，只是省掉 `isDownloaded` 检查）；
2. 桩 loader 在 `OnDeviceGate.wait()` 上阻塞，放行后返回 `OnDeviceStubRunner`（记录 `generate` 调用次数）；
3. 起 `Task` 跑 `engine.generate(...)`，轮询 `isWorking` 等到引擎开工；
4. 调 `await engine.handleBackground()`，再 `gate.open()`；
5. 断言：抛出的错误包含「端侧生成被中断」；`runner.calls == 0`（没有在后台提交 GPU 工作）；日志里 `generate` 事件 `outcome` 为 `cancelled`；`isModelLoaded == false`（刚加载的权重已经释放）。

## 6. 实际运行的命令和结果

| # | 命令 | 结果 |
|---|---|---|
| 1 | `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex test`（第一次） | `TEST FAILED`：只有 `testFailedDeleteKeepsTheModelAndReportsTheError` 的两条断言失败（日志写进了只读目录，见 §4 末尾） |
| 2 | 同一条命令（修好日志路径后） | `** TEST SUCCEEDED **`；`Executed 145 tests, with 1 test skipped and 0 failures (0 unexpected)`；`OnDeviceTests` 23 个用例全 `passed`；跳过的是门控的 `OnDeviceSmokeTests` |
| 3 | `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex build` | `** BUILD SUCCEEDED **`（正常签名） |
| 4 | `cd tools/ondevice-eval && xcodegen generate && xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex build` | `** BUILD SUCCEEDED **`（`LLMClient.swift` / `AppSettings.swift` 本轮没动，仍能编译） |

按返工要求：**没有重跑 Mac 端到端冒烟，没有下载模型**。

本轮新增/改写的用例：

| 用例 | 覆盖 |
|---|---|
| `testThinkTagsAreStrippedAndReported`（改写） | R1：完整块、多行、只有开标签、纯文本 |
| `testScreenAwakeCounterSurvivesOneSideFinishing`（新） | R2：一侧结束不影响另一侧，计数不减到负 |
| `testFailedDeleteKeepsTheModelAndReportsTheError`（新） | R3：删除失败保留行 + 错误行 + 日志 `bytes: null` / `error` |
| `testBackgroundDuringLoadStopsBeforeGenerating`（新） | R4：加载中切后台 → 不生成、抛中断、日志 `cancelled`、权重释放 |

## 7. 未验证的部分

- **R1 没有真实模型的 think 样本**：三种输入都是构造的。上一轮 Qwen3.5 2B 两次输出的 `hadThinkTags` 都是 `false`，真机上跑 Qwen3.5 4B / Ternary Bonsai 时才可能碰到真的思考段。本轮按要求没下模型。
- **iOS 上「下载 + 生成同时进行」的常亮行为、加载中切后台**：只有单元测试和 macOS 上的验证，没在真机上看过（计数器本身与平台无关，`UIApplication.shared.isIdleTimerDisabled` 那一句只在 iOS 编译路径里）。
- **R3 只覆盖了权限错误**：`chmod 0o500` 造的失败是 `EACCES`；磁盘满、文件被占用等其他失败原因没造。
- 上一轮的未验证项仍然有效（iPhone 上的下载/加载/内存/首 token/被系统终止的真实样本、设置界面在 iPhone 上的观感、其余 12 个候选能否被 3.32.3 加载）。

## 8. 遗留问题

1. 上一轮的遗留仍然有效，重点仍是：LuLu 会在重新构建后第一次联网弹窗（不点就 60 s 超时）；单个大文件没有断点续传；`OnDeviceModels.delete` 是 fire-and-forget。
2. **R3 的错误行没有手动清除入口**：删除失败的红字只在下次删除成功时清空。规格没写「点一下清除」，本轮没加。
3. **排队中的请求也会被后台事件取消**：`acquire()` 只在从空闲拿锁时清标记，如果一个请求在排队时应用进入后台，它拿到锁后标记仍为真、会一并被取消。这是有意选择（后台不该起新工作），但规格没写，记录在此。
4. `OnDeviceEngine` 的 `loader` 注入点只为测试存在（默认 `nil`），生产路径完全不变；如果审核方不喜欢这个 seam，可以改成只读 `internal` 属性，但测试就没法卡住加载。

## 9. 构建产物清理

- `du -sh /Users/fredcu/Project-work/isc-OD-1/dd.noindex` → `2.6G`，`rm -rf` 该字面路径，已删除。
- `~/Project-work/isc-OD-1/` 清理后剩 `12M`：本轮与上一轮的构建/测试日志（`rework-test1.log`、`rework-test2.log`、`rework-build-ios.log`、`rework-build-eval.log`、`rework-eval-xcodegen.log`、`build-*.log`、`test-*.log`、`smoke*.log`、`smoke4-lines.txt`）、`sizes.py`、`sizes.json`。日志保留给审核方对照，可随时删。
- `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`：
  - 删除前：`/Applications/InterviewSpeakingCoach.app`（Fred 在用，按规则不删）。
  - 删除后：同一条。**本轮删除的构建副本：0 个**（全部写在 `~/Project-work/isc-OD-1/`，已删）。
- `~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-gapxmkpigihosjgxsdfixdgrlazx` 仍**没删**：`pgrep -x Xcode` 有输出（PID 3491），规则要求两个 pgrep 都无输出才删。
- 额外清掉测试留下的临时目录：App 沙盒容器 `Data/tmp` 下的 `ondevice-*`（26 个，共约 100K 级），删除前逐个打印，之后该目录只剩系统自己的内容。

## 10. 下一个角色

**Claude 主会话复核**：重点看 R1 的字节验证与三种输入、R2 的 begin/end 配对（尤其是 `endDownload()` 的所有路径）、R3 的失败分支是否真的保留行、R4 的标记清零位置与 `loader` 注入点。

完成时间：00:40
