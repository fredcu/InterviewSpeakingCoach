# WK-1 审核：跨场弱项汇总、孤儿清理防误删

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/WK-1-completed.md`（外部执行端，第 1 轮）
- **结论：通过。** 改动只在 2.4 节允许的路径内，行为符合 2.2、2.3 节。

## 逐项核对

- **防误删**：`loadSessions(in:)` 返回会话和读不出的 JSON 数；`cleanOrphanRecordings(in:now:)` 有任何一个读不出就整轮不删。列目录失败会抛错，界面显示，不会静默清理。`loadAll()` 对外行为不变。
- **汇总**：`WeakPointSummary.make` 是纯函数，按 `startedAt` 过滤，计入重答和严格模式。语法按次数排序，详情按 `askedAt` 新到旧；词转小写、去首尾标点，前 20 / 前 10，同次数按字母顺序；停顿平均只算有 `metrics` 的回答。
- **页面**：入口只在有记录时显示；范围存在 `@AppStorage`，默认 30 天；空 Section 不显示，全空时显示规定的空状态；类型中文名用 `GrammarIssueType.displayName`。
- **练这道题**：`selectInitialQuestion` 是纯函数，第一题用给定题目，题库同名题排除，同名时带上题库示范；`firstQuestion == nil` 时和原来一样。按钮只在 `.idle` / `.finished` / `.failed` 可用；`RootView` 用 `TabView(selection:)` 切到面试训练，没有全局单例。`start` 额外清掉 `pendingAnswer`：从 `.failed` 开新一场时，未评完的那段录音会被放弃（24 小时后由孤儿清理删除），可以接受。

## 复跑（审核方）

- macOS `xcodebuild test`：TEST SUCCEEDED，40 项，0 失败（xcresult 读出）。
- macOS、iOS Release 构建成功，已装到 `/Applications` 和 Fred's iPhone。

## 未验证

- 页面和「练这道题」没有自动化 UI 测试；由 Fred 在设备上用真实历史查看。
