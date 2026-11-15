# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

**按顺序做 WD-4A → WD-4B → WD-4D，只做这三个，不扩大范围。** 依据：`docs/research/WD-4-device-data-findings.md`（审核方用 Fred iPhone 上 41 段录音做的实测，Fred 2026-11-15 同意据此开发）。

| 顺序 | 任务 | 规格 | 完成报告 |
|---|---|---|---|
| 1 | WD-4A 整段转写 | 第 2 节 | `docs/handoffs/WD-4A-completed.md` |
| 2 | WD-4B 收"想说的词" | 第 3 节 | `docs/handoffs/WD-4B-completed.md` |
| 3 | WD-4D 单词练习不再假过关 | 第 4 节 | `docs/handoffs/WD-4D-completed.md` |

WD-4C（把实测出的 12 个易错词加进词库）由 Fred 在 App 里手动做，不是执行端的任务。

已通过任务的状态：

| 任务 | 状态 | 审核 |
|---|---|---|
| OD-1c | 已通过 | `docs/handoffs/OD-1c-review.md` |
| JP-1 | 已通过（返工 1 次后） | `docs/handoffs/JP-1-review.md` |
| IM-1 | 已通过 | `docs/handoffs/IM-1-review.md` |
| OD-1b | 已通过（待装 Fred 的 iPhone 评测） | `docs/handoffs/OD-1b-review.md` |
| OD-1a | 已通过 | `docs/handoffs/OD-1a-review.md` |
| EN-1 | 已通过 | `docs/handoffs/EN-1-review.md` |
| L10N-1 | 已通过（运行中切换语言待 Fred 手动确认） | `docs/handoffs/L10N-1-review.md` |
| OD-3 | 3.4 已通过；其余拆成 OD-3a / OD-3b | `docs/handoffs/OD-3-review.md` |
| OD-3a | 已通过（返工 2 次后） | `docs/handoffs/OD-3a-review.md` |
| OD-3b | 取消（Fred 2026-11-09）：改为 OD-1 之后真机实际使用 | — |
| OD-1 | 已通过（返工 1 次后） | `docs/handoffs/OD-1-review.md` |
| FX-1 | 已通过 | `docs/handoffs/FX-1-review.md` |
| PV-1 | 已通过 | `docs/handoffs/PV-1-review.md` |
| TK-1 | 已通过 | `docs/handoffs/TK-1-review.md` |
| OD-0 | 阶段 A 已通过。Fred 2026-11-09 决定：跳过 LM Studio 对照数据（他没有 token）；阶段 B 待定 | `docs/handoffs/OD-0-review.md` |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1、QS-1、PH-1、BR-1、WD-1、WD-2、WD-3、PV-1、TK-1、EN-1、L10N-1、FX-1、OD-3a、OD-1、OD-1a、OD-1b、IM-1、JP-1、OD-1c（审核见 `docs/handoffs/<任务>-review.md`）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project/InterviewSpeakingCoach log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project/InterviewSpeakingCoach branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project/InterviewSpeakingCoach status --short` 只允许出现 `next-execute-prompt.md`（审核方刚写的，尚未提交），以及本批里前面任务的改动（审核通过后才由审核方提交，所以做第 2、3 个任务时状态里会有前一个任务的文件，这是预期的）；其余路径出现就停下，报告实际输出，不要自行修正。本目录是独立仓库；不在上一级 `/Users/fredcu/Project` 运行 git 命令。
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
- 写到上表"完成报告"一栏的路径，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project/InterviewSpeakingCoach status --short` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
- 不要改本文件；任务状态由审核方更新。
- 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
- 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。

### 1.5 UI 文案
不加不必要的副标题、说明行、提示文字，用分组、顺序、排版说明（`AGENTS.md`「UI 文案」）。下面规格里列出的文字就是全部文字；要多加一行，先想排版能不能解决。

---

## 2. WD-4A：整段转写（iPhone 上丢了 85% 的回答）

### 2.1 问题（实测，不是推断）
Fred iPhone 上 41 段面试回答：录音里约 4845 词，App 保存的 `transcript` 只有 731 词；39 段保存不到一半。例：190 秒的回答只存了 `Across the national get a walk`。面试官模型、评分、WPM、低置信度词都基于这些碎片。

### 2.2 根因（推断，先复现再改）
`Services/SpeechInput.swift` 的识别回调每次都 `self.transcript = text`，`finalWords` 也只保留最后一次 `isFinal` 的 segments。iOS 18 本地识别在停顿后会从新的一句重新开始 `bestTranscription`，前面的内容被覆盖。另外，录音中途出现的 `isFinal` 会把 `recognitionFinished` 置为 `true`，`stop()` 就不再等最后一句。
先写复现：用 `SFSpeechURLRecognitionRequest`（en-AU，`requiresOnDeviceRecognition` 与产品一致）跑一段 ≥ 90 秒、有停顿的录音，打印每次回调的 `formattedString`、`isFinal`、首个 segment 的 `timestamp`，确认是不是这个原因。报告里写复现结果；如果原因不同，停下报告，不要按下面硬改。

### 2.3 要求
1. 把"已定稿部分 + 当前这一句"拼成整段：`transcript` 显示整段（录音中实时更新也是整段），`finalWords` 是所有句子的 segments 按时间顺序拼接，`SpeechMetrics.calculate` 用拼接后的整段。
2. 拼接逻辑写成不依赖 `SFSpeech*` 类型的纯函数（放在 `SpeechInput.swift` 或 `SpeechMetrics.swift` 里），输入是每次回调的（文字、是否 final、segments），输出整段文字和词。这样可以单测。
3. `stop()` 必须等到 `endAudio()` 之后最后那一次 final（保留现有 3 秒超时）；中途的 `isFinal` 不能提前结束等待。
4. 超时没等到最后的 final 时：整段文字用"已定稿 + 最后一次部分结果"，`finalWords` 只含已定稿部分的词。
5. `speechRecognitionMetadata`（`speechDuration`、`averagePauseDuration`）只描述最后一句时不要用来算整段语速：整段语速改用首词 `timestamp` 到末词 `timestamp + duration` 计算。实现前看 `SpeechMetrics.calculate` 现有用法，写清楚改了什么。
6. Mac 端走同一段代码，不另写分支。

### 2.4 允许改动的路径
`Services/SpeechInput.swift`、`Services/SpeechMetrics.swift`、`Tests/SpeechMetricsTests.swift`、新增 `Tests/SpeechTranscriptAssemblyTests.swift`（新增文件后运行 `xcodegen generate`）。

### 2.5 测试
- 单测（纯函数）：两句话之间重新开始；中途 `isFinal` 后又有新的句子；只有部分结果没有 final；同一句的部分结果不断变长（不能重复拼接）；空回调。
- 实测（必须做，写进报告）：用 `say -v Karen` 生成一段 ≥ 90 秒、中间有 ≥ 3 次 3 秒停顿（`[[slnc 3000]]`）的英文回答音频；分别用"改前逻辑"和"改后拼接函数"跑 2.2 的复现脚本，报告两者的整段词数和原文词数。复现脚本和音频放在 `~/Project-work/isc-WD-4A/`，不进仓库，用完就删。
- iOS：`xcodebuild build` 通过即可（不装真机，真机由审核方经 Fred 同意后装）。

### 2.6 验收
单测全部通过；macOS 全部测试通过；改后整段词数 ≥ 原文词数的 90%，并且明显多于改前（若改前就不丢词，说明合成音频没复现问题，停下报告）；`git status` 只出现 2.4 的路径。

---

## 3. WD-4B：收"想说的词"，不收"听错后的词"

### 3.1 问题（实测）
自动收词把低置信度的**识别结果**收进词库：`yuppie`（Fred 说的是 ERP）、`obtuse`（Optus）、`appearance`（experience）、`pass`（parts）。另有大量 `not`、`from`、`have` 等常用词。68 个词只练了 7 个。

### 3.2 做法：复用现有的 `evaluate` 请求，不新增模型调用
1. `LLMClient.evaluatePrompt` 的 JSON 增加一个键：
   `"misheardWords": [{"heard":"exact transcript word","intended":"word the candidate most likely said"}]`
   提示词规则（英文写进 prompt）：只在结合问题、岗位 JD、简历、上下文后，transcript 里的词明显不合理、且能确定想说的词时才列出；`heard` 必须是 transcript 里的原词；`intended` 是一个英文单词或固定词组（≤ 3 词，如 `lead time`）；拿不准就不列；最多 5 个；没有就返回空数组。JD 和简历已经在系统提示里，不用另传。
2. 解析：`heard` 不在 transcript 里、`intended` 为空、`intended == heard`（忽略大小写）的条目丢掉。旧会话没有这个键，解码为空数组，不报错。
3. 面试回答卡片（`Views/InterviewView.swift` 的 `ExchangeCard`）：把现在的"识别不清：…"那一行换成"可能听错："，每项显示 `heard → intended`，每项可以点，点了把 `intended` 加进词库并打开单词练习（复用现有 `onPracticeUnclearWords` 的打开方式，改成带参数）。没有条目时这一行不显示。
4. **删除自动收词**：`Views/RootView.swift` 里 `.onChange(of: coach.session?.exchanges.last?.id)` 自动调用 `addInterviewWords` 的那段删掉；加词只在 Fred 点了之后发生。`backfillInterviewWords` 不再调用（标记已经设过，不用清）。
5. `intended` 是词组（含空格）时：`PracticeWordList.validationError` 现在不允许空格。本任务只允许单个词加进词库；词组项显示但不能点。不要改词库校验规则。
6. Fred 现有词库**不删、不改**：已经收进来的词留着，由他自己删。

### 3.3 不做
- 不改历史页"薄弱点"（`WeakPointSummary`、`WeakPointsView`）。
- 不改单词卡提示词、反馈提示词。
- 不用模型猜音素或口音。

### 3.4 允许改动的路径
`Services/LLMClient.swift`、`Models/InterviewModels.swift`、`ViewModels/WordDrillCoach.swift`、`Views/InterviewView.swift`、`Views/RootView.swift`、`Tests/EvaluatePromptSnapshotTests.swift`、`Tests/SessionStoreAndQuestionBankTests.swift`，需要时新增 `Tests/MisheardWordsTests.swift`。`Resources` 下的本地化文件只加"可能听错："这一条。

### 3.5 测试
- 提示词快照更新；解析：正常、`heard` 不在原文、`intended` 为空或等于 `heard`、缺键（旧数据）、超过 5 个只取前 5。
- 点击加词：单词加入并带 `WordOrigin`（句子取 transcript 中含 `heard` 的那句）；词组不能加；已存在的词不重复加。
- 确认收到新回答后词库不会自动变化。
- 用 LM Studio（`http://127.0.0.1:1234/v1`，`google/gemma-4-26b-a4b-qat`）跑一次真实 `evaluate`，用这段 transcript：`I understand obtuse is moving to a new SAP. I have been through the yuppie changes before and I have strong appearance in supply planning.`，岗位 JD 填 `Spares Planner at Optus, SAP ERP, inventory, lead times`。报告模型返回的 `misheardWords` 原样输出。LM Studio 没开就写"未验证"，不要编造。

### 3.6 验收
测试全部通过；真实请求能列出 obtuse→Optus 或 appearance→experience 中至少一项（没列出不算失败，但写进报告）；`git status` 只出现 3.4 的路径。

---

## 4. WD-4D：单词练习"判断不了"时不算通过

### 4.1 问题（代码路径确认，真实数据里 8 次通过暂未出现）
`Models/WordDrill.swift` `WordDrill.evaluate` 有三种情况会返回 `.clear` 却没有可信依据：
1. `words` 为空（没等到 final），第 48 行；
2. 所有词 `confidence == 0`，第 48 行；
3. 词数对不上、按词找不到 `asrWord`，`confidence == nil`，第 53 行把 `nil` 当作 `.clear`。

### 4.2 做法：不加枚举、不迁移数据
1. `DrillOutcome` 增加"判断不了"的表示（例如 `result` 改为可选，或加 `isAssessable: Bool`，选一个最小的写法）。`DrillResult` 枚举**不改**，`PracticeWords.json` 格式不变。
2. 三种情况都返回"判断不了"。目标词没对上（现在返回 `.missed` 的分支）不变。
3. `WordDrillCoach.record(answer:…)`：判断不了时**不记录** `DrillAttempt`、不请求模型反馈、不推进到句子；录音文件删除；界面在原来显示结果的位置显示"没听清，再录一次"。
4. 过关、复习日期逻辑不改（不记录就自然不影响）。

### 4.3 允许改动的路径
`Models/WordDrill.swift`、`ViewModels/WordDrillCoach.swift`、`Views/WordDrillView.swift`、`Tests/WordDrillTests.swift`、`Tests/WordDrillCoachTests.swift`；本地化文件只加"没听清，再录一次"。

### 4.4 测试
- `Tests/WordDrillTests.swift:30` 现有断言（全 0 置信度 → `.clear`）改为"判断不了"。
- 新增：`words` 为空；词数对不上且找不到对应词；正常高置信度仍是 `.clear`；低置信度仍是 `.unclear`；没对上仍是 `.missed`。
- Coach：判断不了时 `attempts` 数量不变、录音文件被删除、`isPassed` 不变。
- 旧的 `PracticeWords.json`（用现有测试夹具）能正常读出。

### 4.5 验收
测试全部通过；`git status` 只出现 4.3 的路径。

## 5. 审核方备注（执行端不用管）
- **OD-2 预案（HF 导入，Fred 2026-11-09 要求过，OD-1 之后再写规格）**：输入 `owner/repo`，先请求 `https://huggingface.co/api/models/<id>` 看文件清单和大小。必须是 MLX 格式（`config.json`、`*.safetensors`、tokenizer 文件齐全）；`model_type` 要在所链接的 `mlx-swift-lm` 版本支持范围内；受限（需登录）仓库不支持；总大小超过内存门槛直接拒绝（iOS 因内存超限被系统杀掉无法捕获，必须在下载前拦）；只允许 `huggingface.co` 的 https，按 HF 给的 sha256 校验；启用前先跑一遍 OD-0 的自动检查，不过关不启用；显示许可证。导入的模型也只服务轻量任务。
- **模型调研结论（审核方 2026-11-09）**：判断依据是 iPhone 17 Pro Max 单 App 约 6 GB（开发者论坛实测，`increased-memory-limit` 不提高；不是 Apple 官方数字）。Gemma 4 E2B 按 Fred 要求回到候选（英文提示重测）。Ternary Bonsai 8B / 4B（第一代，标准 MLX 2-bit）加入候选。排除：Bonsai 2 系列（含 Fred 在 LM Studio 手机版看到的 Ternary Bonsai 2 4B；`model_type` `prism_hadamard_qwen35`，需要激活值 Hadamard 变换，`mlx-swift-lm` 3.32.3 和 2026-11-09 的 main 都不支持，只有 Python 的 mlx-vlm 0.7.8 支持，等上游 Swift 支持再加）、1-bit Bonsai（4B/8B/27B，都要 PrismML 的 mlx-swift 分支）、Bonsai 27B（1-bit，4K 上下文峰值约 5.9 GB，要换 PrismML 的 mlx-swift 分支，iPhone 上解码约 11 tok/s）、Qwen3-8B 和 Qwen3.5 9B（权重 4.6–6 GB）、LFM2.5 8B-A1B（4.76 GB）、Ornith 9B（写代码的 agent 模型，只有 GGUF）、Apple Foundation Models（OD-0 wordCard 26.7%）、LFM3（mlx-community 没有 MLX 版，且 3.32.3 不认这个架构）。
- **OD-1 之后的待决事项**：(1) E4B 普通版在 Mac 上峰值 4.18 GiB，iPhone 单 App 上限约 6 GB，长提示时几乎没有余量，被系统杀掉无法捕获。OD-3 后看 `qat-mobile` 版能否替代。(2) 需要 Fred 在开发者账号给 iOS App ID 打开 Increased Memory Limit capability，然后才能加权限、真机安装。(3) 下载速度：OD-0 时单连接约 1.5 MB/s，Qwen 2.9 GB 要约 30 分钟；OD-1 冒烟会给出产品下载器的真实速度，慢再另立项做分段并行。
- PV-1 已通过，但还需要 Fred 用真实 OpenAI key 试一次（模型 ID 由 Fred 填）；`temperature` 不发是我的保守选择，若 Fred 觉得输出太发散，再单独加。
- `earlier.suffix(5)` 已经只带最近 5 题，`max_tokens` 只是上限不是花费，所以都不动；等 PV-1 的用量日志有真实数据再决定要不要精简 `evaluate` 的历史。
- 旧备注：单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 旧备注：如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
