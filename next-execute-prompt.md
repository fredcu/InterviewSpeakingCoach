# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
## 本次要做的

先读 `AGENTS.md` 和第 1 节通用规则，然后做 **PH-1**（第 2 节）：按 2.3 → 2.7 的顺序做，写一份研究报告和一份完成报告。**只做 Mac 上的离线实验，不改 App 代码。**

**规格已修订（2026-11-06，见 2.10）**：上一次执行因 OpenPronounce 需要白名单外的第二个模型和联网 TTS 而正确停下。修订后去掉 M1，固定 Torch 版本，照修订后的规格重新执行。`docs/handoffs/PH-1-completed.md` 里已有的停止报告保留，在末尾追加「重新执行」一节。1.1 节第 2 条改为：工作区只应有这份停止报告。

| 任务 | 内容 | 产出 |
|---|---|---|
| PH-1 | 音素评分离线实验：用中文母语者真人语料比较 3 种判法（M0、M2、M3），决定能否接进发音练习 | `docs/research/PH-1-phoneme-scoring.md`、`docs/handoffs/PH-1-completed.md` |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1（审核见 `docs/handoffs/<任务>-review.md`）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 无输出。

   任一不符就停下，报告实际输出，不要自行修正。
3. 临时目录：`~/Project-work/isc-<任务编号>/`。

### 1.2 不做
- 不提交、不推送、不建分支或 worktree、不 `git reset` / `git clean` / `git add -A`。
- 不装真机、不改 LM Studio 设置、不碰兄弟项目。
- 只改任务里"允许改动的路径"；超出时先停下，在报告里说明理由。

### 1.3 构建清理
按 `AGENTS.md`「构建产物」：
- 每次 `xcodebuild` 传 `-derivedDataPath ~/Project-work/isc-<任务编号>/dd.noindex`；结束时先打印完整字面路径，再删除该路径。
- 运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删除列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删）。再跑一次，报告删了几个、共多大。

### 1.4 完成报告
- 写到上表"完成报告"一栏的路径，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
- 不要改本文件；任务状态由审核方更新。
- 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
- 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。

---

## 2. 任务 PH-1：音素评分离线实验

### 2.1 背景

- 发音练习页（PR-1）现在只能根据识别出来的文字、置信度和停顿推测"哪些词可能没被听清"，不能判断音素。Fred 2026-11-05 决定做音素评分（`docs/SPEECH_ASSESSMENT_PLAN.md` 第 6 节）。
- SA-B 试过音素识别（PH：`facebook/wav2vec2-lv-60-espeak-cv-ft` 贪心解码，目标词里任一音素不一致就标错），正常词误报 54%，不能用（`docs/research/SA-B-asr-verbatim.md`）。原因分析和候选方案见 `docs/research/SA-B-followup-solutions.md`「发音：少误报」和「建议的下一轮识别实验」两节，先读。
- 发音练习是**朗读已知句子**，目标文字是确定的。这正是 GOP（发音好坏分数：音频对"该读的音素"的支持程度）和强制对齐最适合的场景，比自由回答容易得多。
- 本任务只回答一个问题：**有没有一种判法，在中文母语者真人录音上误报够低、速度够快，值得接进 App？** 接进 App 是下一个任务（PH-2），本任务不做。

### 2.2 允许改动和下载的范围

- 新增目录 `tools/phoneme-lab/`：实验脚本（Python）、`requirements.txt`（版本写死）、`README.md`（怎么复跑）。不改 App 的任何源码、工程和测试。
- 新增 `docs/research/PH-1-phoneme-scoring.md`、`docs/handoffs/PH-1-completed.md`。
- 工作目录 `~/Project-work/isc-PH-1/`：venv、数据、模型缓存、中间结果都放这里。设 `HF_HOME=~/Project-work/isc-PH-1/hf`，不往 `~/.cache` 写大文件。
- **只允许下载以下内容**（Fred 派发本任务即视为同意）；需要别的就停下报告：

| 内容 | 来源 | 许可证 | 大小 |
|---|---|---|---|
| speechocean762 | OpenSLR 101（`speechocean762.tar.gz`），或 Hugging Face `mispeech/speechocean762` | CC BY 4.0 | 约 520 MB |
| `facebook/wav2vec2-lv-60-espeak-cv-ft` | Hugging Face | Apache-2.0 | 约 1.3 GB |
| `torch==2.8.0`、`torchaudio==2.8.0`、和它们兼容的 `transformers`，以及 `numpy`、`soundfile` 等 Python 包 | PyPI，装在 venv 里（版本全部写死在 `requirements.txt`） | 各自开源许可 | — |

- `espeak-ng` 已在 `/opt/homebrew/bin/espeak-ng`，不要重装。
- venv 用 `/opt/homebrew/bin/python3.11 -m venv ~/Project-work/isc-PH-1/venv` 建（Torch 2.8 不支持 3.14/3.15）。不下载新的 Python。
- 不参考、不复制没有许可证的代码（例如 `frank613/CTC-based-GOP`）；可以照论文方法自己写。
- 下载的数据当作不可信：解压到它自己的空目录；脚本放在 `tools/phoneme-lab/`，用 `python -I` 运行，不在数据目录里执行任何东西。
- 总磁盘占用不超过 6 GB，报告里写实际大小。

### 2.3 数据

- speechocean762：250 名中文母语者朗读英语，每句有人工打的词级和音素级分数。音素分 `phones-accuracy` 是 5 人平均，0–2 分（2 = 正确，1 = 有口音，0 = 错或漏读）。
- 判"发错"的标准：**音素分 < 1.0**（多数评分人判错）为主标准；另报 **< 1.5** 作为副标准。词级：词内任一音素按主标准发错，即该词发错。
- 划分：从官方 train 里随机取 500 句做**校准集**（只用来定阈值），从官方 test 里随机取 1000 句做**测试集**（只用来报结果）。随机种子写死，句子 ID 列表存进工作目录。所有数字只在测试集上报。
- speechocean762 用 ARPAbet 音素，模型输出 IPA（eSpeak 风格）。写一张 ARPAbet → IPA 对照表放在 `tools/phoneme-lab/`，在报告里列出有歧义的音素和你的处理方式（例如 `AH0`/`AH1`、`ER`、带重音的元音）。

### 2.4 三种判法

全部用同一个声学模型 `wav2vec2-lv-60-espeak-cv-ft`，这样差别只来自判法。

| 编号 | 判法 | 说明 |
|---|---|---|
| M0 | SA-B 的 PH 原法 | 贪心解码出音素串，和参考音素对齐，不一致就判错。作为最差基线 |
| M2 | GOP | 用 `torchaudio.functional.forced_align`（2.8.0 里已标弃用但可用，警告不用处理）把音频强制对齐到参考音素，按每个音素片段的 CTC 后验算 GOP（参考音素的平均对数后验减去该片段内最佳竞争音素的平均对数后验，或论文里等价的定义，报告写清公式）。阈值在校准集上选：先固定「正常音素误报率 ≤ 10%」，再看召回 |
| M3 | 二选一混淆验证 | 只检查中文母语者常见的混淆：`θ/s`、`θ/t`、`ð/d`、`ð/z`、`v/w`、`r/l`、`ʃ/s`、`n/l`、词尾辅音漏读、长短元音 `iː/ɪ`。对参考里含这些音素的位置，生成混淆版音素串，两版分别强制对齐，比较对数似然；混淆版明显更好（差值超过在校准集上选的阈值）才判错。只对这些位置给结论，其余位置不判 |

### 2.5 要报的数字（测试集）

对每种判法：

- **音素级**：精确率（标成错的里面，人工也判错的比例）、召回率、F1、**正常音素误报率**；主、副两个标准各一套。M3 只在它检查的位置上算，同时报它覆盖了多少比例的人工判错音素。
- **词级**：同上四项（词内有一个音素判错即词判错）。
- **按混淆类型**（2.4 M3 那张表的类型）：每类的精确率、召回率、样本数。
- **速度**（本机，模型已加载后）：每句平均耗时和 95 分位，按句长分 ≤ 10 词 / 11–30 词两组；另报模型冷加载时间和峰值内存。
- 一张小表：从测试集里挑 10 句（含好、中、差各几句），逐词列出人工判定和每种判法的判定，方便 Fred 直观看。

### 2.6 能否接进 App 的门槛

满足以下全部才建议做 PH-2，在报告里逐条写是否满足：

1. 词级（主标准）**正常词误报率 ≤ 10%**；
2. 词级精确率 ≥ 0.6；
3. 词级召回率 ≥ 0.4（M3 按它覆盖的范围算，并单独写覆盖率）；
4. 11–30 词的句子，加载后每句 95 分位耗时 ≤ 2 秒。

三种判法都不满足时，写清差多少、最接近的是哪一种、还能怎么改（例如换模型、组合 M2 和 M3），不要为了过门槛调整测试集或标准。

### 2.7 研究报告 `docs/research/PH-1-phoneme-scoring.md`

用中文写，给 Fred 看得懂：

1. 结论放最前面：哪种判法最好、是否过门槛、建议做不做 PH-2。
2. 数据、划分、标准、三种判法各一段；说明为什么没跑 OpenPronounce（见 2.10），并引用它作者自己写的「标出的错词里只有约 1/5 人工也判为错」作为参考，注明这是作者的说法、不是本实验测的。
3. 2.5 的全部数字和 10 句对照表。
4. 已知局限（例如 speechocean762 是朗读儿童和成人混合、和 Fred 的口音不完全一样；eSpeak 参考读音是美式还是英式，对澳洲口音面试是否合适）。
5. **如果过门槛**：PH-2 的接入设计草案（只写设计，不写代码）：Mac 上跑一个本地 HTTP 服务（和 LM Studio 同样的用法，iPhone 经局域网调用 `192.168.1.249`），接口（输入：音频文件 + 目标句；输出：每个词、每个音素的判定和分数），发音练习页怎么显示（逐词标色、点词看是哪个音素），模型点评怎么用这些结果；服务的启动、端口、失败时 App 怎么退回到现在的文字判断。
6. 复跑方法：`tools/phoneme-lab/README.md` 的命令，结果文件路径和 SHA-256。

### 2.8 不做

- 不改 App 代码、工程、测试；不 `xcodebuild`；不装真机或模拟器。
- 不录 Fred 的声音、不读 App 容器里的录音。
- 不上传任何音频到云端。
- 不改 LM Studio 设置。

### 2.9 完成与清理

- 完成报告 `docs/handoffs/PH-1-completed.md` 按 `AGENTS.md`「交接格式」写，含：实际下载了什么、多大、放在哪；实际运行的命令和耗时；未验证的部分。
- 工作目录里的数据、模型和 venv **保留**（PH-2 可能要用），报告里写总大小和删除命令，由 Fred 决定是否删。
- 本任务不构建 App，1.3 节的 `mdfind` 清理照样跑一遍并报告结果。
- 总结最后一行 `完成时间：HH:MM`（运行 `date '+%H:%M'` 读取）。

### 2.10 规格修订（2026-11-06，审核方）

上一次执行的停止报告（`docs/handoffs/PH-1-completed.md`）指出：

1. OpenPronounce 提交 `74bc17ea406e` 还要下载 `facebook/wav2vec2-large-960h`（约 1.2 GB），默认用 gTTS 联网合成参考读音；
2. `torchaudio.functional.forced_align` 在 2.8 标为弃用、2.9 移除。

处理：

- **去掉 M1（OpenPronounce）。** 理由：它要多一个模型和联网或另装的 TTS，破坏「同一个声学模型、离线」的对照条件；按 `docs/research/SA-B-followup-solutions.md` 的调研，它的音素部分用的也是 `wav2vec2-lv-60-espeak-cv-ft`，作者自己报的精确率约 1/5，作为基线的信息量不大。M0 已经是基线。编号 M2、M3 不改，方便对照旧文档。
- **固定 `torch==2.8.0`、`torchaudio==2.8.0`，用 Python 3.11。** 如果这两个版本在本机装不上，不要换别的版本：改用自己写的 CTC 强制对齐（标准 Viterbi 动态规划，几十行），放在 `tools/phoneme-lab/`，并在 README 里写明；两种情况都在报告里写实际用的是哪个。
- 下载白名单以 2.2 节修订后的表为准，没有其他新增。


---

## 3. 任务 QS-1：非严格模式自选题库题目（Sonnet 子进程并行做，外部执行端不做本节）

### 3.1 背景（Fred 2026-11-06）

非严格模式下，题库非空时，Fred 想自己挑几道题练，而不是随机出题。

### 3.2 行为

- **入口**：`InterviewView` 的 `.idle` 阶段，「开始模拟面试」下面加一个 `.bordered` 按钮 `Label("从题库选题", systemImage: "checklist")`。只在非严格模式（`settings.strictMode == false`）且题库非空时显示。`.finished` 阶段的「开始新一轮」旁边同样加这个按钮（同样条件）。
- **选题 sheet**：列出全部题库题目（按题库顺序），点一行切换勾选（勾选用 `Image(systemName: "checkmark")` 放在行尾）。工具栏：「取消」、「开始」（没选时禁用）；另有「全选」/「全不选」切换。选择存在 sheet 的本地状态，不持久化。
- **选题模式的一场面试**：
  - 主问题 = 所选题目，按题库顺序，不打乱；
  - **不追问**：评完后下一题 = 所选的下一题，忽略模型返回的 `nextQuestion` / `isFollowUp`；所选题目答完 = 最后一题（显示「完成面试」）；
  - 这一场的 `targetQuestions` = 所选题数（不改 `AppSettings.targetQuestions`）；
  - 示范回答照常用题库的；FB-1 的「下一题 / 重答这一题」、重答计数、`.reviewed` 流程全部照旧。
- 普通「开始模拟面试」和 WK-1 的「练这道题」行为不变。
- 选题模式标记只在本场内有效，`start`（普通开始）、`reset` 清掉。

### 3.3 写法

- `InterviewCoach.start(settings:firstQuestion:selectedQuestions:)`，`selectedQuestions: [QuestionBankItem]? = nil`；`nil` 时完全是现在的行为。
- "选题模式下下一题是什么"写成纯函数（或扩展现有 `nextStep`），单测覆盖：所选题按顺序出；不追问；最后一题后为空；重答不改变存好的下一题。
- 选题 sheet 放在新文件 `Views/QuestionPickerView.swift`。

### 3.4 允许改动的路径

- `ViewModels/InterviewCoach.swift`、`Views/InterviewView.swift`、新增 `Views/QuestionPickerView.swift`、`Models/InterviewModels.swift`（如需）、`Tests/`。
- 新增文件后运行 `xcodegen generate`。**不要碰** `tools/phoneme-lab/`、`docs/research/`、`docs/handoffs/PH-1-*`（外部执行端正在做 PH-1）。

### 3.5 验证

```
cd /Users/fredcu/Project/InterviewSpeakingCoach
xcodegen generate
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-QS-1/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-QS-1/dd.noindex build
```

- 写明测试数和失败数（现有 56 个保持通过）。不装真机、不装 `/Applications`、不启动模拟器。按 1.3 清理（`mdfind` 列出的 `/Applications/InterviewSpeakingCoach.app` 是 Fred 的安装，不删）。
- 完成报告 `docs/handoffs/QS-1-completed.md`，按 `AGENTS.md` 交接格式，写出入口、sheet、选题模式出题、`targetQuestions` 处理分别在哪段代码（文件:行）。最后一行 `完成时间：HH:MM`。
