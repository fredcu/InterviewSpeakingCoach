# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

按下表**顺序**做三个任务，每个任务单独写一份完成报告。不做表外的事；规格没写到的地方先停下，在报告里说明，不要自行扩大范围。

| 顺序 | 任务 | 内容 | 完成报告 |
|---|---|---|---|
| 1 | PV-1 | 模型服务增加 OpenAI（与本地 LM Studio 二选一）、token 用量记录 | `docs/handoffs/PV-1-completed.md` |
| 2 | TK-1 | 单词和发音这三类轻量请求不再带 JD 和简历 | `docs/handoffs/TK-1-completed.md` |
| 3 | OD-0 | 端侧模型实测工具和 Mac 上的实测（只出报告，不改产品代码） | `docs/handoffs/OD-0-completed.md` |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1、QS-1、PH-1、BR-1、WD-1、WD-2、WD-3（审核见 `docs/handoffs/<任务>-review.md`）。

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

## 2. PV-1：OpenAI 作为可选模型服务

### 2.1 目标
Fred 2026-11-09 决定：云端只接 OpenAI；本地 LM Studio 继续可用，二选一。OpenAI 走现有的 Chat Completions 代码路径，不新写后端、不抽协议（端侧模型任务立项时再抽）。

### 2.2 允许改动的路径
`Services/AppSettings.swift`、`Services/LLMClient.swift`、`Services/UsageLog.swift`（新）、`Views/SettingsView.swift`、`Tests/ProviderTests.swift`（新）、`docs/ARCHITECTURE.md`（只改 "Model API contract" 一节）、`docs/handoffs/PV-1-completed.md`。新增文件后运行 `xcodegen generate`。

### 2.3 设置与配置
- `AppSettings` 新增：
  - `provider`：枚举 `ModelProvider { local, openAI }`，UserDefaults 键 `provider`，默认 `.local`。
  - `openAIModelID`：UserDefaults，默认空。**不要替 Fred 选默认模型。**
  - `openAIKey`：Keychain，账号 `openai-api-key`。`KeychainSecret.read/store` 加账号参数，默认值保持旧账号 `local-model-api-key`，现有调用和现有令牌不受影响，不需要迁移。
  - `openAIConsent`：Bool，UserDefaults，默认 false。
- OpenAI 地址是常量 `https://api.openai.com/v1`，不做成设置项，不支持自定义地址。
- `LLMConfiguration.init(from:)` 按 `provider` 取 `serverURL` / `modelID` / `token`，并多带一个 `provider` 字段。`InterviewCoach`、`WordDrillCoach` 等调用方不改。
- 切到 OpenAI 时，若 `openAIConsent` 为 false，弹确认框：标题「发送到 OpenAI？」，正文「简历、JD 和你的回答转写会发送给 OpenAI。」，按钮「使用 OpenAI」「取消」。点「使用 OpenAI」才写入 `openAIConsent = true` 并切换；点「取消」保持原 provider。

### 2.4 LLMClient
- `LLMClient` 增加 `session: URLSession = .shared` 构造参数（测试注入桩），所有网络请求都走它。
- 新增 `enum LLMTask: String { case firstQuestion, modelAnswer, evaluate, wordCard, pronunciationFeedback, wordDrillFeedback }`，`complete` 增加 `task` 参数，各公开方法传入自己的任务。
- 请求体：
  - `.local`：和现在完全一致（`temperature: 0.35`、`max_tokens: 3000`）。
  - `.openAI`：发 `max_completion_tokens: 3000`；**不发** `temperature` 和 `max_tokens`（部分模型会拒绝）。
- `.openAI` 且 `modelID` 为空：不自动取模型列表第一个，抛 `LLMError.serverError("请填写 OpenAI 模型 ID")`。
- `.openAI` 且 HTTP 401：`LLMError.serverError("OpenAI API Key 无效或没填")`。
- `.openAI` 且返回内容为空、`finish_reason == "length"`：`LLMError.serverError("输出被长度上限截断，请换一个模型。")`。
- `connectivityCheck()`：`.openAI` 时请求 `GET /models`，成功返回「已连接 OpenAI」；若 `modelID` 非空，再按它是否在列表里追加「；模型可用」或「；未找到该模型」。
- 解析响应里的 `usage`：`prompt_tokens`、`completion_tokens`、`prompt_tokens_details.cached_tokens`（可选）。成功后调用 `UsageLog.append`。`usage` 缺失就不记。

### 2.5 UsageLog
- `Services/UsageLog.swift`：在 Application Support 下的应用目录追加写 `usage-log.jsonl`，一行一条 JSON：`time`（ISO 8601）、`provider`、`model`、`task`、`promptTokens`、`cachedTokens`、`completionTokens`。不记录任何请求或响应的文本，不记录 key。
- 提供 `today(provider:calendar:now:)`，返回当天（本地日历）的输入、缓存、输出合计。文件路径可注入（测试用临时目录）。
- 文件损坏的行跳过，不崩溃。

### 2.6 设置界面
`SettingsView` 的第一个分组改名「模型服务」，顶部是一个分段选择器：「本地」「OpenAI」。
- 「本地」：现有控件和说明原样保留。
- 「OpenAI」：`SecureField`「API Key」、`TextField`「模型 ID」、按钮「检查连接」、连接状态文字、一行「今日 tokens」，值的格式「输入 N（缓存 M）· 输出 K」。视图出现时和检查连接后刷新。除此之外不加任何说明文字。
- 手机上 key 和模型 ID 输入框关闭自动大写和自动纠错（沿用现有写法）。

### 2.7 不做
自定义 base URL、多个 profile、其他 provider、流式输出、Responses API、模型下拉列表、费用折算、`ChatBackend` 协议。`NSAppTransportSecurity` 现有的开发期例外不动（上架前再收紧，另立项）。

### 2.8 测试（`Tests/ProviderTests.swift`，用 `URLProtocol` 桩，不访问真实网络；你没有 OpenAI key，也不要去找）
1. `.openAI` 请求体含 `max_completion_tokens`，不含 `temperature` 和 `max_tokens`；`Authorization: Bearer <key>`；URL 以 `https://api.openai.com/v1/chat/completions` 为准。
2. `.local` 请求体仍是 `temperature: 0.35` 和 `max_tokens: 3000`。
3. `.openAI` 且 `modelID` 为空：不发 `/models` 请求，直接报错。
4. 401 的错误文字；`finish_reason == "length"` 且内容为空的错误文字。
5. `usage` 解析（含无 `cached_tokens`、无 `usage` 两种）和 `UsageLog` 写入后读回；坏行被跳过；按天合计在跨零点时分开。
6. `LLMConfiguration` 按 provider 取值；同意逻辑写成纯函数后测「未同意不能切换」。
7. 已有测试全部保持通过。

### 2.9 验收
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-PV-1/dd.noindex test` 全部通过。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-PV-1/dd.noindex build` 成功。
- 完成报告的「未验证」必须写明：没有用真实 OpenAI key 调用过，真实请求的行为留给审核方和 Fred 验证。

---

## 3. TK-1：轻量请求不再带 JD 和简历

### 3.1 背景
`PromptLibrary.system(job:)` 每次都带职位、JD、简历（各最多 9000 字符）。`wordCard`、`pronunciationFeedback`、`wordDrillFeedback` 的用户提示里完全不用这些内容，却每次都付这部分输入 token。这三个任务同时是后面端侧模型的候选任务，端侧上下文只有几千 token，也装不下。

### 3.2 允许改动的路径
`Services/LLMClient.swift`、`Tests/ProviderTests.swift`（追加）、`docs/handoffs/TK-1-completed.md`。

### 3.3 改动
- `PromptLibrary` 增加 `lightSystem()`，返回固定的一段英文：`You are a concise English pronunciation and vocabulary coach for a Mandarin-speaking learner who is preparing for job interviews in Australia.` 不含职位、JD、简历。
- `wordCard`、`pronunciationFeedback`、`wordDrillFeedback` 的 system 改用 `lightSystem()`。
- `firstQuestion`、`modelAnswer`、`evaluate` 不动，仍用完整的 `system(job:)`。`modelAnswer` 要求只用简历里的事实，所以不能删。
- 各任务的用户提示和解析不动。

### 3.4 测试（追加到 `Tests/ProviderTests.swift`）
1. 三个轻量任务的请求里，system 消息等于 `lightSystem()`，且不含测试里放进 JD 和简历的标记串。
2. `firstQuestion`、`modelAnswer`、`evaluate` 的 system 消息含这两个标记串。
3. 同一配置下连续两次 `evaluate` 的 system 消息逐字节相同（输入前缀稳定，才能吃到 OpenAI 的自动缓存）。
4. 已有测试保持通过。

### 3.5 验收
- 同 2.9 的两条命令（目录换成 `isc-TK-1`）。
- 报告里给出：用 9000 + 9000 字符的样例 JD 和简历，三个轻量任务改前改后的 system 消息字符数。

---

## 4. OD-0：端侧模型实测

### 4.1 目标
为三个轻量任务（`wordCard`、`pronunciationFeedback`、`wordDrillFeedback`）选一个能在 iPhone 上本地运行的模型。Fred 2026-11-09 确认的合格线：

- JSON 合法率不低于 95%（`wordCard` 一次通过，不算产品里那次重试）；
- iPhone 上峰值内存不超过 4 GB；
- iPhone 上首 token 延迟不超过 2 秒（预热后）。

另外，两个文字任务的「自动检查通过率」也暂用 95% 作参考线（审核方加的，不是 Fred 定的，仅供参考）。

本任务**只出工具和数据，不改产品代码，不做选型结论**。

### 4.2 分阶段
- **阶段 A（本任务，执行端做）**：写评测工具，在 Mac 上跑全部候选，收集质量数据和 Mac 上的速度、内存。同时把 iPhone 版评测工具**构建通过**。
- **阶段 B（不是本任务）**：iPhone 上测内存、首 token、发热。需要在真机上安装评测工具，执行端不装；由审核方在阶段 A 结果出来后向 Fred 提出理由，Fred 同意后再装。

iOS 模拟器不支持 MLX（没有可用的 Metal GPU 路径），所以不要用模拟器跑，也不要把模拟器的任何数字写进报告。

### 4.3 允许改动的路径
只能新增 `tools/ondevice-eval/`（含自己的 `project.yml`）、`docs/handoffs/OD-0-completed.md`、`docs/handoffs/OD-0-data/`。**不改产品代码和产品的 `project.yml`。** 模型文件放 `~/Project-work/isc-OD-0/models/`，不放进仓库。

### 4.4 评测工具
- 一个 macOS 命令行目标，加一个 iOS 目标（单页：选模型、选任务、「运行」按钮、结果列表；每次运行把结果 JSON 存到应用的 Documents）。XcodeGen 生成工程，依赖 `ml-explore/mlx-swift-lm`（报告里记下实际使用的版本号和 revision）。MLX 需要编译 Metal 库，用 `xcodebuild`，不要用 `swift build`。
- 提示词和解析**直接复用产品代码**：`LLMClient.wordCardPrompt`、`parseWordCard`、`pronunciationFeedbackPrompt`、`wordDrillFeedbackPrompt`、`PromptLibrary.lightSystem()`。把需要的产品源文件按路径加进评测工程，不要复制；报告里列出加了哪些文件。
- 参数：温度 0.35，输出上限 600 token，**关闭 thinking**（做不到就在报告里写明）。
- iOS 目标加 `com.apple.developer.kernel.increased-memory-limit` 权限；构建命令 `xcodebuild -scheme <评测 scheme> -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-OD-0/dd.noindex build`，只构建，不安装。

### 4.5 候选
1. Gemma 4 E2B，MLX 4-bit instruct 版。
2. Gemma 4 E4B，MLX 4-bit instruct 版。
3. Qwen3.5 4B，MLX 4-bit instruct 版。
4. Apple Foundation Models（`SystemLanguageModel`，用 `#available` 守卫；用纯文本输出，不用 `@Generable`，保证和其他候选同条件）。

要求：
- 在 Hugging Face 的 `mlx-community` 下找各模型的 4-bit instruct 版，**报告里写明实际 repo id 和 revision**。找不到，或 `mlx-swift-lm` 不支持该架构、加载报错，就把原始错误写进报告，标「不可用」，继续下一个，不要自行换别的模型。
- 下载需要登录或接受许可的仓库：停下，报告是哪个，不要使用任何 token。
- 模型下载到 `~/Project-work/isc-OD-0/models/`，任务结束**不删**（阶段 B 要用），报告里写目录总大小。

### 4.6 测试输入
`tools/ondevice-eval/fixtures/` 下三份文件，每份 30 条，**输入固定、不含 Fred 的真实 JD 和简历**：
- `word-card.json`：30 个词。至少 10 个是库存/补货/供应链/面试里的词（如 replenishment、inventory、stakeholder），至少 5 个多音节且重音不在第一音节，至少 3 个带连字符或撇号。
- `pronunciation-feedback.json`：30 条目标句、转写、没对上的词、置信度和停顿指标，覆盖「全对上」和「有几个词没对上」。
- `word-drill-feedback.json`：30 条，结果为 `unclear` 或 `missed`（`clear` 产品里不发请求），含有/无词卡、有/无「听成」、最近五次结果的不同组合。

### 4.7 指标（每个候选 × 每个任务 × 30 条，各跑一次）
- `wordCard`：
  - 一次通过率：`parseWordCard` 首次不抛错的比例。
  - 干净率：通过后 `syllables` 和 `examples` 都没被 `validated` 清空/丢弃的比例（`validated` 会悄悄丢掉不合格的音节和例句）。
- 两个文字任务的自动检查，逐条判定，报告通过率和每条检查各自的失败数：
  - 含中文；
  - 句数不超过 3（`pronunciationFeedback` 按「条」数，不超过 3）；
  - 至少引用一个输入里出现的英文词；
  - 不含 Markdown 符号（`#`、`*`、反引号）；
  - 不含分数或百分比，不含「你的口音」类的口音判断。
- 速度：预热（先跑一条丢弃）后，首 token 延迟和总耗时的中位数和 P95，每秒 token 数；冷启动加载时间单独记。
- 内存：进程峰值常驻内存（Mac 上记录；iOS 目标里也实现，记 `phys_footprint` 和 `os_proc_available_memory()`）。
- 每个候选保存全部 90 条原始输出到 `docs/handoffs/OD-0-data/<候选>-<任务>.json`（输入、原始输出、各项检查结果、耗时）。
- 对照：同样 90 条，用 Mac 上的 LM Studio（`google/gemma-4-26b-a4b-qat`）跑一遍，存为 `OD-0-data/reference-*.json`，供审核方人工对比。不改 LM Studio 的任何设置；如果它没在运行，在报告里写明，不要启动或改动它。

### 4.8 完成报告额外内容
- 每个候选一张结果摘要（上面全部指标）；
- 每个「不可用」候选的原始错误；
- 评测工具的运行命令；
- 「未验证」里写明：iPhone 上的内存、首 token、发热没测（阶段 B），iOS 目标只验证了能构建。

---

## 5. 审核方备注（执行端不用管）
- **OD-1 预案（OD-0 阶段 B 出结果后再写规格）**，Fred 2026-11-09 要求：设置里有候选模型列表供选择，也允许用户导入 Hugging Face 的模型。
  - **规则 1，模型不打包进 App**（Fred 2026-11-09）：安装包只含代码，不含任何模型权重。端侧功能默认关闭，用户在列表里选中模型并点「下载」才下载。下载前显示大小，检查剩余存储和设备内存，不够就不让下；蜂窝网络下载前要确认。模型放 Application Support，不进备份，用户可随时删除。
  - **规则 2，只用 MLX 格式**（Fred 2026-11-09）：端侧模型一律是 MLX 版，通过 `mlx-swift-lm` 加载，来源是 Hugging Face（`mlx-community` 等）。不支持 GGUF / llama.cpp，不引入第二套推理库。唯一例外是 Apple Foundation Models：系统自带、不下载，只在系统支持时作为备选出现。
  - 列表：代码里一份静态目录，只放通过合格线的模型（repo id、显示名、下载大小、最低内存）；下载、进度、删除、选用。
  - 导入：输入 `owner/repo`，先请求 `https://huggingface.co/api/models/<id>` 看文件清单和大小。必须是 MLX 格式（`config.json`、`*.safetensors`、tokenizer 文件齐全）；`model_type` 要在所链接的 `mlx-swift-lm` 版本支持范围内；需要登录的受限仓库不支持；总大小超过内存门槛直接拒绝（iOS 因内存超限被系统杀掉无法捕获，所以必须在下载前拦）。只允许 `huggingface.co` 的 https，下载后按 HF 给出的 sha256 校验。
  - 导入的模型启用前先跑一遍 OD-0 的自动检查（三类各几条），不过关就不启用。导入的模型也只服务轻量任务。
  - 文件放 Application Support，标记不进备份；显示许可证（HF 元数据里有）。
- PV-1 完成后需要 Fred 用真实 OpenAI key 试一次（模型 ID 由 Fred 填）；`temperature` 不发是我的保守选择，若 Fred 觉得输出太发散，再单独加。
- `earlier.suffix(5)` 已经只带最近 5 题，`max_tokens` 只是上限不是花费，所以都不动；等 PV-1 的用量日志有真实数据再决定要不要精简 `evaluate` 的历史。
- 旧备注：单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 旧备注：如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
