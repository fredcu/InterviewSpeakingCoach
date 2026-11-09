# OD-1 审核

- **审核方：** Claude 主会话
- **对象：** `docs/handoffs/OD-1-completed.md`，产品代码未提交改动
- **结论：** **需返工**（返工第 1 次，执行端：外部执行端）。整体完成度高，接线、下载校验、日志、界面都按规格做了，iOS 正式签名也带上了 `increased-memory-limit`。但有 1 处会让真机数据失真的 bug（R1）和 1 处会让真机下载中断的 bug（R2），装机前必须修。其余 2 条是小修。

## 核对通过的部分

- **接线**：`ModelProvider.onDevice`、`OnDeviceHook`、`LLMClient.completeOnDevice` 不发网络请求、不写 `UsageLog`，失败不回退；`LLMClient.swift` / `AppSettings.swift` 没有引用新文件类型、没有 `import MLX`，评测工程能编译。
- **目录**：13 项与 `Candidates.swift` 一致，`downloadBytes` 来自 HF API（报告 §2 列出）。
- **下载**：只取 `https://huggingface.co`，临时文件 → 大小 + sha256 → 移入目录，最后写 `.complete`；同一时间一个；存储门槛 ×1.1；`isExcludedFromBackup`。
- **状态归属**：`OnDeviceModels` 在 App 入口创建一次，经 `environmentObject` 下发，切页签不中断下载。
- **界面**：「模型服务」三项、带环形进度的「本机模型」导航行、「已下载 / 可下载」两组、左滑删除和确认、蜂窝确认、红色错误行，文字与规格一致，英文都补了。
- **日志**：字段齐全，不记 system 提示原文，`ondevice-inflight.json` → `terminated` 的恢复有测试。冒烟日志原文看过。
- **§5 的自主决定**：
  - 1（进度条算已校验字节 + 当前文件已收到字节）：**同意**，单个 1.7 GB 文件只算已校验字节的话，进度会一直停在 0。
  - 2、3、4、6、7、9：同意。
  - 8（`LLMError` 原样透传）：同意。
- `Package.resolved`：**提交**，审核方处理，执行端不用管。
- `Support/iOS.entitlements` 只有一项，`codesign` 原文确认签进去了。

## 必须修

- **R1. think 段去不掉。** `OnDeviceThinkStripper` 的正则写成了 `" thinking[\s\S]*?</think>"`（空格加 `thinking`），应该是 `<think>[\s\S]*?</think>`。真实输出里的 `<think>…</think>` 不会被匹配：think 段会原样交给解析，`hadThinkTags` 永远是 false，日志就漏了「哪些模型输出了思考段」这个要审的数据。`testThinkTagsAreStrippedAndReported` 照着错的写法写了输入，所以测试是绿的。
  - 修法：开标签用 `<think>`；只有开标签、没有闭标签（被输出上限截断）时，从 `<think>` 删到结尾，`hadThinkTags` 为真。
  - 测试用真正的 `<think>reasoning</think>{"a":1}`、多行、以及只有开标签三种输入。
  - **注意：** 你的环境可能把 `<think>` 显示或改写成别的字符。改完用 `grep -c '<think>' Services/OnDeviceEngine.swift Tests/OnDeviceTests.swift` 和 `grep -n 'think' Services/OnDeviceEngine.swift | od -c | head` 确认文件里确实是 `<`、`t`、`h`、`i`、`n`、`k`、`>`，并把输出贴进报告。
- **R2. 屏幕常亮的开关互相打架。** `OnDeviceEngine.setIdleTimer` 和 `OnDeviceModels.setIdleTimer` 各自直接写 `UIApplication.shared.isIdleTimerDisabled`。Fred 一边下载下一个模型、一边用当前模型练习时，一次生成结束就把常亮关掉，屏幕自动锁定，App 挂起，下载失败。反过来也一样。
  - 修法：一个共用的 `@MainActor` 计数器（开始 +1、结束 −1，大于 0 时常亮），下载和生成都只通过它开关。
  - 测试：下载进行中、生成开始又结束之后，常亮仍然开着；两者都结束后关闭。测试只测计数器本身，不碰 `UIApplication`。

## 小修（同一轮做）

- **R3. 删除失败被吞掉。** `OnDeviceModels.delete` 用 `try? store.delete`，删失败时界面照样把这一行移出「已下载」，日志也写 `bytes: 0`，但文件还在。下次启动 `.complete` 还在，模型又会出现，占着空间却看不出原因。
  - 修法：删失败时保留在「已下载」，行下面显示红色错误，`delete` 事件加 `error` 字段。
  - 测试：用一个删不掉的目录（例如桩 store 抛错）断言上面三点。
- **R4. 加载期间进入后台没有处理。** `handleBackground` 只在 `currentGeneration != nil` 时设中断标记。如果 App 在**加载模型时**进入后台（第一次用、大模型要十几秒），`await load` 返回后会继续开始生成，也就是在后台提交 GPU 工作。
  - 修法：只要引擎正忙（加载或生成），`handleBackground` 都设标记；加载返回后检查标记，被设置就抛 `interruptedByBackground`，不开始生成。标记在 `acquire` 时清零，不要在加载之后清零。
  - 测试：用桩加载器（`load` 里等一个信号）断言加载中进入后台 → 不调用生成、抛中断错误、写 `cancelled`。如果现有结构注入不了桩加载器，就加一个最小的注入点（只在测试用）。

## 返工后验收

- `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex test` 全部通过（含 R1–R4 的新测试）。
- iOS 正式签名构建仍成功：`xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex build`。
- 评测工程仍能编译（同上一轮命令）。
- **不用**重跑 Mac 端到端冒烟、不下载模型。
- 报告覆盖 `docs/handoffs/OD-1-completed.md`，开头写「返工第 1 次」，逐条写 R1–R4 改了什么、怎么验证（R1 附 `grep` / `od` 原文）。
- 构建清理按 1.3。

## 审核方实际运行

（见文末）
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1-review/dd.noindex test` → `Executed 142 tests, with 1 test skipped and 0 failures`，`** TEST SUCCEEDED **`（跳过的是门控的 `OnDeviceSmokeTests`）。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-OD-1-review/dd.noindex build` → `** BUILD SUCCEEDED **`；`codesign -d --entitlements -` 对产物显示 `com.apple.developer.kernel.increased-memory-limit` = `true`。
- 评测工程 `xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1-review/dd-eval.noindex build` → `** BUILD SUCCEEDED **`。
- R1 的确认：`grep -n 'let pattern' Services/OnDeviceEngine.swift | od -c` 显示模式是 ` thinking[\\s\\S]*?</think>`，没有 `<think>`；`Tests/OnDeviceTests.swift:680` 的输入同样是 ` thinkingreasoning</think>`。
- 读了 `OnDeviceEngine.swift` 全文、`OnDeviceModels.swift` 全文、`SettingsView.swift` 和三个接线文件的 diff，以及 `OnDeviceStore.swift` 的下载、校验、删除部分。
- 没有下载模型，没有在模拟器或真机上运行。

---

## 返工第 1 次的审核（2026-11-10）

- **结论：** **通过**（返工 1 次后，执行端：外部执行端）。由审核方提交，下一步审核方在 Fred 确认后装到他的 iPhone 上。

### R1–R4 核对

- **R1** 正则改成 `<think[\s\S]*?</think>`，另外处理了只有开标签的情况。执行端的环境会吃掉 `<think>` 里的 `>`，所以测试输入写成了 `<thinkreasoning</think>`，不是真实格式。我用真正的 `<think>…</think>` 单独跑了一遍（脚本在 scratchpad，把 `OnDeviceThinkStripper` 原样拷过去）：完整块、多行、只有开标签、Qwen 模板常见的空块 `<think>\n\n</think>` 四种都正确去掉，`hadThinkTags` 为真；纯文本为假。✓ 测试输入不是真实格式这一点不返工，记在这里。
- **R2** `OnDeviceScreenAwake` 计数器。生成在 `acquire` 之后 `begin`，成功和失败两个出口各 `end` 一次，中间没有其他出口；下载的 `begin` / `endDownload` 在成功、失败、取消三条路径上都配对。✓
- **R3** 删除失败时保留这一行、显示错误，日志记 `bytes: null` 和 `error`。测试用的是真实的权限错误。✓
- **R4** `handleBackground` 只要引擎在忙就设标记，`acquire` 时清零；加载返回后检查标记，被设置就丢掉刚加载的权重并抛中断错误。测试用可阻塞的桩加载器，断言没有调用生成。只为测试加的 `loader` 注入点可以接受。✓ 排队中的请求也会被一起取消（遗留问题 3），这是对的。

### 审核方实际运行（返工第 1 次）

- `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1-r1-review/dd.noindex test` → `Executed 145 tests, with 1 test skipped and 0 failures`；R1–R4 的 4 个用例都 `passed`。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-OD-1-r1-review/dd.noindex build` → `** BUILD SUCCEEDED **`。
- 评测工程没有重跑：本轮没改 `LLMClient.swift` / `AppSettings.swift` / `UsageLog.swift`，上一轮我已确认能编译。
- 用 `swift` 脚本按真实 `<think>` 格式验证 R1（见上）。
