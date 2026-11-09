# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

按下表做这一个任务。不做表外的事；规格没写到的地方先停下，在报告里说明，不要自行扩大范围。

| 任务 | 内容 | 完成报告 |
|---|---|---|
| OD-1 | 端侧模型：设置里的模型列表（Gemma 4 E4B、Qwen3.5 4B）、下载与删除、单词和发音三类请求在本机生成 | `docs/handoffs/OD-1-completed.md` |

已通过任务的状态：

| 任务 | 状态 | 审核 |
|---|---|---|
| PV-1 | 已通过 | `docs/handoffs/PV-1-review.md` |
| TK-1 | 已通过 | `docs/handoffs/TK-1-review.md` |
| OD-0 | 阶段 A 已通过。Fred 2026-11-09 决定：跳过 LM Studio 对照数据（他没有 token）；阶段 B 待定 | `docs/handoffs/OD-0-review.md` |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1、QS-1、PH-1、BR-1、WD-1、WD-2、WD-3、PV-1、TK-1（审核见 `docs/handoffs/<任务>-review.md`）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 只允许出现 `next-execute-prompt.md`（审核方刚写的，尚未提交），以及本批里前面任务的改动（审核通过后才由审核方提交，所以做第 2、3 个任务时状态里会有前一个任务的文件，这是预期的）；其余路径出现就停下，报告实际输出，不要自行修正。该命令只看 `InterviewSpeakingCoach` 目录；上一级仓库里兄弟项目（`Depthrift` 等）的改动不在其中，也不是你的，别动。
3. 临时目录：`~/Project-work/isc-<任务编号>/`。

### 1.2 不做
- 不提交、不推送、不建分支或 worktree、不 `git reset` / `git clean` / `git add -A`。
- 不装真机、不改 LM Studio 设置、不碰兄弟项目。
- 只改任务里"允许改动的路径"；超出时先停下，在报告里说明理由。
- 改了 `project.yml` 或增删文件后运行 `xcodegen generate`，不手改 `project.pbxproj`。

### 1.3 构建清理
按 `AGENTS.md`「构建产物」：
- 每次 `xcodebuild` 传 `-derivedDataPath ~/Project-work/isc-<任务编号>/dd.noindex`；结束时先打印完整字面路径，再删除该路径。
- 运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删除列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删；`/Applications/InterviewSpeakingCoach.app` 是 Fred 在用的，不删）。再跑一次，报告删了几个、共多大。

### 1.4 完成报告
- 写到上表"完成报告"一栏的路径，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
- 不要改本文件；任务状态由审核方更新。
- 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
- 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。

### 1.5 UI 文案
不加不必要的副标题、说明行、提示文字，用分组、顺序、排版说明（`AGENTS.md`「UI 文案」）。下面规格里列出的文字就是全部文字；要多加一行，先想排版能不能解决。

---

## 2. OD-1：端侧模型（列表、下载、本机生成）

### 2.0 开工前先清理（Fred 2026-11-09 要求）
OD-0 测试留下的模型文件占 11 GB，先删，再开始写代码。按顺序：
1. 打印并核对要删的路径：`/Users/fredcu/Project-work/isc-OD-0`（里面是 `models/`，含 Gemma 4 E2B、Gemma 4 E4B、Qwen3.5 4B 三个目录）。用 `du -sh` 记下大小。
2. 对这个**字面路径**执行 `rm -rf`（不要用命令替换）。
3. 只删这一处。`~/Project-work/` 下其他 `isc-*` 目录是更早任务的证据，不动；仓库里的 `tools/ondevice-eval/` 和 `docs/handoffs/OD-0-data/` 是交付物，不动。
4. 按 1.3 再跑一次 `mdfind`，`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删。
5. 在完成报告里写：删了什么、多大、`mdfind` 结果。

### 2.1 目标
Fred 2026-11-09 的决定：
- 端侧列表里放两个模型：**Gemma 4 E4B** 和 **Qwen3.5 4B**（都是 MLX 4-bit，OD-0 已经选定的 repo id 和 revision，见下）。其他模型不放。
- 跳过 LM Studio 对照数据。
- 不做 Hugging Face 导入（原先和列表放在一起，拆到后面单独立项；本任务不碰）。

规则（Fred 2026-11-09）：
1. **模型不打包进 App**：安装包只含代码。端侧功能默认关闭；用户在列表里点「下载」才下载。
2. **只用 MLX 格式**，经 `mlx-swift-lm` 加载。不支持 GGUF / llama.cpp，不引入第二套推理库。Apple Foundation Models 不放进来（OD-0 里 wordCard 一次通过率 26.7%）。

端侧只服务三类轻量请求：`wordCard`、`pronunciationFeedback`、`wordDrillFeedback`。`firstQuestion`、`modelAnswer`、`evaluate` 一律仍走所选的 provider（本地 LM Studio 或 OpenAI），不变。

### 2.2 允许改动的路径
`project.yml`（只加 SwiftPM 依赖）、`Services/OnDeviceCatalog.swift`（新）、`Services/OnDeviceStore.swift`（新，下载与磁盘）、`Services/OnDeviceEngine.swift`（新，MLX 推理）、`ViewModels/OnDeviceModels.swift`（新，给界面用的状态）、`Services/LLMClient.swift`（只加接线）、`Services/AppSettings.swift`（只加一个设置）、`Views/SettingsView.swift`、`App/` 下的入口文件（只加启动时的一行接线和后台/内存警告处理）、`Tests/OnDeviceTests.swift`（新）、`docs/ARCHITECTURE.md`（加一小节）、`docs/handoffs/OD-1-completed.md`。**不要改** `tools/ondevice-eval/`，也不要改 `Support/*.entitlements` 和 `Support/*-Info.plist`（若发现必须改，停下来在报告里说明）。新增文件后运行 `xcodegen generate`。

**重要约束：** `tools/ondevice-eval` 会直接编译 `Services/LLMClient.swift`、`Services/AppSettings.swift`、`Services/UsageLog.swift`。这三个文件里**不能出现**对新增文件里类型的引用，也不能 `import MLX*`；否则评测工程编译不过。验收里要重新编译评测工程。

### 2.3 依赖
`project.yml` 里给两个应用目标（macOS、iOS）加和 `tools/ondevice-eval/project.yml` 同样的包与版本：`mlx-swift-lm` `exactVersion: 3.32.3`（`MLXLLM`、`MLXLMCommon`、`MLXHuggingFace`）、`swift-huggingface`（`HuggingFace`）、`swift-transformers`（`Tokenizers`）。MLX 用了 Swift 宏，所有 `xcodebuild` 命令都要加 `-skipMacroValidation`；报告里提醒 Fred：他第一次在 Xcode 里打开工程时要点一次「信任并启用」宏。

### 2.4 目录（`OnDeviceCatalog.swift`）
静态数组，两项，字段：`id`、`displayName`、`repoID`、`revision`、`directoryName`、`supportsThinkingToggle`、`downloadBytes`、`minPhysicalMemory`。

| id | displayName | repoID | revision | thinking 开关 | 最低设备内存（暂定） |
|---|---|---|---|---|---|
| `gemma-4-e4b-it-4bit` | Gemma 4 E4B | `mlx-community/gemma-4-e4b-it-4bit` | `475b9088d29754a3379866cf5aeb6b41acd313c2` | 否 | 7 GiB |
| `qwen3.5-4b-4bit` | Qwen3.5 4B | `mlx-community/Qwen3.5-4B-4bit` | `0e7ffd5c629ef7719d4cbc04069232580bfa9d9c` | 是 | 5 GiB |

- `downloadBytes`：开工时请求 `https://huggingface.co/api/models/<repoID>/revision/<revision>?blobs=true`，把要下载的文件大小相加得到，写进代码。要下载的文件 = 清单里除 `.gitattributes`、`README.md`、以 `.` 开头的文件之外的全部。
- 最低设备内存是审核方按 OD-0 的 Mac 峰值（E4B 4.18 GiB、Qwen 2.53 GiB）的约 1.7–2 倍暂定的，阶段 B 在 iPhone 上实测后再改，**不要自己调**。用 `ProcessInfo.processInfo.physicalMemory` 比较。
- 测试保证：id 唯一；revision 是 40 位十六进制；directoryName 不含 `/` 和 `..`。

### 2.5 下载与磁盘（`OnDeviceStore.swift`）
- 位置：Application Support 下 `InterviewSpeakingCoach/Models/<directoryName>/`。`Models` 目录设置 `isExcludedFromBackup = true`。
- 来源只有 `https://huggingface.co/<repoID>/resolve/<revision>/<file>`（固定 revision，不用 `main`）；拒绝任何非 https 的 URL；不带任何 token。
- 文件清单、大小、sha256 来自 2.4 里那个 API（`siblings[].size`、`siblings[].lfs.sha256`）。每个文件下载到临时文件，大小对且（有 sha256 的）sha256 对，才移动到目标目录。sha256 用 CryptoKit 分块计算，不要整个读进内存。
- 全部文件完成后写标记文件 `.complete`（内容为 revision）。**以 `.complete` 为"已下载"的唯一依据**；目录存在但没有标记 = 未完成。
- 重新开始下载时，已经校验通过的文件跳过，不重下。下载中断（断网、取消、应用被杀）不留下假的"已完成"。不做断点续传、不做后台下载（应用挂起则下载暂停，这是已知限制，写进报告）。
- 开始下载前检查，不通过就不下载并给出原因（界面文字见 2.7）：
  - 设备内存 ≥ `minPhysicalMemory`；
  - 可用存储（`volumeAvailableCapacityForImportantUsage`）≥ `downloadBytes` × 1.1。
- iOS 上若当前网络是蜂窝或低数据模式（`NWPathMonitor` 的 `isExpensive`/`isConstrained`），下载前需要用户确认（2.7）。macOS 不需要。
- 删除：只删 `Models/<directoryName>/`。路径必须由目录项的 `directoryName` 拼出，不接受外部字符串；删除前确认结果路径在 `Models` 目录之内。
- 这一层不 import MLX。

### 2.6 推理（`OnDeviceEngine.swift`）与接线
- 加载与生成沿用 `tools/ondevice-eval/Sources/MLXBackend.swift` 的做法（参考，不要 import 那个目录）：`loadModelContainer(from:using: #huggingFaceTokenizerLoader())`；每个请求新建 `ChatSession`（空 KV 缓存）；温度 0.35、输出上限 600 token；`supportsThinkingToggle` 为真时传 `enable_thinking: false`。
- 用一个 `actor` 持有已加载的模型。懒加载（第一次用到时才加载）；换了模型 id 就先释放旧的。收到 iOS 内存警告、或应用进入后台时释放模型；macOS 只在换模型和删除时释放。
- `LLMClient.swift` 里只加这几样（不 import 任何 MLX 或新文件的类型）：
  - `typealias OnDeviceGenerator = @Sendable (_ modelID: String, _ system: String, _ user: String) async throws -> String`；
  - `enum OnDeviceHook { static var generator: OnDeviceGenerator? }`；
  - `LLMTask` 加 `var isLight: Bool`（三类轻量请求为真）；
  - `LLMConfiguration` 加 `onDeviceModelID: String`（空表示关闭），`init(from:)` 从设置取；
  - `LLMClient.init` 加参数 `onDevice: OnDeviceGenerator? = OnDeviceHook.generator`；
  - `complete(...)` 开头：若 `task.isLight`、`onDeviceModelID` 非空、`onDevice` 非 nil，则直接返回 `onDevice(...)` 的结果，**不发任何网络请求，不写 `UsageLog`**。其余路径不变。
- 端侧失败（模型文件缺失、加载失败、生成出错）时抛 `LLMError.serverError("端侧模型不可用：<原因>")`。**不静默回退到 LM Studio 或 OpenAI**（回退会把内容悄悄发出设备）。
- 应用启动时（`App/` 入口）把 `OnDeviceHook.generator` 指向 `OnDeviceEngine` 的实例方法。
- `AppSettings` 加 `onDeviceModelID`（UserDefaults，默认空 = 关闭）。选中的模型被删除时，同时清空这个设置。启动时若设置里的 id 不在目录里、或没有 `.complete`，清空它。

### 2.7 设置界面
在 `SettingsView` 里「模型服务」分组**之后**加一个分组，标题「端侧模型（单词与发音）」。标题已经说明范围，除下面列出的文字外不加任何说明行。
- 每个目录项一行：左边模型名，名字下面一行小字是下载大小（如「4.8 GB」）；右边按状态：
  - 未下载：按钮「下载」；
  - 下载中：进度条（`ProgressView(value:)`）和按钮「取消」；
  - 已下载：一个开关（开 = 选中该模型；同一时间只能选中一个，开一个会关掉另一个）和按钮「删除」；
  - 不允许下载（内存或存储不够）：行变灰，右侧文字「内存不足」或「存储不足」，没有「下载」按钮。
- 失败（网络、校验）：该行下面显示一行红色小字，内容是错误原因，下一次点「下载」时清除。
- 蜂窝确认框（仅 iOS）：标题「使用蜂窝网络下载？」，正文「需要下载 {大小}。」，按钮「下载」「取消」。
- 没有选中任何模型 = 端侧功能关闭，不需要单独的总开关。

### 2.8 不做
HF 导入、其他模型、Apple Foundation Models、GGUF、后台下载、断点续传、静默回退、`increased-memory-limit` 权限（需要 Fred 先在开发者账号打开该 capability，否则 iOS 签名失败；这一步由审核方和 Fred 后面单独处理）、费用或用量统计、真机安装、改 `tools/ondevice-eval/`。

### 2.9 测试（`Tests/OnDeviceTests.swift`，不访问真实网络，不加载真实模型）
1. 目录：id 唯一、revision 40 位十六进制、directoryName 安全。
2. 门槛：纯函数 `OnDeviceGate.check(model:physicalMemory:freeBytes:)`，覆盖通过、内存不足、存储不足三种。
3. 下载（`URLProtocol` 桩 + 临时目录）：
   - 全部文件正确 → 生成 `.complete`；
   - 大小不对或 sha256 不对 → 失败，没有 `.complete`，且错误文件不留在目标目录；
   - 重新开始时已校验的文件被跳过（桩统计请求数）；
   - 拒绝 `http://` 的文件地址；
   - 删除后目录消失，且尝试删 `Models` 之外的路径被拒绝。
4. 路由（给 `LLMClient` 传桩 `onDevice`）：三类轻量请求 + 已选模型 → 走桩，**网络桩收到 0 个请求**，`UsageLog` 不增加；三类重请求 → 照旧走网络；`onDeviceModelID` 为空 → 轻量请求照旧走网络；桩抛错 → 抛出 `端侧模型不可用`，且网络桩仍是 0 个请求。
5. 设置：被选中的模型删除后 `onDeviceModelID` 被清空；启动时 id 失效被清空。
6. 已有测试（108 条）保持通过。
7. 真实模型冒烟（不进默认测试集）：加一个测试 `OnDeviceSmokeTests`，只有设置了环境变量 `ISC_ONDEVICE_SMOKE_DIR`（一个已下载好的模型目录）和 `ISC_ONDEVICE_SMOKE_ID` 才运行，否则 `XCTSkip`。它用 `OnDeviceEngine` 对 `wordCard`（词 `replenishment`）生成一次，断言 `LLMClient.parseWordCard` 不抛错。若 MLX 在 XCTest 宿主里跑不起来，不要硬凑：把原始错误写进报告，改用下面 2.10 的手动冒烟。

### 2.10 验收
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex test` 全部通过。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex build` 成功（不加任何签名绕过参数；若因签名失败，原样写进报告，不要改权限文件）。
- 评测工程仍能编译：在 `tools/ondevice-eval` 里 `xcodegen generate` 后 `xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1/dd.noindex build` 成功。注意 `xcodegen generate` 会改写 `tools/ondevice-eval/OnDeviceEval.xcodeproj`，生成物如有变化，报告里说明；若没有变化则无需处理。
- **Mac 上端到端冒烟（必做）**：用产品自己的下载器把 **Qwen3.5 4B** 下载到 `~/Project-work/isc-OD-1/smoke/`（或通过 2.9 第 7 条的环境变量；用 Qwen 因为它最小，2.9 GB），然后实际生成一次 `wordCard`，在报告里贴出：下载耗时与平均速度、sha256 校验通过、生成结果能被 `parseWordCard` 解析、网络没有为这次生成发出请求（抓不到就写没抓到）。冒烟完成后**删除** `~/Project-work/isc-OD-1/smoke/`（先打印字面路径）。
- 不在真机上装；报告的「未验证」必须写明：iOS 上的下载、加载、内存、首 token 都没测；设置界面没在 iPhone 上看过；`increased-memory-limit` 权限没加。
- 构建清理按 1.3，另外在报告里写 `~/Project-work/isc-OD-1/` 清理后还剩什么。

---

## 3. 审核方备注（执行端不用管）
- **OD-2 预案（HF 导入，Fred 2026-11-09 要求过，OD-1 之后再写规格）**：输入 `owner/repo`，先请求 `https://huggingface.co/api/models/<id>` 看文件清单和大小。必须是 MLX 格式（`config.json`、`*.safetensors`、tokenizer 文件齐全）；`model_type` 要在所链接的 `mlx-swift-lm` 版本支持范围内；受限（需登录）仓库不支持；总大小超过内存门槛直接拒绝（iOS 因内存超限被系统杀掉无法捕获，必须在下载前拦）；只允许 `huggingface.co` 的 https，按 HF 给的 sha256 校验；启用前先跑一遍 OD-0 的自动检查，不过关不启用；显示许可证。导入的模型也只服务轻量任务。
- **OD-1 之后的待决事项**：(1) E4B 在 Mac 上峰值 4.18 GiB，没加 `increased-memory-limit` 权限时 iPhone 上可能被系统杀掉，且这种杀掉无法捕获。阶段 B 实测前，是否保留 E4B 这一项由审核方在审核 OD-1 时和 Fred 确认。(2) 需要 Fred 在开发者账号给 iOS App ID 打开 Increased Memory Limit capability，然后才能加权限、真机安装。(3) 下载速度：OD-0 时单连接约 1.5 MB/s，Qwen 2.9 GB 要约 30 分钟；OD-1 冒烟会给出产品下载器的真实速度，慢再另立项做分段并行。
- PV-1 已通过，但还需要 Fred 用真实 OpenAI key 试一次（模型 ID 由 Fred 填）；`temperature` 不发是我的保守选择，若 Fred 觉得输出太发散，再单独加。
- `earlier.suffix(5)` 已经只带最近 5 题，`max_tokens` 只是上限不是花费，所以都不动；等 PV-1 的用量日志有真实数据再决定要不要精简 `evaluate` 的历史。
- 旧备注：单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 旧备注：如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
