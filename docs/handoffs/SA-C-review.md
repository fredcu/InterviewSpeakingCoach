# SA-C 审核：历史删除、题库与示范回答、回放控件

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/SA-C-completed.md`（外部执行端，第 1 轮）
- **结论：通过。** C1、C2（含 2.3a）、C3 按 `next-execute-prompt.md` 第 2 节做完；改动都在 2.5 节允许的路径内。两处小问题记为后续，不返工。

## 逐项核对

- **删除**：`SessionStore.delete(_:in:)` 先删录音再删会话 JSON；文件不存在跳过，其他错误抛出，`HistoryView` 用 alert 显示。录音文件名只取 `lastPathComponent`，不会删到目录外。iOS 左滑、macOS 右键、确认框文案符合规格。
- **孤儿清理**：纯函数 `orphanRecordingFilenames` 只删「未被引用且修改时间早于 24 小时」的文件，缺修改时间不删；`HistoryView` 每次加载执行。
- **AAC**：`SpeechInput` 改为 `.m4a` / `kAudioFormatMPEG4AAC` / 64 kbps，采样率和声道沿用输入；停止时先停引擎、移除 tap，再释放 `AVAudioFile`。
- **题库**：解析、导出、合并都是纯函数；原子写入 `Documents/InterviewSpeakingCoach/QuestionBank.json`；导入走 `DocumentTextImporter`（BOM、换行已统一）。合并/替换后的 alert 文案正确。
- **出题**：每场打乱题库；第一题取题库；`selectNextQuestion` 顺序为追问 → 题库 → 模型 → 备用题。题库为空时与原行为一致（原来就是有 `nextQuestion` 用它，否则备用题）。`evaluate` 提示词未改。
- **示范显示**：只在非严格模式；开关存 `AppSettings.showModelAnswer`；录音中也能开关；高度上限 220 pt、内部滚动；模型生成的标「模型生成」，按题缓存，失败可重试；换题时开关开着会自动生成。保存回答时写入示范文字、来源、是否显示过。复盘里 `DisclosureGroup("示范回答")` 在「改进示范」之前。
- **2.3a**：`PromptLibrary.sourceTextCharacterLimit = 9000` 共用；超长导入后提示文案与规格一致。
- **C3**：回放控件单独一行；按钮 `.title2`、44×44 点击区；自绘进度条（轨道 4 pt、圆点 12 pt、整行 44 pt），拖动中右侧时间跟手，松手 `seek`；无障碍标签、值、前后 5 秒。
- **Fred 追加**：JD/简历在设置页只显示文件名，内容在单独的编辑 sheet 里。

## 复跑（审核方）

```
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-SA-C-review/dd.noindex test
结果：TEST SUCCEEDED，30 项测试，0 失败

xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-SA-C-review/dd.noindex build
结果：BUILD SUCCEEDED
```

- AAC 写入另做了独立检查：用与 App 相同的设置，把 48 kHz 单声道、44.1 kHz 单声道、48 kHz 双声道的 Float32 缓冲各写 6 秒，释放文件后重新读取，时长都正确，约 95–100 KB（约 1 MB/分钟，原 `.caf` 约 11 MB/分钟）。命令行里拿不到麦克风，真实输入格式未测。

## 后续（不返工）

1. `cleanOrphanRecordings` 用 `loadAll()` 收集被引用的文件名，而 `loadAll()` 静默跳过解码失败的会话 JSON。如果某个会话文件损坏或将来改了必填字段，它的录音会在 24 小时后被当成孤儿删掉。建议：有会话 JSON 解码失败时，本次跳过清理。
2. 模拟器截图（答题前、录音中示范展开）因 Fred 取消安装没做；布局、真实录音、AAC 回放、删除手势、模型生成示范由 Fred 在装好的 Mac 和 iPhone 上试用确认。
