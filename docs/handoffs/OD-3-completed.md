# OD-3 报告（**未完成**，只做了 3.4）

> **状态：未完成。** 本文件不是完成报告，不要按完成报告审核。只做完了 §3.4（复用产品提示词的前置提取）；§3.2 候选表、§3.5 fixtures、§3.6 评测工具改动、§3.7 指标、§3.10 四个变体、§3.9 验收全部未开始。

- 任务：OD-3 端侧模型筛选
- 角色：实现端（外部执行端）
- 基线 HEAD：`3e3cc34`（本批 EN-1、L10N-1 的改动仍在工作区，未提交）
- 分支：`main`

## 已完成：§3.4 把 `evaluate` 的 user 提示原样提成 `LLMClient.evaluatePrompt(...)`

按规格「先加测试、改产品代码之前先让它通过」的顺序做的：

1. 用临时测试（`Tests/TmpDumpPromptTests.swift`，已删除）通过 `StubURLProtocol` 抓 `evaluate` 实际发出的 user 消息，3 组固定入参：
   - a：`earlier` 2 条、有 `SpeechMetrics`（含长停顿与低置信词）、`hasNext = true`
   - b：`earlier` 2 条、`metrics = nil`、`hasNext = false`
   - c：`earlier` 空、`metrics = nil`、`hasNext = true`
2. 生成 `Tests/EvaluatePromptSnapshotTests.swift`：把上面 3 段原文以 `#"""…"""#` 逐字写死，调 `evaluate` 抓请求后 `XCTAssertEqual`。
   **在改产品代码之前跑过，通过**（`** TEST SUCCEEDED **`）。
3. 把 `evaluate` 里拼 user 提示的部分（历史、`metricsBlock`、整个 `"""…"""`）原样剪到
   `static func evaluatePrompt(question:transcript:earlier:hasNext:metrics:) -> String`，函数体逐字保留，末尾 `return user`；`evaluate` 改为 `let user = Self.evaluatePrompt(...)`，`system` 提示仍由 `PromptLibrary.system(job: configuration)` 取，行为不变。
4. 重跑全部测试：`Executed 119 tests, with 0 failures (0 unexpected)`，`** TEST SUCCEEDED **`（119 = L10N-1 后的 116 + 3 条新快照测试）。

命令：

```
xcodegen generate
xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-OD-3/dd.noindex test
```

## 改动文件

```
 M InterviewSpeakingCoach/Services/LLMClient.swift
?? InterviewSpeakingCoach/Tests/EvaluatePromptSnapshotTests.swift
```

（`InterviewSpeakingCoach.xcodeproj/project.pbxproj` 因 `xcodegen generate` 重新生成而变动，见完整 `git status`。）

## 未开始的部分和原因

剩下的是「13 个候选 × 阶段 A/B/C + 3.10 四个变体」的实测流水线，体量如下（按规格自己的数字）：

- 13 个候选每个 1.1–3.5 GB，合计约 26 GB；OD-0 实测单连接约 1.5 MB/s，光下载就是 **4–5 小时**，而且规格要求「测一个删一个、同一时间只下载一个」，不能并行缩短。
- 阶段 A 每个候选 3 个任务 × 30 条 × 2 次 + 预热 ≈ 190 次生成，13 个候选约 2500 次；进入阶段 B 的候选再加 60 次；阶段 C 重下两个；3.10 每个变体 15 条 × 2 个候选。合计估计 **8–12 小时**连续运行。
- §3.5 的 `fixtures/evaluate.json` 要求 2 套虚构 JD+简历、每套「普通（各 2000–3000 字符）」和「最长（各接近 9000 字符）」两版，30 条构造好的转写，光文本就有 4 万字符以上。

本次会话时间内无法完成，且中途停下会留下「工具改了一半、模型没测」的状态，比现在的边界更糟。所以只交付了 §3.4 这个独立、可验证、且必须先做的前置步骤。

## 未验证

- 端侧模型一个都没下载、没运行，没有任何速度/内存/质量数据。
- 评测工具仍是 OD-0 的 3 个任务版本（`EvalTask` 里还没有 `evaluate`），`Sources/Candidates.swift` 仍是 5 个 OD-0 候选。
- `LLMClient.evaluatePrompt` 只验证了产品侧字节一致；评测工具直接调用它还没写。

## 建议（需要审核方/Fred 定）

1. 把 OD-3 拆成两段：**OD-3a** = §3.4（已完成）+ §3.2 候选表 + §3.5 fixtures + §3.6 工具改动 + 工具自检（可用 1 个小模型冒烟，不跑全量）；**OD-3b** = 13 个候选的流水线实测 + 3.10。
2. 或者由 Fred 批准一个 8–12 小时无人值守时段（夜里），执行端只跑流水线并写数据文件，报告次日补；期间不要动 LM Studio 和机器。
3. 磁盘：`~/Project-work/isc-OD-0/models` 下最多 2 个模型同时存在，剩余空间需 ≥ 15 GB 才开工（规格要求）；开工前我会先 `df -h /`。

## 下一个角色

Claude 主会话审核（只审 §3.4 这部分），并决定 OD-3 怎么拆/怎么排时段。

## 构建清理（1.3）

- 删除前打印 `/Users/fredcu/Project-work/isc-OD-3/dd.noindex`（`du -sh` = `251M`），已 `rm -rf` 该字面路径。
- `mdfind` 只列出 `/Applications/InterviewSpeakingCoach.app`（Fred 在用的，未删）；本次删除构建副本 0 个。
- `pgrep -x Xcode` 有输出（Xcode 图形界面开着），所以没有删 `~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*`。
- `~/Project-work/isc-OD-0` 仍在（2.9 GB，`models/`），因为 OD-3 没跑完、规格要求「OD-3 结束时」才删；需要空间的话可以现在删。

完成时间：21:56
