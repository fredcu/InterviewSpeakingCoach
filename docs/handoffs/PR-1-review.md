# PR-1 审核：发音练习

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/PR-1-completed.md`（外部执行端，第 1 轮）
- **结论：第 1 轮需返工；返工第 1 次（执行端：外部执行端）通过。** 见文末「返工第 1 次审核」。

## 通过的部分

- 拆句（缩写、小数不拆，6–30 词）、固定 5 句兜底、换句排除当前句并清空尝试、LCS 逐词对比，都是纯函数且有测试。
- 麦克风互斥：`InterviewCoach.acquireMicrophone` / `releaseMicrophone`，两边按钮都按占用禁用；录音中「听标准读音」也禁用。
- 回放控件抽成 `PlaybackControls` / `PlaybackProgressTrack`，`ExchangeCard` 外观不变；录音面板加了 `showsTurnBasedHint`。
- 提示词写明来自 ASR、措辞用「可能」、不判断音素和口音、纯文本；每次录完自动请求。
- 尝试只在内存，不进历史。

## 要改的

1. **点评失败的「重试」会重新录音，而不是重新请求点评**（`Views/PronunciationView.swift`，`feedbackError` 分支调用 `coach.beginRecording()`）。规格 3.3 要的是重新请求这一条尝试的点评。现在 LM Studio 连不上时（例如 iPhone 不在家里网络），这段录音的点评就再也拿不到了，只能重录。
2. **练习句只在 App 启动时读一次题库**（`PronunciationCoach.init`）。Fred 在「题目与示范回答」里新增或导入题目后，不重启 App 就抽不到新句子。
3. **尝试编号反了**：新的在最上面，但编号是 `index + 1`，最新的一条显示「尝试 1」，越旧编号越大。应该第一次录的是「尝试 1」，最新的编号最大。

## 复跑（审核方，与 FB-1 合并状态）

- macOS `xcodebuild test`：TEST SUCCEEDED，52 项，0 失败。
- iOS `generic/platform=iOS` 构建成功。

## 关于报告里「Fred 追加的独立 UI 问题」

报告提到 JD 和简历导入后应只显示文件名。这已在 SA-C 做完（`Views/SettingsView.swift:42`、`:47` 的 `sourceRow`），并已装到设备上，不需要另开任务。

## 返工第 1 次审核（2026-11-06）

- **结论：通过。** 只改了 3.9 节的 3 处。
- 点评重试：「重试」调用 `retryFeedback(for:)`，用这条尝试保存的目标句、转写、没对上的词和 `metrics` 重新请求，不重录、不新增尝试；参数组装是纯函数 `feedbackRequest(for:)`，有测试。按钮在录音时禁用，不影响使用。
- 题库刷新：「换一句」每次重新读题库；页面出现时只在当前句已不在列表里才换，录音中不换。选句是纯函数 `refreshedSentence`，有测试；句子列表为空时用固定句，不会越界。
- 编号：`attempts.count - index`，最新的编号最大。
- 复跑：macOS `xcodebuild test` TEST SUCCEEDED，56 项，0 失败；macOS、iOS Release 构建成功，已装到 `/Applications` 和 Fred's iPhone。
- 未验证：录音、点评联网往返、页面交互没有自动化 UI 测试，由 Fred 在设备上试用。
