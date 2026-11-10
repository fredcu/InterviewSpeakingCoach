# OD-1b 完成报告

- **任务**：OD-1b，「本机」目录加 4 个现成的小体积 Gemma，并修下载器的子目录 bug
- **角色**：实现端（Fred 派发的外部执行端）
- **基线 HEAD**：`f62289f docs(interview-coach): handoff OD-1a, OD-1b (4 ready-made small Gemma MLX builds, Fred evaluates on iPhone), IM-1 (paste import, generate/save sample answers), JP-1 (multiple jobs with own JD, resume, questions)`（`main`）
- **审核**：Claude 主会话（未自签通过）

## 1. 改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```
 M InterviewSpeakingCoach/Services/OnDeviceCatalog.swift
 M InterviewSpeakingCoach/Services/OnDeviceStore.swift
 M InterviewSpeakingCoach/Tests/OnDeviceTests.swift
 M InterviewSpeakingCoach/docs/ARCHITECTURE.md
?? InterviewSpeakingCoach/docs/handoffs/OD-1a-completed.md
```

（报告写完后再跑一次会多出 `?? InterviewSpeakingCoach/docs/handoffs/OD-1b-completed.md`。`OnDeviceCatalog.swift`、`OnDeviceTests.swift`、`docs/ARCHITECTURE.md` 里也有 OD-1a 的改动，因为 OD-1a 尚未由审核方提交。）

1. `Services/OnDeviceCatalog.swift`
   - 在 `gemma-4-e2b-it-4bit` 后面依次插入 4 项：`gemma-4-e4b-text-mixed-3.4bpw`、`gemma-4-e4b-qat-oq3e-text`、`gemma-4-e4b-it-3bit`、`gemma-4-e2b-qat-phone`。`all` 现在 15 项，其余顺序不变，`thinking` 都是 `.none`。
   - `all` 上方注释改成如实描述：原 13 个候选里的 11 个，加 4 个现成的小体积 Gemma MLX 构建；并写明两个 `qat-mobile` 为什么去掉。
   - `displayName` 用的是「Gemma 4 E4B 3.4-bit」这类简短名字，不带「(MLX 4-bit)」。
2. `Services/OnDeviceStore.swift`（子目录 bug）
   - `download(_:progress:)` 的文件循环里，移动临时文件之前先对 `destination.deletingLastPathComponent()` 执行 `createDirectory(withIntermediateDirectories: true)`。
   - 原有的「目标路径必须在模型目录之内」检查位置不动，仍在建目录**之前**（先 `guard`，再建目录，再 `moveItem`）。
   - `isDownloadable` 未改：子目录里的 `README.md` 照样下载，`downloadBytes` 已算进去。
3. `Tests/OnDeviceTests.swift`
   - 目录测试改名 `testCatalogHasAllFifteenModels`：写死 15 组 id/repo/revision/directoryName（OD-1a 的 11 组 + 新 4 组），断言 `all.count == 15`、id 唯一数 15、4 个新 id 的 `downloadBytes` 与交接表数值相等、4 个新项紧跟 `gemma-4-e2b-it-4bit` 且顺序一致。
   - `OnDeviceStubProtocol` 的文件分支改为按 URL 路径后缀匹配清单名（原来只按 `lastPathComponent`，`eval/summary.json` 会匹配不到）。
   - 新增 `testDownloadCreatesSubdirectoriesAndSkipsThemOnSecondRun`：清单是 `config.json` + `eval/summary.json` → 下载成功（2 个），`<model>/eval/summary.json` 内容正确，写了 `.complete`；再下一次两个文件都跳过，桩的文件请求数不增加。
   - 新增 `testManifestPathsCannotEscapeTheModelDirectory`（见下面「第 1 次跑测试失败」）。
   - 已有测试全部保留，未删除。
4. `docs/ARCHITECTURE.md`：第 43 行改成 `15 fixed MLX repos`，并写明「11 of the OD-3 candidates plus 4 ready-made small Gemma builds（E4B 3.4-bit、E4B QAT 3-bit、E4B 3-bit、E2B QAT phone）」。
5. `tools/ondevice-eval/` 未改。

不需要 `xcodegen generate`（没有增删文件），`project.pbxproj` 未变。

## 2. `downloadBytes` 复核（开工时自己算一遍）

按 2.4 的规则（`siblings` 里除 `.gitattributes`、根目录 `README.md`、以 `.` 开头的文件外全部相加），从 `https://huggingface.co/api/models/<repoID>/revision/<revision>?blobs=true` 取数据：

```
RepublicOfKorokke/gemma-4-E4B-it-qat-q4_0-unquantized-oQ3e-text-fp16 9e155f30dcd1d948d0981a419be4a60d9e3b021a 3484881934
maglun/Gemma-4-E4B-it-Text-MLX-Mixed-3.40bpw 420d07cf551b6334f1f8b2cd2333d5c283add30b 3204936947
roman220220/gemma-4-E2B-it-qat-phone-mlx d7cdd65ea09c97c55856b8fcc238ef99e130ba19 3246488896
salohcin714/gemma-4-E4B-it-3bit-mlx 4e36ab66c9ef31a66c1a60af891354ca074bebfe 3298445510
```

4 个值和交接表完全一致，`sha` 也和指定 revision 一致，所以没有改值。maglun 的清单里确实有带 `/` 的文件（`eval/README.md`、`eval/summary.json`、`reference/chat_template.original.jinja.reference`），这就是本次要修的子目录 bug；roman220220 那份是 3 个分片 `model-0000x-of-00003.safetensors`，没有子目录。

## 3. 实际运行的命令和结果

### 3.1 第 1 次跑测试：1 个失败（我自己新写的测试写错了，产品代码没问题）

```
$ xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1b/dd.noindex test
/Users/fredcu/Project/InterviewSpeakingCoach/Tests/OnDeviceTests.swift:381: error: -[InterviewSpeakingCoachTests.OnDeviceTests testManifestPathsCannotEscapeTheModelDirectory] : failed - unexpected error emptyManifest
	 Executed 147 tests, with 1 test skipped and 1 failure (0 unexpected) in 1.689 (1.719) seconds
```

原因：`../x.json` 以 `.` 开头，`OnDeviceCatalog.isDownloadable` 把它当隐藏文件过滤掉了，清单变成空的，所以报的是 `emptyManifest` 而不是 `outsideModelsDirectory`。产品行为正确（照样拒绝、模型目录外不产生文件），错的是我的断言。改法：这个用例分成两段——只有 `../x.json` 时断言 `.emptyManifest`；再用 `config.json` + `a/../../x.json` 断言 `.outsideModelsDirectory`，两段都断言模型目录外没有文件、没有 `.complete`。

### 3.2 第 2 次跑测试：全部通过

```
$ xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1b/dd.noindex test
Test Suite 'All tests' passed at 2026-11-10 12:46:52.832.
	 Executed 147 tests, with 1 test skipped and 0 failures (0 unexpected) in 1.563 (1.594) seconds
** TEST SUCCEEDED **
```

通过 146，跳过 1（原有的可选真实模型冒烟测试 `testRealModelDownloadsAWordCardAndAnEvaluate`），失败 0。

### 3.3 iOS 构建

```
$ xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-OD-1b/dd.noindex build
** BUILD SUCCEEDED **
```

### 3.4 目录内容

```
$ grep -c 'OnDeviceModel(id:' Services/OnDeviceCatalog.swift
15
```

## 4. 构建清理（按 1.3）

```
$ du -sh /Users/fredcu/Project-work/isc-OD-1b/dd.noindex
2.5G	/Users/fredcu/Project-work/isc-OD-1b/dd.noindex
$ echo 'to delete: /Users/fredcu/Project-work/isc-OD-1b/dd.noindex'
to delete: /Users/fredcu/Project-work/isc-OD-1b/dd.noindex
$ rm -rf /Users/fredcu/Project-work/isc-OD-1b/dd.noindex
```

`mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 前后各一次，两次都只有：

```
/Applications/InterviewSpeakingCoach.app
```

不删（Fred 在用）。`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 未碰（`pgrep -x Xcode` 有输出，pid 3491）。**删除的构建副本：0 个，0 字节**；另删了本任务的 `dd.noindex`（2.5G）。

## 5. 未验证的部分（按要求，不在 Mac 上下载或运行这 4 个模型）

- 4 个模型能否在 mlx-swift-lm 3.32.3 下加载：**没测**。依据只有交接里的先前调查（`model_type` 是已注册的 `gemma4` / `gemma4_text`、chat template 默认不开 thinking）。
- 4 个模型在 iPhone 上的内存峰值、速度、首 token、输出质量：**都没测**，留给 Fred 在手机上逐个下载评测。
- 下载器改动只用 `URLProtocol` 桩 + 临时目录验证过；没有用真实的 maglun 仓库（3.2 GB）在 Mac 或手机上跑过整条下载流程。
- 真机未装。

## 6. 遗留问题

- `roman220220/gemma-4-E2B-it-qat-phone-mlx` 是 3 个分片 + `llmtray-banner.png`；分片本身没问题（下载器按清单逐个取），但如果这个模型的 `config.json` 在 3.32.3 下需要特殊处理，只有 Fred 在手机上试过才知道。
- maglun 仓库的 `reference/chat_template.original.jinja.reference` 会一起下载（`isDownloadable` 不改，`downloadBytes` 已算进去），占用可忽略。

## 7. 下一个角色

Claude 主会话审核，写 `docs/handoffs/OD-1b-review.md`。审核通过后由审核方装到 Fred 的 iPhone 上，由 Fred 逐个下载评测。

完成时间：12:49
