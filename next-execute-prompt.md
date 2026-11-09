# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

按下表**顺序**做三个任务，每个任务单独写一份完成报告。前一个的报告写完后才开始下一个。不做表外的事；规格没写到的地方先停下，在报告里说明，不要自行扩大范围。

| 顺序 | 任务 | 内容 | 完成报告 |
|---|---|---|---|
| 1 | EN-1 | 模型输出的反馈全部改成英文（单词卡提示、发音反馈、单词练习反馈、评分点评） | `docs/handoffs/EN-1-completed.md` |
| 2 | L10N-1 | 界面中英双语，设置里可选「跟随系统 / 中文 / English」 | `docs/handoffs/L10N-1-completed.md` |
| 3 | OD-3 | 端侧模型筛选：13 个能装进 iPhone 17 Pro Max 的 MLX 模型，先测单词和发音三类轻量任务，再测评分（`evaluate`），最后对前两名做降低成本的对照（只出工具和数据） | `docs/handoffs/OD-3-completed.md` |

OD-1（第 2 节）**暂停**：端侧模型列表要等 OD-3 审核后由审核方和 Fred 确定，确定前不要开始 OD-1。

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

### 2.0 开工前先确认清理
OD-3 结束时应已删除 `/Users/fredcu/Project-work/isc-OD-0`。开工前确认它不存在；若还在，先打印字面路径和 `du -sh`，再 `rm -rf` 这个字面路径，报告里写明。按 1.3 跑一次 `mdfind`。

### 2.1 目标
Fred 2026-11-09 的决定：
- 端侧列表：Fred 最初定了 Gemma 4 E4B 和 Qwen3.5 4B；审核方调研后认为 E4B 普通版装不进 iPhone 的单 App 内存上限，**列表等 OD-3 审核后重新确定**，审核方会改写 2.4 的表。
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

## 3. OD-3：端侧模型筛选与评分（`evaluate`）可行性测试

### 3.1 目标
Fred 2026-11-09 要求：评分能不能在端侧做，并且在更多端侧模型里选出合适的。目标设备是 Fred 的 **iPhone 17 Pro Max**（12 GB 内存）。

「端侧模型」在本任务里的定义（审核方定，候选都已按此核对过）：
1. 厂商定位为小模型 / 端侧模型（**不要求中文能力**：Fred 2026-11-09 确认这是英语发音和面试 App，EN-1 之后模型输出全是英文），稠密 ≤ 4B 或端侧专用架构；
2. **装得进单个 App 的内存上限**：有开发者实测 iPhone 17 Pro Max 每个 App 约 6 GB，加 `increased-memory-limit` 也不变。所以权重文件 ≤ 约 3.5 GB，给长提示的 KV 缓存和运行时留 ≥ 2 GB；
3. MLX 格式，`model_type` 在 `mlx-swift-lm` 3.32.3 支持列表里，不需要登录；

`evaluate` 和 OD-0 的三个轻量任务不同：system 带完整 JD 和简历（各最多 9000 字符），user 带最近 5 题历史，输出是 11 个字段的严格 JSON，含 4–6 个分数、语法问题列表（`quote` 必须是转写原文的子串）、英文点评、建议回答、下一个问题。

本任务**只出工具和数据，不做选型结论**。

### 3.2 候选与分阶段
**开工前**：确认 `~/Project-work/isc-OD-0/models/` 下只剩 `Qwen3.5-4B-4bit`（它也按流水线规则测完即删）（审核方 2026-11-09 已删掉 Gemma 4 E2B 和 E4B 普通版，Fred 要求腾空间）。多出别的目录就停下报告，不要删。

候选（13 个；revision 固定，不用 `main`；体积为仓库里 safetensors 的大小，审核方 2026-11-09 从 HF API 读取）：

| id | repo | revision | 体积 |
|---|---|---|---|
| `gemma-4-e4b-it-qat-mobile` | `mlx-community/gemma-4-E4B-it-qat-mobile` | `659820526b0c35dc548eca973741b3efe8ae8a35` | 3.46 GB |
| `gemma-4-e2b-it-4bit` | `mlx-community/gemma-4-e2b-it-4bit` | `238767527555cb75a05732a84dff5d6ba0dd6809` | 3.55 GB |
| `gemma-4-e2b-it-qat-mobile` | `mlx-community/gemma-4-E2B-it-qat-mobile` | `0548ff6ddfb85b478bbb7d3294545e8974d47f1c` | 2.40 GB |
| `qwen3.5-4b-4bit` | `mlx-community/Qwen3.5-4B-4bit` | `0e7ffd5c629ef7719d4cbc04069232580bfa9d9c` | 3.03 GB（已下载） |
| `qwen3-4b-2507-4bit` | `mlx-community/Qwen3-4B-Instruct-2507-4bit` | `50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b` | 2.26 GB |
| `qwen3.5-2b-4bit` | `mlx-community/Qwen3.5-2B-4bit` | `674aaa7240b91e8012fcad5d791b7dfe5ba90207` | 1.72 GB |
| `lfm2.5-2.6b-4bit` | `mlx-community/LFM2.5-2.6B-4bit` | `72a08228cf703cd7dc0187abf4edbbd8e935f864` | 1.52 GB |
| `ministral-3-3b-4bit` | `mlx-community/Ministral-3-3B-Instruct-2512-4bit` | `a962dcb09eee4169c890e544c9eb938f1113fdee` | 2.75 GB |
| `phi-4-mini-4bit` | `mlx-community/Phi-4-mini-instruct-4bit` | `ac1c269cb4222a4e136a3d09edad301056c1f36a` | 2.16 GB |
| `granite-4.1-3b-4bit` | `mlx-community/granite-4.1-3b-4bit` | `b1b476b5a17c46b7d6cd663b4a8ed44b66720aef` | 2.13 GB |
| `smollm3-3b-4bit` | `mlx-community/SmolLM3-3B-4bit` | `d3a7e0594d6642dbcfb7d149bed8b0bdf49f95ce` | 1.73 GB |
| `ternary-bonsai-8b-2bit` | `prism-ml/Ternary-Bonsai-8B-mlx-2bit` | `9260b24298e4211e804663e9f519962cf59f34be` | 2.30 GB |
| `ternary-bonsai-4b-2bit` | `prism-ml/Ternary-Bonsai-4B-mlx-2bit` | `e1374ad6bf9b1b56afd743936b8faa33c409a75f` | 1.13 GB |

说明：
- Gemma 4 E2B：Fred 2026-11-09 要求用英文提示重测（OD-0 用中文提示时 wordDrill 只有 66.7%）。普通版和 `qat-mobile` 版都测。
- 两个 Ternary Bonsai（PrismML，三值权重存成 MLX 标准 2-bit，`model_type` `qwen3`）：模型卡说上游 MLX / mlx-swift 直接支持，不需要分支；8B 基于 Qwen3-8B。按 Qwen3 的方式传 `enable_thinking: false`。采样参数仍用本任务统一的温度 0.35，不用 PrismML 推荐值（保持同条件），报告里注明。
- 两个 `qat-mobile` 的量化配置写法不常见（`quantization_config.module_quant_configs`，嵌入层 2 bit），`mlx-swift-lm` 3.32.3 可能加载不了。加载报错就把原始错误写进报告，标「不可用」，继续下一个，**不要自己改配置或换仓库**。
- thinking：Qwen3.5 系列的模板有 `enable_thinking`，传 `false`；SmolLM3 的模板用 `/no_think` 或同名开关关闭思考，按它模板支持的方式关；其他候选模板里如果也有开关，同样关掉，在报告里写明哪些有；没有开关的按原样运行，报告里写明输出里有没有出现思考段。
- **流水线**（Fred 2026-11-09）：测一个的同时下载下一个，测完立即删。具体：
  1. 每个候选测完阶段 A 后，若符合阶段 B 条件，**马上**接着跑它的阶段 B，不等其他候选；
  2. 每个候选测完（阶段 A，以及进入了的阶段 B）就**立即删除**它的模型目录（先打印字面路径和 `du -sh`），不保留任何模型。Mac 上只是取数据，真正使用时手机上再下载；
  3. 当前候选在跑的时候，后台下载下一个候选。**同一时间只下载一个**（OD-0 时两个下载进程写同一批分段文件互相污染过），下载到各自独立的目录，下载完并校验后才算可用；
  4. 所以任何时候 `models/` 下最多 2 个：正在测的 + 正在下载的。
  - 测试和下载同时进行会占用磁盘和 CPU，Mac 上的速度数字可能偏慢一点。每条 sample 记一个 `downloadInProgress` 布尔值，报告里分开给出有下载 / 无下载时的首 token 中位数，看影响大不大。Mac 速度本来就只是参考，iPhone 上的速度要阶段 B 真机测。
- 下载用 `download-models.sh` 或同等方式，固定 revision，不带 token；在 `Sources/Candidates.swift` 里加上。需要登录或许可的停下，报告是哪个。
- 开始每次下载前用 `df -h /` 看剩余空间，低于 15 GB 就停下报告，不要删其他东西腾空间。
- 许可证记进报告（LFM2.5 是 Liquid 的 `lfm1.0` 许可，不是 Apache/MIT，要单独标出）。

**阶段 A：轻量任务筛选。** 13 个候选全部用 EN-1 之后的英文提示跑 OD-0 的三个轻量任务（同样的 fixtures 和参数；OD-0 的数据是中文提示，不能沿用），结果存 `docs/handoffs/OD-3-data/<id>-<任务>.json`，报告里给出和 OD-0 同格式的摘要表，加 Mac 上峰值内存一栏。两个文字任务的检查把「含中文」改成「**不含汉字**」，「无口音判断」只查 `accent`；其余检查不变（3.3 允许改 `Sources/Checks.swift`）。

**阶段 B：评分。** 进入条件（机械判断，不要自己放宽）：阶段 A（或 OD-0）里 `wordCard` 一次通过率 ≥ 95%，且两个文字任务的检查通过率都 ≥ 90%。`qwen3.5-4b-4bit`、`gemma-4-e4b-it-qat-mobile`、`gemma-4-e2b-it-qat-mobile`（后两个若能加载）无论如何都进入。按 3.5–3.7 跑。

**阶段 C：降低成本的对照（3.10）。** 所有候选测完后，按下面的排名取前两名，**重新下载**这两个（同一 revision），跑完 3.10 后再删：先比 JSON 一次解析率，相同再比 strong 对 weak 的配对排序率，再相同取体积小的。报告里写出排序依据。

**结束时**：报告写完后，先打印字面路径 `/Users/fredcu/Project-work/isc-OD-0`，`du -sh` 记下大小，再 `rm -rf` 它（Fred 要求不留测试文件；以后需要时重新下载）。

### 3.3 允许改动的路径
`tools/ondevice-eval/`（含 fixtures）、`docs/handoffs/OD-3-completed.md`、`docs/handoffs/OD-3-data/`，以及 `Services/LLMClient.swift` 和 `Tests/ProviderTests.swift` 里下面 3.4 说的那一处**不改行为**的提取。不改其他产品代码。

### 3.4 复用产品提示词（必须先做）
`evaluate` 的 user 提示现在写在 `LLMClient.evaluate(...)` 方法体里（历史和指标块也是内联拼的），评测工具没法复用。做法：
1. 先在 `Tests/ProviderTests.swift` 里加一条测试：固定入参（含历史 2 条、有指标 / 无指标各一种、`hasNext` 真假各一种），用现有的 `StubURLProtocol` 抓到发出的 user 消息，和测试里写死的期望字符串逐字比较。**在改产品代码之前先让它通过**。
2. 把拼 user 提示的部分原样提成 `LLMClient` 上的 `static func evaluatePrompt(question:transcript:earlier:hasNext:metrics:) -> String`（签名与 `evaluate` 的入参对应），`evaluate` 调用它。一个字都不要改。
3. 重跑那条测试和全部已有测试，必须仍然通过。评测工具直接调用 `LLMClient.evaluatePrompt`、`PromptLibrary.system(job:)`、`PromptLibrary.extractJSONObject` 和 `CoachReview` 的解码，和产品一致。

### 3.5 测试输入（`tools/ondevice-eval/fixtures/evaluate.json`，30 条）
全部用**虚构**的公司、职位、候选人，不含 Fred 的真实 JD 和简历。
- **JD 与简历**：写 2 份虚构的 JD+简历配对（供应链/库存方向）。每份各做"普通"和"最长"两个版本：普通 = JD、简历各约 2000–3000 字符；最长 = 各填到接近 9000 字符（用真实可读的内容扩写，不要重复灌水）。30 条里 20 条用普通、10 条用最长。
- **水平标签 `tier`**：`strong` 10 条（回答具体、有结构、事实都来自简历）、`mid` 10 条、`weak` 10 条（含空泛、答非所问、语法错误多、编造简历里没有的数字）。标签是构造时就定好的，写进 fixtures。
- **历史**：`earlier` 条数 0 / 2 / 5 各约 10 条，与上面各组交叉。
- **指标**：20 条带语音指标（`SpeechMetrics`，含停顿和置信度），10 条不带（此时 `fluency`、`clarity` 必须是 `null`）。
- **`hasNext`**：真假各 15 条。
- 转写要像语音识别结果（口语、小写、缺标点、偶有识别错误），不是书面文章。

### 3.6 评测工具改动
- `EvalTask` 加 `evaluate`；候选按 3.2 的分阶段规则跑。
- 参数：温度 0.35，**输出上限 1200 token**（轻量任务的 600 装不下这个 JSON），关闭 thinking（Qwen 用 `enable_thinking: false`，Gemma 没有开关，同 OD-0）。
- 每条**跑两次**（用于稳定性）。第一次之前先预热丢弃 1 条。
- 无头命令加一个选项运行 `--tasks evaluate`；结果写 `docs/handoffs/OD-3-data/<候选>-evaluate.json`，每条记：输入摘要（JD/简历/转写字符数、tier、各开关）、两次的原始输出、各项检查结果、提示 token 数、输出 token 数、首 token 延迟、总耗时、`phys_footprint`。
- iOS 目标只要求仍能构建（`CODE_SIGNING_ALLOWED=NO`，同 OD-0），不装不跑。

### 3.7 指标（每个候选，60 次生成）
**逐次检查**（报告通过率，以及每条检查各自的失败数）：
1. 解析：`extractJSONObject` + `CoachReview` 解码首次成功（产品里失败就是 `malformedResponse`，没有重试）；
2. 分数合法：`relevance`、`specificity`、`structure`、`grammar` 都是 1–5 的整数；`fluency`、`clarity`：有指标时是 1–5 的整数，无指标时必须是 `null`；
3. 语法问题：每条 `quote` 是转写的**精确子串**；`type` ∈ {`past_tense`, `agreement`, `article`, `preposition`, `other`}；
4. 下一个问题：`hasNext` 为假时 `nextQuestion` 必须为空；为真时非空；
5. 建议回答不编造数字：`suggestedAnswer` 里出现的每个数字（含百分号、年份、金额），必须在该条输入的 JD、简历、转写或历史里出现过；
6. 点评：`notes` 不含汉字；不含 `accent`；
7. 输出没被截断（输出 token 数 < 1200）。

**质量代理指标**（没有人工标准答案，只做自洽性检查，不等于"评分准确"）：
- 四个核心分数之和（`relevance`+`specificity`+`structure`+`grammar`）按 `tier` 分组的均值和标准差；
- 配对排序率：随机取一条 `strong` 和一条 `weak`，`strong` 总分更高的比例（用全部 10×10 配对算，平局算 0.5）；`strong` 对 `mid`、`mid` 对 `weak` 同样算；
- **稳定性**：同一条两次生成的总分差的平均绝对值，以及总分差 ≤ 1 的比例；
- 编造数字的条数（上面第 5 条）单独列出。

**速度与内存**（按"普通"和"最长"两组分别报告）：提示 token 数（中位 / 最大）；首 token 延迟中位 / P95；总耗时中位 / P95；输出 token/s 中位；`phys_footprint` 峰值。最长组如果因内存或超时失败，记原始错误，不要调参数绕过。

### 3.10 第二部分：降低成本的对照（3.7 跑完之后再做）
背景：Fred 2026-11-09 要求想办法优化"输入太长"。审核方查了 `mlx-swift-lm` 3.32.3 的源码，库里已经有这些能力：`ChatSession.saveCache(to:)` 保存预填充好的 KV 缓存、`loadPromptCacheSnapshot(url:)` 加上 `ChatSession` 带 `promptCache:` 的初始化器恢复它、`GenerateParameters` 的 `kvBits` / `kvGroupSize` / `quantizedKVStart` / `maxKVSize` / `prefill.stepSize`。先读这个版本的源码（SwiftPM 检出目录里）确认接口，再动手；接口和下面描述不符就停下，把原始情况写进报告。

只用 **15 条**：30 条里全部 10 条"最长"加 5 条"普通"（普通的从 strong/mid/weak 各取 1–2 条，写死在 fixtures 里），每条每个变体**跑 1 次**。只跑 3.2 阶段 C 选出的两个候选。所有变体沿用 3.6 的参数，并复用 3.7 的逐次检查和质量代理指标；基线 = 3.7 里这 15 条的第一次生成。

| 变体 | 做法 | 想知道什么 |
|---|---|---|
| V1 前缀缓存 | JD 和简历所在的 system 提示是每次都一样的前缀。每份 JD+简历配对第一次预填充一次，用 `saveCache(to:)` 存到临时目录；之后每条用 `loadPromptCacheSnapshot` 恢复再发 user 提示。**关于缓存保存的前提**：库的说明是缓存要在生成之后才能保存，且只存原始 KV，所以做法是先用该配对的 system 提示加一个很短的固定 user 提示（如 "OK"）生成 1 token，再保存。测：恢复缓存的耗时、缓存文件大小、首 token 延迟与基线对比。**正确性检查**：同一条用温度 0 生成，有缓存与无缓存的输出必须逐字相同，5 条抽查；不相同就写原始差异，不要调参数掩盖。 | 重复的 JD/简历前缀能不能只付一次预填充 |
| V2 摘要 | 对每份 JD 和简历，让**同一个候选模型**生成一份摘要（JD 摘要 ≤ 800 字符、简历事实摘要 ≤ 1200 字符；摘要提示由你写，要求只保留原文里有的事实，不新增任何数字；记下摘要提示全文）。然后 system 提示改用摘要版本。测：摘要生成耗时和长度、摘要里出现的数字有没有不在原文里的（编造检查）、system 提示 token 数下降多少、评分各项指标与基线对比。 | 把长文本压成短文本后，输入成本降多少、评分质量掉多少 |
| V3 精简输出 | 同一输入，评分提示只要求 `relevance`、`specificity`、`structure`、`grammar`、`fluency`、`clarity`、`grammarIssues`、`notes`，不要 `suggestedAnswer`、`nextQuestion`、`isFollowUp`。提示文本由你基于产品的 `evaluatePrompt` 删减，不改其余句子。测：输出 token 数、总耗时、各分数与基线（同一条）的差。 | 每次评分的解码时间主要花在哪，砍掉长字段能省多少 |
| V4 KV 缓存量化 | 只在 10 条"最长"上，`kvBits` 设 8 和 4（`kvGroupSize` 64，`quantizedKVStart` 0）。测：`phys_footprint` 峰值、首 token、总耗时、评分各项与基线的差。 | 长提示时内存能省多少、质量掉多少 |

报告里为这四个变体各出一张和基线并排的表，并写明：**每个变体在 Mac 上相对基线的变化量**（首 token、总耗时、提示 token、内存峰值、检查通过率、总分平均绝对差）。不要写"可行"或"推荐"，那是审核方的事。

### 3.8 不做
选型结论、改产品提示词（除 3.4 的原样提取）、真机运行、LM Studio / OpenAI 对照、改 `Services/` 里除 `LLMClient.swift` 以外的产品文件。

### 3.9 验收
- 产品测试：`xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-3/dd.noindex test` 全部通过（含 3.4 的新测试）。
- 评测工具：`tools/ondevice-eval` 里 `xcodegen generate`，macOS 目标构建并无头运行完两个候选；iOS 目标 `CODE_SIGNING_ALLOWED=NO` 构建成功。
- 完成报告：阶段 A 的摘要表（13 个候选，加 Mac 上的峰值内存一栏）；进入阶段 B 的候选和依据；阶段 B 每个候选一张指标表（3.7 全部项）；阶段 C 选出的两个和依据，以及 3.10 四个变体的对比表；所有「不可用」候选的原始错误；每个候选各挑 **3 条原始输出**（strong / mid / weak 各一条）贴在报告里，供审核方人工看；列出所有失败项的原始错误；`fixtures/evaluate.json` 的构造说明（虚构公司名、两份 JD/简历各自的字符数）。
- 「未验证」必须写明：iPhone 上的内存、首 token、发热没测；没有人工标准答案，分数是否"准"没验证；LM Studio 对照没做。
- 构建清理按 1.3，路径用 `isc-OD-3`。

---

## 4. EN-1：模型反馈改成英文

### 4.1 目标
Fred 2026-11-09：这是英语发音训练和面试 App，模型输出的反馈不需要中文。把所有**要求模型用中文输出**的提示改成要求英文输出。App 界面文字、错误提示（`LLMError` 等）、按钮文字**不改**，仍是中文。

### 4.2 允许改动的路径
`Services/LLMClient.swift`（只改提示词文本）、`Models/PracticeWord.swift`（只改 4.3 第 5 条的截断长度）、`Tests/` 下引用到这些提示或中文反馈样例的测试、`docs/handoffs/EN-1-completed.md`。

### 4.3 改动
1. `wordCardPrompt`：`tip` 改为英文，最多 15 个词；`pitfall` 改为英文，最多 10 个词，没有就省略。删掉 "for a Mandarin-speaking learner" 以外关于中文字数的说法（学习者是普通话母语这条背景保留，它有助于指出常见错误）。
2. `wordDrillFeedbackPrompt`：整段（字段标签和要求）改成英文。要求：plain English, at most 3 sentences, quote the specific English word, use hedged wording ("may", "might"), give one thing to try right now and mention the「标准音」「慢速」「对比」buttons by these exact on-screen labels（L10N-1 会把这三个名字改成随界面语言变化），不给分数、不作确定判断、不评价口音、识别器没认出来不一定是发音错误。内容含义与现在一一对应，不增不减。
3. `pronunciationFeedbackPrompt`：同上，整段改英文，最多 3 条，含义一一对应。
4. `evaluate` 的 `notes` 字段说明改为英文（"Brief English feedback on the 2 most important issues; quote English fragments for grammar issues. Do not judge accent."）。其余字段说明本来就是英文，不动。
5. `WordCard.validated` 里 `tip` 的截断长度从 80 改成 160 字符（英文比中文长）；`pitfall` 不截断，保持现状。
6. 输入里的占位词（「（空）」「无」「不可用」「秒」等）改成英文（"(empty)"、"none"、"unavailable"、"s"）。
7. `PromptLibrary.lightSystem()` 和 `system(job:)` 不动。
8. 已缓存的单词卡（旧的中文 `tip`）不迁移、不清空；新生成的才是英文。

### 4.4 测试
1. 新测试：`wordCardPrompt`、`wordDrillFeedbackPrompt`、`pronunciationFeedbackPrompt`、`evaluate` 发出的 user 消息里**除「标准音」「慢速」「对比」这三个按钮名之外不含任何汉字**（用 Unicode 范围 `\u4E00-\u9FFF` 判断，桩抓请求）。
2. `tip` 长度 150 的英文能完整保留，170 的被截到 160。
3. 已有测试里的中文样例（如 `"tip":"重音在第二音节"`）可以保留：它们测的是解析，不是语言；只在因本次改动失败时才改。
4. 已有测试全部通过。

### 4.5 验收
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-EN-1/dd.noindex test` 全部通过。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-EN-1/dd.noindex build` 成功。
- 报告里贴出四段提示改前改后的全文对照。
- 「未验证」写明：没有用真实模型看过英文反馈的效果（OD-3 会用端侧模型跑）。
- 构建清理按 1.3。

---

## 5. L10N-1：界面中英双语

### 5.1 目标
Fred 2026-11-09：界面要中英双语，在设置里选。选项「跟随系统」「中文」「English」，默认「跟随系统」。**切换后立即生效，不需要重启 App**。模型的输出语言不受影响（EN-1 之后一律英文）。

### 5.2 允许改动的路径
`project.yml`、`Resources/Localizable.xcstrings`（新）、`Resources/InfoPlist.xcstrings`（新）、`Support/iOS-Info.plist` 和 `Support/macOS-Info.plist`（只改 `CFBundleDevelopmentRegion`）、`App/`、`Views/`、`ViewModels/`、`Models/` 和 `Services/` 里**用户能看到的文字**（不改逻辑）、`Services/AppSettings.swift`（加一个设置）、`Tests/LocalizationTests.swift`（新）、`docs/handoffs/L10N-1-completed.md`。增删文件后 `xcodegen generate`。

### 5.3 做法
1. **源语言改为简体中文**：代码里现有的中文字面量就是键。`project.yml` 的 `options` 加 `developmentLanguage: zh-Hans`；两个 Info.plist 的 `CFBundleDevelopmentRegion` 改为 `$(DEVELOPMENT_LANGUAGE)`。`Localizable.xcstrings` 里源语言 zh-Hans，加 `en` 翻译。
2. **设置**：`AppSettings` 加 `appLanguage`，枚举 `AppLanguage { system, zhHans, en }`，UserDefaults 键 `appLanguage`，默认 `.system`。`.system` 时按系统首选语言：首选语言是中文（任何 `zh` 开头）用中文，其余一律英文。
3. **视图**：在根视图加 `.environment(\.locale, <所选语言的 Locale>)`，`Text`、`Button`、`Section`、`Picker`、`Label`、`navigationTitle` 等用字面量的地方靠它切换。**先做一个最小验证**：只改设置页的一个 `Text`，确认在 macOS 运行时切换语言能即时改变文字；如果做不到，停下，把现象写进报告，不要改用"写 `AppleLanguages` 再重启"之类的办法。
4. **非视图文字**（`ViewModels` 里的状态文字、`LLMError.errorDescription`、`connectivityCheck` 的结果等）：加一个辅助函数 `func L(_ resource: LocalizedStringResource) -> String`，在里面把 `resource.locale` 设成当前所选语言再 `String(localized:)`。所有这些字符串都经过它。参数类型用 `LocalizedStringResource`，这样 Xcode 能自动把字面量抽进 String Catalog。已经显示出来的状态文字在切换语言后到下一次刷新才变，这是已知限制，写进报告。
5. **按钮名进提示词**：`wordDrillFeedbackPrompt` 里提到的「标准音」「慢速」「对比」改成用 `L(...)` 取当前界面语言的按钮名，保证模型说的按钮名和屏幕上一致。英文名用 `Listen`、`Slow`、`Compare`（如果界面里这三个按钮另有英文写法，以 5.4 的对照表为准，两处必须一致）。EN-1 的「不含汉字」测试相应改成：英文界面时提示里完全不含汉字。
6. **Info.plist 文字**（麦克风、语音识别、本地网络的用途说明、`CFBundleDisplayName`）放进 `InfoPlist.xcstrings`：英文保持现在的原文，中文由你翻译。
7. **设置界面**：在「模型服务」分组**之前**加一个分组，标题「语言」（英文 "Language"），里面一个 `Picker`，选项「跟随系统」（"System"）、「中文」、「English」。「中文」和「English」两项在两种界面语言下都不翻译。除此之外不加任何说明文字。
8. **不翻译**：模型生成的内容、用户自己的数据（简历、JD、题目、单词）、题库内容、日志、文档。

### 5.4 翻译要求
- 覆盖所有用户能看到的界面文字。英文要简短、自然，按 iOS / macOS 常用写法（如「取消」→ "Cancel"，「设置」→ "Settings"）。同一个中文词在全 App 里只对应一个英文写法。
- UI 文案规则同样适用于英文：不因为翻译多加说明文字；英文明显更长导致换行或截断的地方，在报告里列出，不要自己改布局。
- 报告里附一张**完整对照表**（中文 → 英文，按界面分组），给 Fred 审阅。

### 5.5 测试（`Tests/LocalizationTests.swift`）
1. `AppLanguage` 的存取和默认值；`.system` 时 `zh-Hans`、`zh-Hant`、`zh-HK` 首选语言映射到中文，`en-AU`、`ja` 映射到英文（把首选语言作为参数传入的纯函数）。
2. `L(...)` 在 `.en` 下返回英文、`.zhHans` 下返回中文（各挑 3 个真实存在的键，包括一个 `LLMError` 文案）。
3. 完整性：测试里读取打包进 App 的 `Localizable.xcstrings` 编译结果，或在报告里用脚本列出：没有 `en` 翻译的键数必须为 0。用哪种方式写清楚。
4. 已有测试全部通过。

### 5.6 验收
- 同 1.3 的构建清理；`xcodebuild ... -derivedDataPath ~/Project-work/isc-L10N-1/dd.noindex test`（macOS）全部通过；iOS 通用设备构建成功。
- **界面截图**：macOS 上运行 App，设置页、面试页、单词训练页三个界面，中英各一张，存 `~/Project-work/isc-L10N-1/shots/`，报告里列出路径。iOS 用 `Test - iPhone 18 Pro Max`（`3A6C7AAC-6E98-4124-8916-ADDA5437A7AA`）模拟器同样截设置页中英两张，用完 `xcrun simctl terminate 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios`。不新建、不 erase 模拟器，不在 `Test - iPad mini` 上装。截图任务完成后保留，供审核方查看。
- 截图前后，macOS 版是 Fred 在用的 App 的同一个 Bundle ID：运行你构建的版本前先确认 `/Applications/InterviewSpeakingCoach.app` 没有在运行（`pgrep -x InterviewSpeakingCoach` 无输出；有输出就停下，不要关掉 Fred 的 App）。运行结束后退出你启动的那个进程。
- 「未验证」写明：真机没看过；英文界面在小屏 iPhone 上的换行没有逐页检查。

---

## 6. 审核方备注（执行端不用管）
- **OD-2 预案（HF 导入，Fred 2026-11-09 要求过，OD-1 之后再写规格）**：输入 `owner/repo`，先请求 `https://huggingface.co/api/models/<id>` 看文件清单和大小。必须是 MLX 格式（`config.json`、`*.safetensors`、tokenizer 文件齐全）；`model_type` 要在所链接的 `mlx-swift-lm` 版本支持范围内；受限（需登录）仓库不支持；总大小超过内存门槛直接拒绝（iOS 因内存超限被系统杀掉无法捕获，必须在下载前拦）；只允许 `huggingface.co` 的 https，按 HF 给的 sha256 校验；启用前先跑一遍 OD-0 的自动检查，不过关不启用；显示许可证。导入的模型也只服务轻量任务。
- **模型调研结论（审核方 2026-11-09）**：判断依据是 iPhone 17 Pro Max 单 App 约 6 GB（开发者论坛实测，`increased-memory-limit` 不提高；不是 Apple 官方数字）。Gemma 4 E2B 按 Fred 要求回到候选（英文提示重测）。Ternary Bonsai 8B / 4B（第一代，标准 MLX 2-bit）加入候选。排除：Bonsai 2 系列（含 Fred 在 LM Studio 手机版看到的 Ternary Bonsai 2 4B；`model_type` `prism_hadamard_qwen35`，需要激活值 Hadamard 变换，`mlx-swift-lm` 3.32.3 和 2026-11-09 的 main 都不支持，只有 Python 的 mlx-vlm 0.7.8 支持，等上游 Swift 支持再加）、1-bit Bonsai（4B/8B/27B，都要 PrismML 的 mlx-swift 分支）、Bonsai 27B（1-bit，4K 上下文峰值约 5.9 GB，要换 PrismML 的 mlx-swift 分支，iPhone 上解码约 11 tok/s）、Qwen3-8B 和 Qwen3.5 9B（权重 4.6–6 GB）、LFM2.5 8B-A1B（4.76 GB）、Ornith 9B（写代码的 agent 模型，只有 GGUF）、Apple Foundation Models（OD-0 wordCard 26.7%）、LFM3（mlx-community 没有 MLX 版，且 3.32.3 不认这个架构）。
- **OD-1 之后的待决事项**：(1) E4B 普通版在 Mac 上峰值 4.18 GiB，iPhone 单 App 上限约 6 GB，长提示时几乎没有余量，被系统杀掉无法捕获。OD-3 后看 `qat-mobile` 版能否替代。(2) 需要 Fred 在开发者账号给 iOS App ID 打开 Increased Memory Limit capability，然后才能加权限、真机安装。(3) 下载速度：OD-0 时单连接约 1.5 MB/s，Qwen 2.9 GB 要约 30 分钟；OD-1 冒烟会给出产品下载器的真实速度，慢再另立项做分段并行。
- PV-1 已通过，但还需要 Fred 用真实 OpenAI key 试一次（模型 ID 由 Fred 填）；`temperature` 不发是我的保守选择，若 Fred 觉得输出太发散，再单独加。
- `earlier.suffix(5)` 已经只带最近 5 题，`max_tokens` 只是上限不是花费，所以都不动；等 PV-1 的用量日志有真实数据再决定要不要精简 `evaluate` 的历史。
- 旧备注：单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 旧备注：如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
