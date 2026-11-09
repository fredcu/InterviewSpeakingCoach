# ondevice-eval (OD-3)

端侧模型筛选与评分（`evaluate`）可行性测试的工具。只出数据，不改产品代码；产品 App 不引用这里的任何文件。

## 候选（13 个，3.2）

| id | 来源 | revision | 体积 | 许可 |
|---|---|---|---|---|
| `gemma-4-e4b-it-qat-mobile` | `mlx-community/gemma-4-E4B-it-qat-mobile` | `6598205…` | 3.46 GB | gemma |
| `gemma-4-e2b-it-4bit` | `mlx-community/gemma-4-e2b-it-4bit` | `2387675…` | 3.55 GB | gemma |
| `gemma-4-e2b-it-qat-mobile` | `mlx-community/gemma-4-E2B-it-qat-mobile` | `0548ff6…` | 2.40 GB | gemma |
| `qwen3.5-4b-4bit` | `mlx-community/Qwen3.5-4B-4bit` | `0e7ffd5…` | 3.03 GB | apache-2.0 |
| `qwen3-4b-2507-4bit` | `mlx-community/Qwen3-4B-Instruct-2507-4bit` | `50d4277…` | 2.26 GB | apache-2.0 |
| `qwen3.5-2b-4bit` | `mlx-community/Qwen3.5-2B-4bit` | `674aaa7…` | 1.72 GB | apache-2.0 |
| `lfm2.5-2.6b-4bit` | `mlx-community/LFM2.5-2.6B-4bit` | `72a0822…` | 1.52 GB | lfm1.0 |
| `ministral-3-3b-4bit` | `mlx-community/Ministral-3-3B-Instruct-2512-4bit` | `a962dcb…` | 2.75 GB | apache-2.0 |
| `phi-4-mini-4bit` | `mlx-community/Phi-4-mini-instruct-4bit` | `ac1c269…` | 2.16 GB | mit |
| `granite-4.1-3b-4bit` | `mlx-community/granite-4.1-3b-4bit` | `b1b476b…` | 2.13 GB | apache-2.0 |
| `smollm3-3b-4bit` | `mlx-community/SmolLM3-3B-4bit` | `d3a7e05…` | 1.73 GB | apache-2.0 |
| `ternary-bonsai-8b-2bit` | `prism-ml/Ternary-Bonsai-8B-mlx-2bit` | `9260b24…` | 2.30 GB | apache-2.0 |
| `ternary-bonsai-4b-2bit` | `prism-ml/Ternary-Bonsai-4B-mlx-2bit` | `e1374ad…` | 1.13 GB | apache-2.0 |

完整 revision 在 `Sources/Candidates.swift`。

## 任务与阶段

- **阶段 A**（轻量任务）：`wordCard`、`pronunciationFeedback`、`wordDrillFeedback`，各 30 条 fixtures，先预热 1 条。
- **阶段 B**（评分）：`evaluate`，30 条 fixtures，每条跑 2 次，输出上限 1200 token。进入条件见 `Sources/Stages.swift`（`wordCard` 一次通过率 ≥ 95%，两个文字任务检查通过率 ≥ 90%；3 个指定候选无条件进入）。
- **阶段 C**（3.10 降成本对照）：V1 前缀缓存、V2 摘要、V3 精简输出、V4 KV 缓存量化，只用 15 条（10 条最长 + 5 条普通）。

提示词与解析直接编译产品源文件（`../../Services/LLMClient.swift` 等，见 `project.yml`），不复制：`LLMClient.wordCardPrompt`、`LLMClient.evaluatePrompt`、`PromptLibrary.system(job:)`、`CoachReview`。

## 准备与运行

```bash
cd tools/ondevice-eval
xcodegen generate
xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-3/dd.noindex build
xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-3/dd.noindex test
```

`-skipMacroValidation` 是必须的：`mlx-swift-lm` 用 Swift 宏（`MLXHuggingFaceMacros`）。

流水线（下载一个、测完即删、同时只存两个目录、预下载下一个）：

```bash
OnDeviceEval --run-all --pipeline \
  --models-dir ~/Project-work/isc-OD-0/models \
  --output-dir ~/Project-work/isc-OD-3-data \
  --tasks wordCard,pronunciationFeedback,wordDrillFeedback,evaluate \
  --variants v1,v2,v3,v4
```

- 下载前跑 `df -h /`，低于 15 GB 停下；每次下载按 HF API 的 `lfs.sha256` 校验（无 LFS 的小文件只校验大小）。预下载时空间不足也立即结束整个流水线（`pipeline-summary.json` 的 `stopped`）。
- `models/` 下最多两个目录（正在测的 + 正在下载的），`Sources/ModelStore.swift` 强制检查；某个候选自己的下载失败后，它的半成品目录按同一删除规则删掉。
- 每条 `evaluate` sample 记 `downloadInProgress`，报告里分开给有下载/无下载的首 token 中位数；这个值问的是下载器本身（`ModelStore.isDownloading`），预下载一结束就是 false。

不用流水线、只用本地已下载的模型（冒烟）：

```bash
OnDeviceEval --run-all --models-dir ~/Project-work/isc-OD-0/models \
  --candidates qwen3.5-4b-4bit \
  --tasks wordCard,pronunciationFeedback,wordDrillFeedback,evaluate --limit 3 --evaluate-ids 1,4 --runs 2 \
  --output-dir ~/Project-work/isc-OD-3a/smoke
```

其它参数：`--candidates id1,id2`、`--limit N`（每个任务取前 N 条）、`--evaluate-ids 1,4`、`--runs N`（`evaluate` 重复次数，默认 2）、`--variants v1,v2,v3,v4`、`--variant-limit N`、`--pipeline`、`--models-dir`、`--output-dir`。

输出文件：`<候选>-<任务>.json`、`<候选>-evaluate.json`、`<候选>-v1.json` / `-v2` / `-v3` / `-v4-kv8` / `-v4-kv4`、`pipeline-summary.json`（阶段的进入判定、C 阶段排名、下载与删除记录）。

V1（前缀缓存）的读法：

- 每条记 `fullPromptTokens`（共享前缀 + 送给 `generate` 的剩余 token）与 `suffixTokens`（库报告的剩余 token 数）；摘要里的 `promptTokensMedian` 用 `fullPromptTokens`。
- 温度 0 的 5 条各跑三条路径：有缓存、无缓存、无缓存再跑一次。`matchesColdAtTemperatureZero` 是缓存路径对无缓存路径的逐字比较，`coldRepeatMatches` 是两次无缓存之间的比较——冷对冷不一致就说明分叉来自采样本身，不是缓存。

iOS 目标只构建：

```bash
xcodebuild -scheme OnDeviceEval-iOS -destination 'generic/platform=iOS' \
  -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-3/dd.noindex \
  CODE_SIGNING_ALLOWED=NO build
```
