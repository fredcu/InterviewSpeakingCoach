# OD-3a 完成报告（返工第 2 次）

- **任务编号：** OD-3a 返工第 2 次（`next-execute-prompt.md` 3.0b；上一轮审核见 `docs/handoffs/OD-3a-review.md`「返工第 1 次的审核」）
- **角色：** 实现（外部执行端）
- **基线 HEAD：** `a3cbb7f docs(interview-coach): OD-3a rework 1 review — rework 2 (download flag, prefetch stop, failed-download cleanup, V1 controls)`
- **分支：** `main`
- **下一个角色：** Claude 主会话审核（`docs/handoffs/OD-3a-review.md` 更新）

本轮只做 3.0b 的 R1–R5，在上一轮工作区的代码上改。产品代码未动，没有下载任何模型。

## 1. 逐条返工（对应 3.0b 的 R1–R5）

### R1. `downloadInProgress` 问下载器本身，不再看预下载槽位

- `Sources/PipelineOrchestrator.swift`：`Step` 新增注入项 `isDownloading: () async -> Bool`；`run` 里 `let inFlight: () async -> Bool = { await step.isDownloading() }`，去掉了 `pending != nil`。
- `Sources/EvalRunner.swift`：`runPipeline` 构造 `Step` 时传 `isDownloading: { await store.isDownloading }`（`ModelStore` 的 actor 状态，`download(candidate:)` 的 do/catch 两条路径都会 `endDownload`）。
- 效果：预下载一结束就是 false，整段测试不再被记成「有下载」；3.2 要的「有下载 / 无下载首 token 中位数」可以分开。
- 验证：新测试 `testOrchestrationReportsTheDownloaderFlagNotThePrefetchSlot`（3 个候选、桩源每文件 300 ms 延迟，保证预下载与测试真的重叠）：在 `test` 步骤里轮询这个闭包，断言 `one`、`two` 的「预下载进行中」为 `true`、「预下载结束后、本条样本测完前」为 `false`，最后一个候选（没有预下载）读到 `false`。

### R2. 预下载时空间不足也结束整个流水线

- `PipelineOrchestrator.run`：第 5 步收割预下载后 `if result.stopped != nil { break }`（当前候选下载时空间不足原本就 `break`）。这样即使删掉刚测完的候选后空间又回到 15 GB 以上，也不会继续下一个，`EvalRunner` 也不会再进阶段 C。
- 顺带把 `finish(...)` 的停止记录改成用注入的 `step.dfLine()`（原来直接用 `DiskSpace.dfLine()`），保证停止时写进 `pipeline-summary.json` 的 `df -h /` 原文与注入来源一致，测试也能断言。
- 验证：新测试 `testOrchestrationStopsWhenThePrefetchRunsOutOfSpace`（`failSpaceOnFirstAttemptFor: ["two"]`：只让 `two` 的**预下载**报空间不足，它自己的下载本会成功）断言 `stopped.candidate == "two"`、`stopped.reason == "预下载时剩余空间不足"`、`stopped.dfLine == "df stub"`、`tested == ["one"]`、`stub/two` 与 `stub/three` 的清单请求数都是 0、`models/` 为空。改前这里的 `tested` 会是 `["one","two",…]`。

### R3. 当前候选下载失败后删掉它的半成品目录

- `PipelineOrchestrator.run`：当前候选下载失败（非空间不足）时，除记 `errors` 外调用新函数 `removeDirectory(of:step:into:)`，走注入的 `delete` 步骤——也就是 `ModelStore.remove`，先打印字面路径和 `du -sh` 再删，并按 3.2 记进 `deletions`；删除本身失败记进 `errors`。
- 验证：新测试 `testOrchestrationDeletesTheDirectoryOfAFailedDownload`（4 个候选，桩源 `corruptAlways = ["stub/two"]` 让 `two` 每次校验都失败，目录里留下已通过校验的 `config.json` 半成品）断言：`tested == ["one","three","four"]`；`errors` 含「two 下载失败」；`errors` 里的「预下载失败」只属于 `two`（改前 `four` 会因目录上限被记成预下载失败）；`deletions` 含 `two`；`downloads` 不含 `two`；结束时 `models/` 为空。
- 过程记录：这条测试第一次写成「完全不允许出现预下载失败」，跑出 1 个失败——`two` 自己的预下载本来就该失败（非空间不足的下载错误按 3.2 记下继续）。改成「预下载失败只允许属于 `two`」后通过；是测试口径写窄了，不是行为问题。

### R4. V1 温度 0 增加冷路径第二次运行

- `Sources/Variants.swift`：`VariantSample` 新增 `temperatureZeroColdRepeatOutput`、`coldRepeatMatches`；`VariantSummary` 新增 `temperatureZeroColdRepeatMismatchFixtures`。
- V1 温度 0 的 5 条（冒烟 1 条）现在跑三条路径：有缓存（`temperatureZeroOutput`）、无缓存（`temperatureZeroColdOutput`）、无缓存再跑一次（`temperatureZeroColdRepeatOutput`）。`matchesColdAtTemperatureZero` = 热 vs 冷，`coldRepeatMatches` = 冷 vs 冷。
- 冒烟结果见第 4 节：**冷对冷逐字一致、冷对热不一致**，按 3.0b 的判据，这次的分叉算缓存造成的，不是采样本身的随机性。

### R5. V1 记完整提示 token 数

- `VariantSample` 新增 `fullPromptTokens`（共享前缀 + 送给 `generate` 的剩余 token）与 `suffixTokens`（库报告的剩余 token 数）；`VariantReport.summary.promptTokensMedian` 改为优先用 `fullPromptTokens`（只有 V1 会写这个字段，其他变体仍用库报告的 `promptTokens`）。
- 冒烟里 `fullPromptTokens = 4475`、`suffixTokens = 1`（单条的组把前缀裁到 4474 留出 1 个 token，见上一轮遗留问题），摘要 `promptTokensMedian` 从上一轮的 `1` 变成 `4475`。
- 验证：冒烟 JSON 里逐条可见，见第 4 节。

## 2. 实际改动的文件

本轮改的（都在允许路径内）：

- `tools/ondevice-eval/Sources/PipelineOrchestrator.swift`（R1 注入项、R2 break、R3 删目录、`finish` 用注入的 `dfLine`）
- `tools/ondevice-eval/Sources/EvalRunner.swift`（`isDownloading` 注入）
- `tools/ondevice-eval/Sources/Variants.swift`（R4、R5 的字段与摘要）
- `tools/ondevice-eval/Tests/PipelineTests.swift`（桩源 `corruptAlways`、`failSpaceOnFirstAttemptFor`、`isDownloading` 注入、R1–R3 三条新测试）
- `tools/ondevice-eval/README.md`（预下载空间不足、失败目录清理、`downloadInProgress` 来源、V1 新字段的读法）
- `docs/handoffs/OD-3a-completed.md`（本文件，覆盖）

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出（上一轮的文件仍在工作区，未提交）：

```
 M InterviewSpeakingCoach/tools/ondevice-eval/OnDeviceEval.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/tools/ondevice-eval/OnDeviceEval.xcodeproj/xcshareddata/xcschemes/OnDeviceEval-macOS.xcscheme
 M InterviewSpeakingCoach/tools/ondevice-eval/README.md
 M InterviewSpeakingCoach/tools/ondevice-eval/Sources/Candidates.swift
 M InterviewSpeakingCoach/tools/ondevice-eval/Sources/Checks.swift
 M InterviewSpeakingCoach/tools/ondevice-eval/Sources/EvalApp.swift
 M InterviewSpeakingCoach/tools/ondevice-eval/Sources/EvalRunner.swift
 M InterviewSpeakingCoach/tools/ondevice-eval/Sources/MLXBackend.swift
 M InterviewSpeakingCoach/tools/ondevice-eval/Sources/Metrics.swift
 M InterviewSpeakingCoach/tools/ondevice-eval/Sources/Results.swift
 M InterviewSpeakingCoach/tools/ondevice-eval/fixtures/word-drill-feedback.json
 M InterviewSpeakingCoach/tools/ondevice-eval/project.yml
?? InterviewSpeakingCoach/docs/handoffs/OD-3a-completed.md
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/Evaluate.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/EvaluateChecks.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/EvaluateResults.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/ModelPipeline.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/ModelStore.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/PipelineOrchestrator.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/PrefixCache.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/Stages.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Sources/Variants.swift
?? InterviewSpeakingCoach/tools/ondevice-eval/Tests/
?? InterviewSpeakingCoach/tools/ondevice-eval/fixtures/evaluate.json
```

`OD-3a-review.md` 与 `next-execute-prompt.md` 已由审核方提交，状态里没有它们。

## 3. 实际运行的命令和结果

```bash
cd /Users/fredcu/Project/InterviewSpeakingCoach/tools/ondevice-eval
xcodegen generate
# Created project at .../tools/ondevice-eval/OnDeviceEval.xcodeproj

xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-3a/dd.noindex test
# 第一次：Executed 19 tests, with 1 failure（R3 测试的断言口径写成「完全不允许预下载失败」，见 1.R3）
# 改断言后：Executed 19 tests, with 0 failures；** TEST SUCCEEDED **

xcodebuild -scheme OnDeviceEval-iOS -destination 'generic/platform=iOS' -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-3a/dd.noindex CODE_SIGNING_ALLOWED=NO build
# ** BUILD SUCCEEDED **

~/Project-work/isc-OD-3a/dd.noindex/Build/Products/Debug/OnDeviceEval.app/Contents/MacOS/OnDeviceEval \
  --run-all --models-dir ~/Project-work/isc-OD-0/models --candidates qwen3.5-4b-4bit \
  --tasks evaluate --evaluate-ids 4 --runs 1 \
  --variants v1 --variant-limit 1 \
  --output-dir ~/Project-work/isc-OD-3a/smoke-r2
# exit 0，写 2 个 JSON（evaluate、v1）
```

工具测试 19 条 = 上一轮 16 条 + 本轮 3 条（R1、R2、R3）。

补充：最后一次跑测试后又给 `Tests/PipelineTests.swift` 加了一行 `// MARK` 注释（只影响可读性）。为了交接里「实际跑过的代码」与工作区逐字一致，用**空的** derived data 把 macOS 测试又跑了一遍：`Executed 19 tests, with 0 failures`、`** TEST SUCCEEDED **`（`~/Project-work/isc-OD-3a/tests-r2c.log`）。iOS 目标只构建、不编译测试文件，不受这行注释影响。

产品测试没有重跑：本轮没改产品代码（上面的 `git status` 里没有任何 `Services/`、`Views/`、`Tests/ProviderTests.swift` 的改动）。

没有下载模型：`~/Project-work/isc-OD-0/models/` 下仍只有 `Qwen3.5-4B-4bit`（2.9 GB），保留给 OD-3b。

## 4. 冒烟（`~/Project-work/isc-OD-3a/smoke-r2/`，Qwen3.5 4B，未下载模型）

命令见第 3 节最后一条：`--tasks evaluate --evaluate-ids 4 --runs 1` 是为了给 V1 提供同一条的基线（上一轮也是这个形状），其余冒烟项没有重跑。fixture 4 = `pair-a` 最长版，`strong`。

| 项 | 基线（evaluate 1 条） | V1 |
|---|---|---|
| 首 token | 6.79 s | **0.154 s** |
| 总耗时 | 21.39 s | 14.36 s |
| 提示 token | 4475 | **4475**（`fullPromptTokens`；库报告的剩余 1 记在 `suffixTokens`） |
| 输出 token | 329 | 474 |
| 峰值内存 | 2.94 GB | 2.99 GB |
| 核心分（四项和） | 18 | 18 |
| 检查失败 | `下一个问题与 hasNext 不符` | `分数范围(fluency)`、`分数范围(clarity)`、`下一个问题与 hasNext 不符` |

- 组级（`prefixGroups`）：共享前缀 **4474 token**，缓存文件 **198,121,882 bytes**，预填充 **8.46 s**；单条恢复缓存 **2.2 ms**。
- 摘要（`summary`）：`promptTokensMedian` = **4475**（R5 前是 1）、`cacheRestoreSecondsMedian` = 0.0022 s、`meanAbsoluteScoreDiffVsBaseline` = 0、`temperatureZeroMismatchFixtures` = `[4]`、`temperatureZeroColdRepeatMismatchFixtures` = `[]`。
- R4 温度 0 三条路径（同一条，`--runs` 与变体无关）：
  - 有缓存 vs 无缓存：**不一致**，前 292 个字符相同，之后分叉（与上一轮同一个位置）：
    - 有缓存：`"correction": "after that, I have three options: expedite, part-load a transfer from another site, or accept a short delivery"`
    - 无缓存：`"correction": "after that I have three options: expedite, part-load, transfer from another site, or accept a short delivery"`
  - 无缓存第二次：**逐字相同**（两次都是 1414 字符，`coldRepeatMatches = true`）。按 3.0b 的判据，冷对冷一致、冷对热不一致 → 这次的分叉算缓存造成的，不是采样本身的随机性。
- V1 这一条的 `fluency` / `clarity` 是模型给了 `null`（有指标时应为 1–5 整数），是 3.7 检查 2 的真实失败；基线同一条没有这个失败，属于温度 0.35 的采样差异，与本轮改动无关。按原文记录，没有调参数。

## 5. 未验证的部分

- **13 个候选的真实下载、加载、内存、速度都没测**：本轮按要求不下载任何模型，流水线只用本地桩验证编排（R1–R3 的断言都在桩上）。
- **R1 的 `downloadInProgress` 只在本条冒烟上看到 false**：本轮冒烟没有并行下载（没跑 `--pipeline`），所以「有下载 / 无下载首 token 中位数」的对比要等 OD-3b。
- **R4 的冷对冷只在 1 条（1 组）上验证**：真实运行是 5 条，可能有个别条目的冷对冷也不一致，那时要按条看 `coldRepeatMatches`。
- **R2、R3 的停止/清理只在桩上验证**：真实 HF 下载失败（网络、限速）与磁盘空间变化没有实测。
- **iPhone 上的内存、首 token、发热没测**；`increased-memory-limit` 权限没加；iOS 目标只验证能构建。
- **没有人工标准答案**：分数是否「准」没验证；配对排序率和稳定性只是自洽性检查。
- **LM Studio 对照没做**（Fred 2026-11-09 决定跳过）。

## 6. 遗留问题

- **V1 单条组的前缀会少 1 个 token**（留出可生成的输入）：冒烟组是单条，所以 `sharedPrefixTokens` 是 4474 而不是 4475。多条的组（真实运行的普通 10 条 / 最长 5 条）不受影响，前缀会因用户提示不同而短很多。
- **V1 warm 路径上库报告的 `promptTokens` 仍是剩余 token 数**（冒烟里 1）；完整提示长度看本轮新增的 `fullPromptTokens`，摘要里的 `promptTokensMedian` 已改用它。
- **V3 的 `分数范围(fluency)` 是真实失败**（模型在有指标时给了 `null`），不是口径问题；V3 的 `checkPassRate` 仍会受这类失败影响，这是 3.7 检查 2 的本意。
- **V2 摘要仍然不守长度上限**（上一轮 2559 / 2742 字符 vs 800 / 1200），只记 token 与是否触顶，上限未改。
- **阶段 C 的重新下载**仍走 `ModelDownloader`，会重新校验 sha256；如果 HF 限速，阶段 C 的墙钟时间会增加。

## 7. OD-3b 的完整运行命令与预估（按改后的行为）

```bash
cd /Users/fredcu/Project/InterviewSpeakingCoach/tools/ondevice-eval
xcodegen generate
xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-3b/dd.noindex build
df -h /            # 低于 15 GB 不要开始

~/Project-work/isc-OD-3b/dd.noindex/Build/Products/Debug/OnDeviceEval.app/Contents/MacOS/OnDeviceEval \
  --run-all --pipeline \
  --models-dir ~/Project-work/isc-OD-0/models \
  --output-dir /Users/fredcu/Project/InterviewSpeakingCoach/docs/handoffs/OD-3-data \
  --tasks wordCard,pronunciationFeedback,wordDrillFeedback,evaluate \
  --variants v1,v2,v3,v4 2>&1 | tee ~/Project-work/isc-OD-3b/pipeline.log
```

本轮改动后的行为（相对上一轮报告）：

1. 顺序不变：先把磁盘上已有的 `Qwen3.5-4B-4bit` 排在第一个测，其余按 3.2 表顺序；每个候选先 `download`（复用 `.verified.json`；Qwen 这种没有标记的补校验），**再**启动下一个的预下载；同一时间只有一个下载；磁盘上最多两个目录。
2. **R1**：每条 `evaluate` sample 的 `downloadInProgress` 由 `ModelStore.isDownloading` 回答，预下载结束即为 false。OD-3b 报告里「有下载 / 无下载首 token 中位数」这次是真实数据（上一轮会几乎全记成「有下载」）。
3. **R2**：当前候选下载或预下载任一环节 `df -h /` 低于 15 GB，整个流水线立即停下，`pipeline-summary.json` 的 `stopped` 写明候选与 `df -h /` 原文；后面的候选不再下载、不写失败 JSON，也不进阶段 C。
4. **R3**：当前候选下载失败（网络、校验）后，按删除规则（打印字面路径 + `du -sh`）删掉它的目录，再继续下一个；其他候选的预下载不会因为目录上限退化。
5. **R4**：V1 温度 0 的 5 条各跑三条路径（有缓存 / 无缓存 / 无缓存再跑一次），报告要同时给 `matchesColdAtTemperatureZero` 与 `coldRepeatMatches` 的条数。
6. **R5**：V1 的提示 token 用 `fullPromptTokens`（共享前缀 + 剩余），摘要 `promptTokensMedian` 已是完整长度。
7. 全部测完后按阶段 C 排名取前两名，重新下载并跑 3.10 的 15 条，跑完再删除。

预估时长（按本轮冒烟实测，Mac M 系列、Qwen3.5 4B）：

- 下载 30.14 GB（+ 阶段 C 前两名约 5–6 GB）。HF 单连接 1.5 MB/s 约 5.6 h；10 MB/s 约 50 min。下载与测试并行，总时长取较大者。
- 阶段 A：每个候选约 6 min（wordCard 31×6.8 s + pronunciation 31×3.2 s + wordDrill 31×1.6 s + 加载），13 个约 **1.3 h**。
- 阶段 B：本条最长版实测 21.4 s（基线）、普通版更短；按每次 20–25 s、每个候选 30 条 × 2 次算 ≈ **25–40 min/候选**。
- 阶段 C：每候选 15 条基线 + V1（1 次预填充 8.5 s + 15 次 + 5 条温度 0 各三次生成）+ V2（4 组摘要 + 15 次）+ V3 15 次 + V4 两条各 10 次 ≈ **50–80 min/候选**（R4 每条多一次冷路径，约多 5×16 s）。

**综合估计 3–9 小时**，按无人值守一整晚安排；结束时按 3.2 删除 `~/Project-work/isc-OD-0`。

## 8. 构建清理

派生的构建目录本轮建了两次（第一次跑测试、iOS 构建、冒烟；最后一次为了在干净的 derived data 上重跑测试），两次都按规则先打印字面路径和 `du -sh`，再删这个字面路径。

第一次：

```
$ echo '/Users/fredcu/Project-work/isc-OD-3a/dd.noindex'
/Users/fredcu/Project-work/isc-OD-3a/dd.noindex
$ du -sh /Users/fredcu/Project-work/isc-OD-3a/dd.noindex
2.5G	/Users/fredcu/Project-work/isc-OD-3a/dd.noindex
$ rm -rf /Users/fredcu/Project-work/isc-OD-3a/dd.noindex
$ ls -d /Users/fredcu/Project-work/isc-OD-3a/dd.noindex
ls: /Users/fredcu/Project-work/isc-OD-3a/dd.noindex: No such file or directory
```

第二次（重跑测试后）：

```
$ echo '/Users/fredcu/Project-work/isc-OD-3a/dd.noindex'
/Users/fredcu/Project-work/isc-OD-3a/dd.noindex
$ du -sh /Users/fredcu/Project-work/isc-OD-3a/dd.noindex
1.5G	/Users/fredcu/Project-work/isc-OD-3a/dd.noindex
$ rm -rf /Users/fredcu/Project-work/isc-OD-3a/dd.noindex
$ ls -d /Users/fredcu/Project-work/isc-OD-3a/dd.noindex
ls: /Users/fredcu/Project-work/isc-OD-3a/dd.noindex: No such file or directory
```

- 两次清理后都跑了 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，每次都只列出 `/Applications/InterviewSpeakingCoach.app`（Fred 在用，不删），**删了 0 个**；`OnDeviceEval*` 也没有结果（随 derived data 删除）。
- `pgrep -x Xcode` 有输出（3491），因此没有动 `~/Library/Developer/Xcode/DerivedData/`。
- 磁盘：清理后 `df -h /` → `59Gi` 可用。
- 保留：`~/Project-work/isc-OD-3a/smoke-r2/`（40 KB，2 个 JSON）、`~/Project-work/isc-OD-3a/smoke-r1/` 与 `smoke/`（上一轮的冒烟）、`~/Project-work/isc-OD-0/models/Qwen3.5-4B-4bit`（2.9 GB，给 OD-3b）；`~/Project-work/isc-OD-3a/` 剩余日志共 14 MB。V1 的临时缓存目录由 `variantReports` 的 `defer` 删除，没有残留 `v1-*.safetensors`。

## 9. 下一个角色

Claude 主会话审核：重点看 3.0b 的 R1–R5 是否逐条落实——`downloadInProgress` 的来源（`ModelStore.isDownloading`）、预下载空间不足是否真的整体停下、当前候选下载失败后目录是否按规则删掉，以及 V1 新增的 `coldRepeatMatches`、`fullPromptTokens` / `suffixTokens` 与摘要口径。冒烟原始数字在第 4 节，本轮最值得看的是「冷对冷逐字一致、冷对热在第 292 字符分叉」这一组。第 5、6 节列了没有验证的部分和仍然存在的口径问题。

完成时间：23:34
