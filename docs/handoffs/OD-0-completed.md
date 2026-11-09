# OD-0 完成报告（阶段 A）

- **任务**：OD-0 端侧模型实测——只出工具和数据，不改产品代码，不做选型结论
- **角色**：外部执行端（实现与运行）；审核为 Claude 主会话
- **基线 HEAD**：`f3f85a0 docs(interview-coach): OD-1 rules, models not bundled and MLX only`
- **分支**：`main`
- **阶段**：A（Mac 上实测 + iOS 目标构建通过）。阶段 B（iPhone 内存/首 token/发热）不在本任务内，未做。

## 实际改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出（PV-1、TK-1 的改动仍在，按交接文档 1.1 是预期的；本文件写在这次输出之后，不在列表里）：

```
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Services/AppSettings.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Views/SettingsView.swift
 M InterviewSpeakingCoach/docs/ARCHITECTURE.md
?? InterviewSpeakingCoach/Services/UsageLog.swift
?? InterviewSpeakingCoach/Tests/ProviderTests.swift
?? InterviewSpeakingCoach/docs/handoffs/PV-1-completed.md
?? InterviewSpeakingCoach/docs/handoffs/TK-1-completed.md
?? InterviewSpeakingCoach/docs/handoffs/OD-0-completed.md
?? InterviewSpeakingCoach/docs/handoffs/OD-0-data/
?? InterviewSpeakingCoach/tools/ondevice-eval/
```

新增（全部在允许路径 `tools/ondevice-eval/`、`docs/handoffs/OD-0-completed.md`、`docs/handoffs/OD-0-data/` 内）：

```
tools/ondevice-eval/project.yml
tools/ondevice-eval/OnDeviceEval.xcodeproj/            # xcodegen 生成
tools/ondevice-eval/README.md
tools/ondevice-eval/download-models.sh
tools/ondevice-eval/Support/iOS.entitlements
tools/ondevice-eval/Sources/EvalApp.swift              # UI（运行按钮 + 结果列表）与无头入口
tools/ondevice-eval/Sources/EvalRunner.swift           # 编排、写 JSON
tools/ondevice-eval/Sources/Candidates.swift           # 候选与 repo id/revision
tools/ondevice-eval/Sources/Fixtures.swift
tools/ondevice-eval/Sources/Prompts.swift              # 复用产品提示词
tools/ondevice-eval/Sources/Checks.swift               # 自动检查
tools/ondevice-eval/Sources/Metrics.swift              # phys_footprint / 统计
tools/ondevice-eval/Sources/Results.swift
tools/ondevice-eval/Sources/MLXBackend.swift
tools/ondevice-eval/Sources/AppleBackend.swift
tools/ondevice-eval/Sources/ReferenceBackend.swift     # LM Studio 对照
tools/ondevice-eval/fixtures/word-card.json            # 30 条
tools/ondevice-eval/fixtures/pronunciation-feedback.json
tools/ondevice-eval/fixtures/word-drill-feedback.json
docs/handoffs/OD-0-data/*.json                         # 15 个结果文件
```

产品代码和产品的 `project.yml` 未改。

## 依赖与版本

`tools/ondevice-eval/project.yml` 用 XcodeGen 生成工程，SwiftPM 依赖（实际解析结果，来自 `Package.resolved`）：

| 包 | 版本 |
|---|---|
| `ml-explore/mlx-swift-lm`（`MLXLLM`、`MLXLMCommon`、`MLXHuggingFace`） | 3.32.3（`exactVersion`） |
| `ml-explore/mlx-swift`（传递依赖） | 0.32.3 |
| `huggingface/swift-huggingface` | 0.13.0 |
| `huggingface/swift-transformers` | 1.4.0 |
| `swift-syntax` / `swift-jinja` / `swift-crypto` 等传递依赖 | 603.0.2 / 3.0.0 / 4.5.2 |

未手改 `project.pbxproj`。

## 候选（repo id 与 revision 均为实际值）

| 候选 | 来源 | revision（HF commit） | 状态 |
|---|---|---|---|
| Gemma 4 E2B | `mlx-community/gemma-4-e2b-it-4bit` | `238767527555cb75a05732a84dff5d6ba0dd6809` | 可加载、已跑完 |
| Gemma 4 E4B | `mlx-community/gemma-4-e4b-it-4bit` | `475b9088d29754a3379866cf5aeb6b41acd313c2` | 可加载、已跑完 |
| Qwen3.5 4B | `mlx-community/Qwen3.5-4B-4bit` | `0e7ffd5c629ef7719d4cbc04069232580bfa9d9c` | 可加载、已跑完 |
| Apple Foundation Models | 系统自带 `SystemLanguageModel.default`（`#available` 守卫） | — | 本机可用，已跑完 |

没有「不可用」候选，所以没有原始加载错误可报。三个仓库都在 `mlx-community` 下找到 4-bit instruct 版（`model_type` 分别 `gemma4`、`gemma4`、`qwen3_5`，都在 `mlx-swift-lm` 3.32.3 的 `LLMTypeRegistry` 里），都不需要登录或接受许可。

模型放在 `~/Project-work/isc-OD-0/models/`，任务结束**未删除**（阶段 B 要用），总大小 **11.02 GB**。

## 提示词与解析：直接复用产品代码

评测工程按路径编译这些产品源文件（未复制）：

```
Models/InterviewModels.swift, Models/PracticeWord.swift, Models/PronunciationPractice.swift,
Models/WeakPointSummary.swift, Models/WordDrill.swift,
Services/AppSettings.swift, Services/DocumentTextImporter.swift,
Services/LLMClient.swift, Services/UsageLog.swift, Services/SpeechMetrics.swift
```

提示词和解析就是产品里的：`LLMClient.wordCardPrompt`、`PromptLibrary.lightSystem()`、`LLMClient.parseWordCard`、`LLMClient.pronunciationFeedbackPrompt`、`LLMClient.wordDrillFeedbackPrompt`。

生成参数：温度 0.35、输出上限 600 token。关闭 thinking：Qwen3.5 通过 chat template 的 `enable_thinking: false`（`ChatSession.additionalContext`）关闭，输出里没有 thinking 段；Gemma 4 的模板没有该开关，Apple Foundation Models 也不暴露开关，两者按原样运行。

## 测试输入（fixtures）

每份 30 条，输入固定、不含 Fred 的真实 JD 和简历：

- `word-card.json`：30 个词；20 个属库存/补货/供应链/面试场景（replenishment、inventory、stocktake、shrinkage…）；11 个多音节且重音不在首音节（replenishment、procurement、logistics、allocation、collaboration、analytical、initiative、responsibility、consolidation、cost-effective、accuracy）；5 个带连字符或撇号（stock-out、cross-dock、day-to-day、cost-effective、supplier's）。
- `pronunciation-feedback.json`：30 条，10 条「全对上」、20 条「有词没对上」；20 条带低置信度词、8 条带长停顿，WPM 95–164。
- `word-drill-feedback.json`：30 条，`unclear` 15 条 / `missed` 15 条（`clear` 产品里不发请求）；15 条带词卡、15 条不带；24 条有「听成」；最近五次结果覆盖 7 种组合。

## 结果摘要（Mac）

每个候选 × 每个任务 30 条，各先预热 1 条丢弃。速度单位：首 token = 首个非空 chunk 到达；总耗时含 prefill；MLX 候选的 `speed` 是输出 token ÷ 总耗时，Apple 是字符 ÷ 总耗时（每条 sample 的 `speedUnit` 写明单位）。内存 = 每次请求后采样的 `phys_footprint` 峰值。

> 数据是最终一次运行的产物（`OD-0-data/`，15 个 JSON，692 KB）：这一次的每条 sample 里带了完整的 `systemPrompt`、`userPrompt` 和 `speedUnit`。之前一版数据只存了 prompt 字符数，已整体重跑覆盖；两次运行数值有小幅差异（采样随机），报告用的是这一版。

### Gemma 4 E2B（冷启动加载 1.07 s）

| 任务 | JSON 合法率 | 干净率 | 自动检查通过率 | 检查失败明细 | 首 token 中位/P95 | 总耗时中位/P95 | 速度中位 | 峰值内存 |
|---|---|---|---|---|---|---|---|---|
| wordCard | 100% (30/30) | 60.0% | — | — | 0.261 / 0.268 s | 2.57 / 2.91 s | 50.4 tokens/s | 2.69 GB |
| pronunciationFeedback | — | — | 100% | 无 | 0.247 / 0.259 s | 1.64 / 2.06 s | 36.9 tokens/s | 2.69 GB |
| wordDrillFeedback | — | — | 66.7% | 引用输入英文词 10 | 0.199 / 0.242 s | 1.29 / 1.59 s | 29.5 tokens/s | 2.69 GB |

### Gemma 4 E4B（冷启动加载 1.44 s）

| 任务 | JSON 合法率 | 干净率 | 自动检查通过率 | 检查失败明细 | 首 token 中位/P95 | 总耗时中位/P95 | 速度中位 | 峰值内存 |
|---|---|---|---|---|---|---|---|---|
| wordCard | 96.7% | 83.3% | — | — | 0.555 / 0.635 s | 6.30 / 7.02 s | 20.8 tokens/s | 4.18 GB |
| pronunciationFeedback | — | — | 100% | 无 | 0.551 / 0.627 s | 3.77 / 5.30 s | 19.5 tokens/s | 4.18 GB |
| wordDrillFeedback | — | — | 100% | 无 | 0.443 / 0.555 s | 1.64 / 2.36 s | 15.8 tokens/s | 4.19 GB |

### Qwen3.5 4B（冷启动加载 0.87 s）

| 任务 | JSON 合法率 | 干净率 | 自动检查通过率 | 检查失败明细 | 首 token 中位/P95 | 总耗时中位/P95 | 速度中位 | 峰值内存 |
|---|---|---|---|---|---|---|---|---|
| wordCard | 100% | 60.0% | — | — | 0.553 / 0.614 s | 5.88 / 6.43 s | 25.2 tokens/s | 2.53 GB |
| pronunciationFeedback | — | — | 90.0% | 无Markdown符号 2；无口音判断 1 | 0.507 / 0.623 s | 3.69 / 5.25 s | 24.0 tokens/s | 2.53 GB |
| wordDrillFeedback | — | — | 100% | 无 | 0.470 / 0.599 s | 2.54 / 3.62 s | 22.3 tokens/s | 2.53 GB |

### Apple Foundation Models（冷启动「加载」0.003 s，只是建 session）

| 任务 | JSON 合法率 | 干净率 | 自动检查通过率 | 检查失败明细 | 首 token 中位/P95 | 总耗时中位/P95 | 速度中位 | 峰值内存 |
|---|---|---|---|---|---|---|---|---|
| wordCard | 26.7% | 0% | — | — | 1.002 / 1.315 s | 3.10 / 3.81 s | 90.6 chars/s | 11 MB（仅 App 进程） |
| pronunciationFeedback | — | — | 93.3% | 引用输入英文词 2 | 1.012 / 1.403 s | 1.81 / 2.58 s | 60.2 chars/s | 11 MB |
| wordDrillFeedback | — | — | 80.0% | 引用输入英文词 6 | 1.180 / 1.384 s | 1.49 / 2.20 s | 47.9 chars/s | 11 MB |

Apple 候选的两处口径差异，读数据时必须注意（JSON 里每条 sample 的 `speedUnit` 已经写明单位）：

- FoundationModels 不暴露 token 数，所以 `speed`/`speedMedian` 是**字符/秒**（`chars/s`），不是 tokens/s；
- 推理在系统进程里跑，本进程的 `phys_footprint` 只有约 11 MB，**不代表模型内存**；`coldLoadSeconds` 也只量了建 session 的时间。

### 对照（LM Studio `google/gemma-4-26b-a4b-qat`）：未产出

LM Studio 在 `127.0.0.1:1234` 上运行，但新版要求 `Authorization: Bearer <LM API token>`；不带 token 时返回：

```
HTTP 401 {"error":{"message":"An LM Studio API token is required to make requests to this server, ...","code":"invalid_api_key"}}
```

执行端没有该 token（`launchctl getenv LM_API_TOKEN` 与 shell 环境都是空），也没有去读 Keychain、没有改 LM Studio 的任何设置。所以 `OD-0-data/reference-*.json` 三个文件里只有 `loadError`：

```
LM Studio 需要 API token：环境变量 ISC_EVAL_LM_API_TOKEN 未设置
```

工具支持这条路：设置 `ISC_EVAL_LM_API_TOKEN` 后执行
`OnDeviceEval --run-all --candidates reference --output-dir docs/handoffs/OD-0-data`，即可补齐同样 90 条的对照数据。

## 自动检查的定义（`Sources/Checks.swift`）

- wordCard：一次通过率 = `LLMClient.parseWordCard` 首次不抛错；干净率 = 通过后 `syllables` 与 `examples` 都没被 `WordCard.validated` 清空。
- 两个文字任务逐条检查：含中文（有汉字）；句数 ≤ 3（`pronunciationFeedback` 按非空行「条」数，单段时退回句数）；至少引用一个输入里出现的英文词（词边界、忽略大小写）；不含 `#`、`*`、反引号；不含分数/百分比（`数字+分`、`数字+%`、`数字/数字`、「分数」「百分比」）；不含「口音」或 `accent`。
- 报告里的通过率 = 该任务 30 条全部检查都过的比例；`failedChecks` 里是各条检查的失败次数。

## 实际运行的命令和结果

工具构建：

```bash
cd tools/ondevice-eval
xcodegen generate
xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-0/dd.noindex build
# → ** BUILD SUCCEEDED **

xcodebuild -scheme OnDeviceEval-iOS -destination 'generic/platform=iOS' -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-0/dd.noindex CODE_SIGNING_ALLOWED=NO build
# → ** BUILD SUCCEEDED **（未签名，见下）
```

`-skipMacroValidation` 是必须的：`mlx-swift-lm` 用 Swift 宏（`MLXHuggingFaceMacros`），不加该参数会报
`Macro "MLXHuggingFaceMacros" from package "mlx-swift-lm" must be enabled before it can be used`。

不加 `CODE_SIGNING_ALLOWED=NO` 时 iOS 构建失败，原因是签名配置而不是代码：

```
error: Provisioning profile "iOS Team Provisioning Profile: *" doesn't include the Increased Memory Limit capability.
error: Provisioning profile "iOS Team Provisioning Profile: *" doesn't include the com.apple.developer.kernel.increased-memory-limit entitlement.
```

即：`Support/iOS.entitlements` 里的 `com.apple.developer.kernel.increased-memory-limit` 需要开发者账号给 App ID 打开该 capability。阶段 B 装真机前必须先做这一步。

下载与运行（每步都实际执行）：

```bash
tools/ondevice-eval/download-models.sh ~/Project-work/isc-OD-0/models   # PARTS=16 分段并行
OnDeviceEval --run-all --models-dir ~/Project-work/isc-OD-0/models \
  --candidates gemma-4-e2b-it-4bit --output-dir docs/handoffs/OD-0-data
OnDeviceEval --run-all --models-dir ~/Project-work/isc-OD-0/models \
  --candidates gemma-4-e4b-it-4bit --output-dir docs/handoffs/OD-0-data
OnDeviceEval --run-all --models-dir ~/Project-work/isc-OD-0/models \
  --candidates qwen3.5-4b-4bit --output-dir docs/handoffs/OD-0-data
OnDeviceEval --run-all --models-dir ~/Project-work/isc-OD-0/models \
  --candidates apple-foundation-models --output-dir docs/handoffs/OD-0-data
OnDeviceEval --run-all --models-dir ~/Project-work/isc-OD-0/models \
  --candidates reference --output-dir docs/handoffs/OD-0-data
```

结果：4 个候选 × 3 任务 × 30 条全部跑完，`sample` 错误数为 0；`OD-0-data/` 里 15 个 JSON，共 692 KB。

开发过程中修掉的问题（都记在这里，避免审核时以为是未测）：

- 首次 macOS 构建因宏校验失败 → 加 `-skipMacroValidation`；
- `InterviewModels.swift` 依赖 `DocumentTextImporter` → 把 `Services/DocumentTextImporter.swift` 也按路径加进评测工程；
- `EvalRunner` 里嵌套闭包误用 `$0` → 改成显式参数；
- iOS 目标用了 `homeDirectoryForCurrentUser`（iOS 不可用）→ 用 `#if os(macOS)` 分支；
- 无头模式最初挂在 SwiftUI `.task` 上，进程不退出也不产出 → 改成 `@main enum EvalMain` 在进入 SwiftUI 前接管 `--run-all`，主线程跑 RunLoop 泵；
- 下载最初单连接约 1.5 MB/s → 改成分段并行（`part0…part15` + 校验大小），并发现两个下载进程同时写同一批 part 文件会互相污染，已清理后单进程重跑。

## 未验证的部分

- **iPhone 上的峰值内存、首 token 延迟、发热都没测**（阶段 B）。iOS 目标只验证了能构建，而且是在 `CODE_SIGNING_ALLOWED=NO` 下构建的，未装到任何设备。
- **MLX 在 iOS 上能否真正运行未验证**。按交接文档不使用模拟器（模拟器无可用 Metal GPU 路径），报告里也没有任何模拟器数字。
- **iPhone 4 GB 内存上限无法从 Mac 的数据推断**；E4B 在 Mac 上 `phys_footprint` 峰值 4.19 GB，只能作为阶段 B 的重点观察项，不是结论。
- **Apple Foundation Models 的内存与 token 速度口径不可比**（推理在系统进程，App 进程只占约 11 MB；没有 token 计数，只有字符/秒）。
- **LM Studio 对照数据未产出**（需要 `LM_API_TOKEN`）。
- 自动检查里的「句数/条数」是启发式（标点、非空行），没有人工逐条核对 180 条输出；原始输出都在 `OD-0-data`，审核可抽查。

## 遗留问题

- **对照数据缺**：`reference-*.json` 只有 `loadError`。需要 Fred/审核方提供 LM Studio 的 API token（`ISC_EVAL_LM_API_TOKEN`），再跑一次 `--candidates reference` 即可补齐，不需要改工具。
- **阶段 B 的前置条件**：iOS 真机安装需要先给 App ID 打开 Increased Memory Limit capability，否则签名过不去；这一步执行端做不了。
- **Apple 候选的口径**：`speed` 是字符/秒、内存只覆盖 App 进程，已在 `speedUnit` 和报告里写明；若阶段 B 要看 Apple 的真实内存，只能靠 Instruments/系统工具另测，App 进程内测不到。
- **干净率与检查通过率的差异**（E2B wordCard 干净率 60%、E2B wordDrill 检查通过率 66.7%、E4B wordCard JSON 合法率 96.7%、Apple wordCard 合法率 26.7%）是模型表现差异，不是工具异常；本任务按规格不选型，结论留给审核方。
- `tools/ondevice-eval/OnDeviceEval.xcodeproj/` 是 `xcodegen generate` 的生成物，未手改；根目录的工程是提交进仓库的，是否把这个也提交由审核方决定。

## 下一个角色

Claude 主会话审核 `docs/handoffs/OD-0-review.md`。阶段 A 的结果已齐；阶段 B（iPhone 内存、首 token、发热）需要审核方在看完本报告后向 Fred 提出理由，Fred 同意后再装真机。

## 构建清理

- 删除（先打印后删除）：`/Users/fredcu/Project-work/isc-OD-0/dd.noindex`（2.3 GB）。
- `~/Project-work/isc-OD-0/models/` **保留**（11.02 GB，阶段 B 要用）。
- `mdfind` 之后：`InterviewSpeakingCoach*` 只剩 `/Applications/InterviewSpeakingCoach.app`（Fred 在用，未删）；`OnDeviceEval*` 无残留副本。
- `~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-gapxmkpigihosjgxsdfixdgrlazx` 未删：`pgrep -x Xcode` 有输出（Xcode 正在运行）。
