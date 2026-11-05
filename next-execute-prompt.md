# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
## 本次要做的

先读 `AGENTS.md` 和第 1 节通用规则，然后做 **SA-C**（第 2 节）。三个部分按 C1 → C2（含 2.3a）→ C3 的顺序做，写一份完成报告。

| 任务 | 内容 | 完成报告 |
|---|---|---|
| SA-C | C1 训练历史删除与录音体积；C2 题库与示范回答；C3 回放控件尺寸 | `docs/handoffs/SA-C-completed.md` |

已通过：PB-1（`docs/handoffs/PB-1-review.md`）、SA-B（`docs/handoffs/SA-B-review.md`）。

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

## 2. 任务 SA-C

### 2.1 背景（Fred 2026-11-05）

1. 训练历史不能删除，录音越积越多。审核方查了 Fred 的 iPhone：7 段录音共 87 MB，却只有 2 场记录；最大的一段 47 MB。原因：
   - `Services/SpeechInput.swift:62` 用输入设备的原生格式（`format.settings`，一般是 48 kHz Float32）写 `.caf`，未压缩，约 11 MB/分钟。
   - 有几种情况录音会留下来，但没有任何记录引用它：识别为空后重录（`InterviewCoach.finishAnswer`）；评分失败后退出（`reset` 清掉 `pendingAnswer`）；第一题还没评完就退出（会话只在有回答后才保存）。
2. 要有地方放事先准备好的示范回答。非严格模式下，答题前和答题中都能选择是否显示。现在的题目全是模型临场出的，示范没地方挂。Fred 定的方案：**题库 + 模型兜底**。主问题从题库出，显示准备好的示范；追问和题库用完后由模型出题，示范由模型临时生成。
3. 回放控件（PB-1）的播放、暂停、停止按钮太小，进度条的拖动圆点太大。

### 2.2 C1：删除训练历史，控制录音体积

**删除**
- `HistoryView` 每条记录可删除：iOS 用左滑（`.swipeActions`），macOS 用右键菜单（`.contextMenu`）。删除前弹确认（`confirmationDialog`），标题「删除这次训练？」，按钮「删除」（`role: .destructive`），并说明录音会一起删除。
- `SessionStore` 新增 `delete(_ session:)`：先删该会话所有 `recordingFilename` 指向的文件，再删会话 JSON。文件已不存在不算错误；其他错误要抛出，界面用 alert 显示。
- 删除后刷新列表。

**清理孤儿录音**（孤儿录音：没有任何会话引用的录音文件）
- 写一个纯函数：输入录音文件名和修改时间、所有会话引用的文件名集合、当前时间，输出要删的文件名。规则：没被引用，**而且**修改时间早于 24 小时前。设 24 小时门槛，是为了不删正在进行、还没保存的回答。
- `HistoryView` 每次加载列表时执行一次清理。被引用的文件绝不能删；拿不到修改时间的文件不删。

**新录音改成压缩格式**
- `SpeechInput` 写文件改成 AAC：扩展名 `.m4a`，设置 `AVFormatIDKey: kAudioFormatMPEG4AAC`、`AVSampleRateKey` 和 `AVNumberOfChannelsKey` 沿用输入格式、`AVEncoderBitRateKey: 64000`。`SessionStore.newRecordingURL()` 同步改扩展名。
- 识别仍然直接用麦克风缓冲区，不受文件格式影响。
- 旧的 `.caf` 照常能回放，不做转换。
- 确认停止录音后文件已经写完、关闭（`AVAudioFile` 已释放），回放不会读到半截文件。

**显示占用**
- 历史列表底部一行：`录音共 X MB`（`ByteCountFormatter`），统计 `Recordings` 目录下的全部文件。

### 2.3 C2：题库与示范回答

**数据**
- 新模型 `QuestionBankItem: Codable, Identifiable, Equatable { id: UUID; question: String; modelAnswer: String }`。
- 存成 `Documents/InterviewSpeakingCoach/QuestionBank.json`，读写放在 `SessionStore` 或同文件里的一个小 `enum`，写法和会话一样（原子写入）。
- `InterviewExchange` 新增可选字段 `modelAnswer: String?`、`modelAnswerSource: ModelAnswerSource?`（`bank` / `generated`）、`modelAnswerShown: Bool?`。旧 JSON 必须仍能解码。

**题库编辑**（设置页「岗位与模型」新增一节，进入 `QuestionBankView`）
- 列表显示问题；可新增、编辑（问题用 `TextField`，示范用 `TextEditor`）、删除（iOS 左滑、macOS 右键）。
- 导入 Markdown：用 `fileImporter` + `DocumentTextImporter`（先经过 2.3a 的统一处理）。格式是每个以 `## `（两个井号加一个空格，在行首）开头的行为一道问题，到下一个这样的行之前的文字是示范回答（去掉首尾空白）。第一个 `## ` 之前的内容（如 `# 标题`）忽略；`### ` 等更深的标题行不算新问题，属于示范正文。示范回答在界面上按纯文本显示，不渲染 Markdown。问题文字相同（去首尾空白、不分大小写）的，覆盖原来的示范；其余追加。解析写成纯函数。
- 导入时用 `confirmationDialog` 选方式：「合并」（上面的规则）或「替换全部」（清空题库后只留文件里的题）。完成后用 alert 显示结果：合并显示「新增 N 题，更新 M 题」，替换显示「共 N 题」。
- 导出 Markdown：用 `fileExporter`，文件名 `QuestionBank.md`，格式和导入完全一样（每题 `## 问题`、空一行、示范回答，题与题之间空一行），按列表顺序。生成文字写成纯函数。目的：Markdown 文件作为总稿，iPhone 和 Mac 两边的题库靠它保持一致。

**出题**（题库非空时，严格和非严格模式都用；题库为空时行为和现在完全一样）
- 每场开始时把题库打乱，作为本场的主问题顺序；本场内不重复。
- 第一题：取题库第一题，不再调 `firstQuestion()`。
- 评完一题后：
  - 模型返回 `isFollowUp == true` 且 `nextQuestion` 非空 → 用模型的追问；
  - 否则题库还有题 → 取题库下一题；
  - 否则 → 用模型的 `nextQuestion`，没有就用现有的本地备用题。
- 把"下一题从哪来"写成纯函数并测试。
- 不改 `evaluate` 的提示词和评分逻辑。

**示范的显示**（只在非严格模式）
- 问题卡片（`questionPanel`）里，在「重听面试官提问」旁边加一个切换按钮 `Label("示范回答", systemImage: "text.book.closed")`。打开时，问题下方展开示范；状态存在 `AppSettings.showModelAnswer`，换题后保持，Fred 关掉为止。
- **答题前和录音中都能开关、都能看。** 示范区高度上限约 220 pt，超出时在内部滚动，保证下方的录音按钮和转写面板仍在屏幕内。
- 来源：
  - 当前题来自题库 → 直接显示题库的示范；
  - 追问或模型出的题 → 第一次打开时调用新的 `LLMClient.modelAnswer(question:)` 生成，显示加载状态；失败时在示范区显示错误和「重试」。同一道题只生成一次（缓存在 `InterviewCoach`）。示范开关一直开着时，换到模型出的题就自动生成。
  - 模型生成的示范，在示范区顶部标「模型生成」。这条标注要保留，因为它说明这段不是 Fred 准备的、没有核对过。
- `modelAnswer(question:)` 用现有系统提示（岗位、简历）。要求：自然口语英语，120–180 词，只用简历和岗位里已有的事实，不编数字、职责或结果（和 `suggestedAnswer` 的约束一致）；纯文本，不要 markdown。`temperature`、超时沿用现有设置。
- 保存回答时，把当时的示范文字、来源、是否显示过写进 `InterviewExchange`。
- 严格模式下不显示按钮，也不生成示范。
- 复盘：`ExchangeCard` 里如果有 `modelAnswer`，用默认收起的 `DisclosureGroup("示范回答")` 显示，放在现有「改进示范」之前。

### 2.3a 三类 Markdown 文件的统一处理（JD、简历、题库）

现状：JD 和简历用 `DocumentTextImporter.read` 按 UTF-8 读出全文，原样替换对应文本框，再原样放进系统提示，各截取前 9000 个字符（`Services/LLMClient.swift:219-220`），超出的部分静默丢掉。三类文件要走同一套读取规则：

- `DocumentTextImporter` 读 `.md` / `.txt` 后统一做两件事（写成纯函数）：去掉开头的 UTF-8 BOM；把 `\r\n` 和 `\r` 换成 `\n`。PDF 不变。
- JD 和简历仍是自由格式的 Markdown，原样保存、原样发给模型，不解析结构。
- 导入 JD 或简历时，如果统一处理后超过 9000 个字符，导入照常完成，再用 alert 提示「已导入。超过 9000 字符的部分不会发给模型。」。把 9000 提成一个命名常量，`PromptLibrary` 和这里共用。
- 题库按 2.3 的格式解析。
- 给 Fred 的写作格式见 `docs/MARKDOWN_FORMATS.md`，App 的行为必须和它一致。测试用的示例文件照它写。

### 2.4 C3：回放控件尺寸

- 回放控件在加载后单独占一行，放在「秒 · WPM」那一行下面，进度条用满整行宽度。未加载时「回听」按钮位置不变。
- 播放/暂停、停止按钮：图标 `.font(.title2)`，点击区域至少 44×44 pt（`.frame(minWidth: 44, minHeight: 44)` + `.contentShape(Rectangle())`）。
- 进度条：系统 `Slider` 的圆点改不小，换成自绘的细进度条，写在 `Views/InterviewView.swift` 里：
  - 轨道高 4 pt，已播放部分用强调色；圆点直径 12 pt；整行点击区域高 44 pt；
  - 点击或拖动都能跳转，拖动中用本地值显示、松手时调 `seek`（保留 PB-1 的防抢回行为）；拖动时右侧时间跟着手指走；
  - 无障碍：`accessibilityLabel("回放进度")`，`accessibilityValue` 读当前时间，`accessibilityAdjustableAction` 每次前后 5 秒。
- 时间格式和等宽数字照旧。

### 2.5 允许改动的路径
- `Models/InterviewModels.swift`
- `Services/SessionStore.swift`、`Services/DocumentTextImporter.swift`、`Services/SpeechInput.swift`、`Services/LLMClient.swift`、`Services/AppSettings.swift`、`Services/SpeechOutput.swift`
- `ViewModels/InterviewCoach.swift`
- `Views/InterviewView.swift`、`Views/HistoryView.swift`、`Views/SettingsView.swift`，新增 `Views/QuestionBankView.swift`
- `Tests/`（可新增测试文件）
- 新增文件后运行 `xcodegen generate`；`project.pbxproj` 只允许由它改动。不改 `project.yml`、`Support/`、`Resources/`。

### 2.6 测试（`Tests/`）
- 孤儿录音清理：被引用的不删；未引用但不到 24 小时的不删；未引用且超过 24 小时的删；修改时间缺失的不删。
- `SessionStore.delete`：在临时目录里建一个会话和两段录音，删除后三个文件都不在；录音文件本来就不存在时不报错。（如果 `SessionStore` 的目录写死了，加一个可传入根目录的内部函数来测，不改对外行为。）
- 文本统一处理：带 BOM 的文字去掉 BOM；`\r\n` 和 `\r` 都变成 `\n`。
- Markdown 导入解析：两道题；第一个 `## ` 之前的文字被忽略；`### ` 行留在示范正文里；用 `\r\n` 换行的文件结果相同；空示范；和已有问题同名（大小写、空白不同）时覆盖；新题追加。
- 导出再导入：导出的文字用"替换全部"导回，得到的问题和示范与原题库完全相同（含多段落示范、含 `#` 字符但不是行首 `## ` 的示范）。
- 下一题选择：追问优先；没有追问取题库下一题；题库用完用模型的题；两者都没有用备用题；题库为空时和原行为一致。
- `InterviewExchange`、`CoachReview` 的旧 JSON（没有新字段）仍能解码；新字段能来回编码。
- 现有 19 个测试保持通过。

### 2.7 验证（全部要跑，结果写进完成报告）
```
cd /Users/fredcu/Project/InterviewSpeakingCoach
xcodegen generate
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-SA-C/dd.noindex test
xcodebuild -project InterviewSpeakingCoach.xcodeproj -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-SA-C/dd.noindex build
```
- macOS 测试写明测试数和失败数；iOS 只编译。
- 模拟器截图（复用 `Test - iPhone 18 Pro Max`，`3A6C7AAC-6E98-4124-8916-ADDA5437A7AA`，不新建、不 erase）：装 App 后，先在题库里加一道示范较长的题，切到非严格模式，截两张图：答题前示范展开、录音中示范展开（模拟器没有麦克风输入也可以，只看布局）。截图存到 `~/Project-work/isc-SA-C/`，报告写路径。用完 `xcrun simctl terminate 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios`。
- 回放控件和删除功能需要已有录音，模拟器上做不到就写"未验证"，由 Fred 在 iPhone 上试。
- 报告逐条写出：删除、孤儿清理、AAC 写入、出题顺序、示范显示和生成、回放控件分别在哪段代码（文件:行）。

### 2.8 不做
- 不转换已有的 `.caf`；不加"一键清空"；不做按岗位分组的题库。
- 不改评分提示词、识别配置；不做 SA-B 后续的识别实验（已搁置）。
