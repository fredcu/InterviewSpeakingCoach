# ondevice-eval (OD-0)

OD-0 的端侧模型实测工具。只出数据，不改产品代码；产品 App 不引用这里的任何文件。

## 候选

| id | 来源 | 类型 |
|---|---|---|
| `gemma-4-e2b-it-4bit` | `mlx-community/gemma-4-e2b-it-4bit` | MLX 4-bit |
| `gemma-4-e4b-it-4bit` | `mlx-community/gemma-4-e4b-it-4bit` | MLX 4-bit |
| `qwen3.5-4b-4bit` | `mlx-community/Qwen3.5-4B-4bit` | MLX 4-bit |
| `apple-foundation-models` | 系统自带 | FoundationModels |

repo id 与 revision 固定写在 `Sources/Candidates.swift`。

## 依赖

- `ml-explore/mlx-swift-lm` 3.32.3（`MLXLLM`、`MLXLMCommon`、`MLXHuggingFace`）
- `huggingface/swift-huggingface`、`huggingface/swift-transformers`（HuggingFace 下载器与 tokenizer 适配）

提示词与解析直接编译产品源文件（`../../Services/LLMClient.swift` 等，见 `project.yml`），不复制。

## 准备与运行

```bash
cd tools/ondevice-eval
./download-models.sh                       # -> ~/Project-work/isc-OD-0/models
xcodegen generate
xcodebuild -scheme OnDeviceEval-macOS -skipMacroValidation \
  -derivedDataPath ~/Project-work/isc-OD-0/dd.noindex build
```

`-skipMacroValidation` 是必须的：`mlx-swift-lm` 用 Swift 宏（`MLXHuggingFaceMacros`），Xcode 默认拦截未信任的宏包。

GUI：打开 App，点「运行」，结果列表显示进度；每次运行把每个候选每个任务的 JSON 写到应用 Documents。

无头：

```bash
./build/…/OnDeviceEval.app/Contents/MacOS/OnDeviceEval \
  --run-all --models-dir ~/Project-work/isc-OD-0/models --output-dir /path/to/out
```

参数：`--candidates id1,id2` 只跑部分候选。

对照候选 `reference` 需要 LM Studio 的 API token，经环境变量传入（不写入文件）：

```bash
ISC_EVAL_LM_API_TOKEN=... \
  ./build/…/OnDeviceEval.app/Contents/MacOS/OnDeviceEval --run-all
```

它只请求 `http://127.0.0.1:1234/v1`，不改 LM Studio 的任何设置；模型是 `google/gemma-4-26b-a4b-qat`。输出文件为 `reference-<任务>.json`。

iOS 目标只构建：

```bash
xcodebuild -scheme OnDeviceEval-iOS -destination 'generic/platform=iOS' \
  -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-0/dd.noindex \
  CODE_SIGNING_ALLOWED=NO build
```

`CODE_SIGNING_ALLOWED=NO` 是因为 `com.apple.developer.kernel.increased-memory-limit` 需要带该 capability 的 provisioning profile；阶段 B 装真机时，需要先在开发者账号里给 App ID 打开 Increased Memory Limit，再用自动签名构建。

## 指标

- 生成参数：温度 0.35，输出上限 600 token。Qwen3.5 通过 chat template 的 `enable_thinking: false` 关闭 thinking；Gemma 4 的模板没有 thinking 开关，Apple Foundation Models 也不暴露该开关。
- 每个任务先跑一条预热丢弃，再跑 30 条。
- 速度：首 token 延迟、总耗时（中位数与 P95）、每秒 token（`GenerateCompletionInfo` 的 `generationTokenCount / generateTime`）；冷启动加载时间单独记。
- 内存：`phys_footprint`（采样点为每次请求结束），iOS 另记 `os_proc_available_memory()`。
- 结果写到 `<候选>-<任务>.json`：逐条 `systemPrompt`、`userPrompt`、原始 `output`、自动检查、耗时、`promptTokens`/`completionTokens`、`speed` + `speedUnit`、内存。

口径差异：

- MLX 候选的 `speed` 是 tokens/s（`GenerateCompletionInfo.generationTokenCount ÷ 总耗时`）。
- Apple Foundation Models 不暴露 token 数，`speed` 是字符/秒，`speedUnit` 里写明 `chars/s`；它的推理在系统进程里跑，本进程 `phys_footprint` 只有约 11 MB，不代表模型内存。
- `ttftSeconds` 是首个非空 chunk 的到达时间；`totalSeconds` 含 prefill。
