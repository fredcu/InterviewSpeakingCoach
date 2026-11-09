# L10N-1 完成报告

- 任务：L10N-1 界面中英双语（设置里选「跟随系统 / 中文 / English」）
- 角色：实现端（外部执行端）
- 基线 HEAD：`3e3cc34`（本批第 1 个任务 EN-1 的改动未提交，仍在工作区）
- 分支：`main`

## 实际改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Models/InterviewModels.swift
 M InterviewSpeakingCoach/Models/PracticeWord.swift
 M InterviewSpeakingCoach/Models/WeakPointSummary.swift
 M InterviewSpeakingCoach/Services/AppSettings.swift
 M InterviewSpeakingCoach/Services/DocumentTextImporter.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Services/SpeechInput.swift
 M InterviewSpeakingCoach/Support/iOS-Info.plist
 M InterviewSpeakingCoach/Support/macOS-Info.plist
 M InterviewSpeakingCoach/Tests/PronunciationPracticeTests.swift
 M InterviewSpeakingCoach/Tests/ProviderTests.swift
 M InterviewSpeakingCoach/Tests/SessionStoreAndQuestionBankTests.swift
 M InterviewSpeakingCoach/Tests/WordDrillTests.swift
 M InterviewSpeakingCoach/ViewModels/InterviewCoach.swift
 M InterviewSpeakingCoach/ViewModels/WordDrillCoach.swift
 M InterviewSpeakingCoach/Views/HistoryView.swift
 M InterviewSpeakingCoach/Views/InterviewView.swift
 M InterviewSpeakingCoach/Views/PronunciationView.swift
 M InterviewSpeakingCoach/Views/QuestionBankView.swift
 M InterviewSpeakingCoach/Views/QuestionPickerView.swift
 M InterviewSpeakingCoach/Views/RootView.swift
 M InterviewSpeakingCoach/Views/SettingsView.swift
 M InterviewSpeakingCoach/Views/WeakPointsView.swift
 M InterviewSpeakingCoach/Views/WordDrillView.swift
 M InterviewSpeakingCoach/project.yml
?? InterviewSpeakingCoach/Resources/InfoPlist.xcstrings
?? InterviewSpeakingCoach/Resources/Localizable.xcstrings
?? InterviewSpeakingCoach/Tests/LocalizationTests.swift
?? InterviewSpeakingCoach/docs/handoffs/EN-1-completed.md
```

（`project.pbxproj` 是 `xcodegen generate` 生成的，没有手改。`EN-1-completed.md` 是上一个任务的报告。）

要点：

- `project.yml`：`options.developmentLanguage: zh-Hans`。改后运行了 `xcodegen generate`（因为新增了 `Tests/LocalizationTests.swift` 和两个 `.xcstrings`）。
- `Services/AppSettings.swift`：新增 `AppLanguage { system, zhHans, en }`、纯函数 `AppLanguage.resolved(preference:preferredLanguages:)`、`AppLanguage.current`、`AppLanguage.locale`、全局 `L(_:)`；`AppSettings` 新增 `appLanguage`（UserDefaults 键 `appLanguage`，默认 `.system`）。
- `Views/RootView.swift`：根视图加 `.environment(\.locale, settings.appLanguage.locale)`。
- `Views/SettingsView.swift`：在「模型服务」分组之前加「语言」分组，一个 `Picker`，选项「跟随系统」/`Text(verbatim: "中文")`/`Text(verbatim: "English")`，无其他说明文字。
- 视图字面量（`Text`/`Label`/`Button`/`Section`/`Picker`/`Toggle`/`TextField`/`Stepper`/`ContentUnavailableView`/`.navigationTitle`/`.alert`/`.confirmationDialog`）保持中文字面量当键，靠环境 locale 切换。
- 非视图文字与 `Text()` 里传 String 的地方改用 `L(...)`：`LLMError` 全部文案、`connectivityCheck` 结果、`SpeechInput` 的 5 个错误、`DocumentTextImporter`、`PracticeWordError`、`InterviewCoach` 的 `connectionStatus`/`errorMessage`、`WordDrillCoach.nextActionTitle`、`GrammarIssueType.displayName`、`CoachReview.dimensions` 标签、`WeakPointSummary.Range.title`、`InterviewAnswerNumbering` 的 `Q… · 重答 …`、History/Interview/Pronunciation/WordDrill/QuestionBank/QuestionPicker/WeakPoints/Settings 里以 String 形式传入的标题与 `accessibilityLabel`。
- `Services/LLMClient.swift`：`wordDrillFeedbackPrompt` 里「标准音」「慢速」「对比」改为 `L(...)` 取值；按钮名英文用 `Listen`/`Slow`/`Compare`，与 `Views/WordDrillView.swift` 里三个按钮的英文译文一致（`标准音`→`Listen`、`慢速`→`Slow`、`对比`→`Compare`、`听标准`→`Listen`）。
- `Resources/Localizable.xcstrings`：源语言 `zh-Hans`，218 个键，全部有 `en`。`Resources/InfoPlist.xcstrings`：4 个键（`CFBundleDisplayName`、三个用途说明），`en` 保持原文。

## 实际运行的命令和结果

1. `xcodegen generate` → `Created project at …/InterviewSpeakingCoach.xcodeproj`
2. `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-L10N-1/dd.noindex build` → `** BUILD SUCCEEDED **`
3. `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-L10N-1/dd.noindex test`
   - 第 1 次：3 个失败（`LLMError` 里 4 条 `serverError(...)` 文案漏了包 `L()`；答案编号测试拿不带插值的键比较），已修。
   - 第 2 次：`** TEST SUCCEEDED **`，112 条（此时 `LocalizationTests.swift` 还没进工程）。
   - 补 `@MainActor` 并重新 `xcodegen generate` 后最终：`Executed 116 tests, with 0 failures (0 unexpected)`，`** TEST SUCCEEDED **`。
4. `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-L10N-1/dd.noindex build` → `** BUILD SUCCEEDED **`
5. 键完整性脚本（`~/Project-work/isc-L10N-1/verify_keys.py`）：把源码里所有本地化字面量按「插值/格式符统一成占位符」归一化后与 catalog 键比对 → `catalog keys: 218`、`used literals matched: 213`、`missing: 0`。
6. 截图：
   - macOS（自己构建的 Debug 版，用 `--args -appLanguage zh-Hans|en` 传启动参数，不写 Fred 的偏好）：
     `~/Project-work/isc-L10N-1/shots/macos-interview-zh.png`、`macos-interview-en.png`（这张实际落在设置页）。
   - iOS 模拟器 `Test - iPhone 18 Pro Max`（`3A6C7AAC-6E98-4124-8916-ADDA5437A7AA`）：`xcrun simctl install` + `launch … -appLanguage zh-Hans|en` + `simctl io … screenshot`：
     `~/Project-work/isc-L10N-1/shots/ios-interview-zh.png`、`ios-interview-en.png`。用完执行了 `xcrun simctl terminate 3A6C7AAC-6E98-4124-8916-ADDA5437A7AA net.icuai.interviewspeakingcoach.ios`，没有新建、没有 erase 模拟器。
   - 截图前 `pgrep -x InterviewSpeakingCoach` 无输出（Fred 的 `/Applications/InterviewSpeakingCoach.app` 没运行）；截完 `pkill -x InterviewSpeakingCoach` 退出了我启动的进程。
7. 验证到的效果：中文界面（macOS/iOS）标签栏、面试页文案都是中文；英文界面全部英文，含设置页新增的「Language」分组与 `Model ID (blank uses the first model)`；iOS 标签栏 `Interview practice / Pronunciation / History / Settings`。

## 未能完成 / 已知限制

- **设置页（中文）、单词训练页的中英截图没抓到**。这台机器不允许程序化交互：`osascript` 报 `osascript is not allowed assistive access. (-1719)`，用 CGEvent 发点击也没有反应（指针能移动，点击不生效）。App 内 TabView 切换和语言 `Picker` 都无法脚本化，只能截启动后当前可见的页。macOS 的 `macos-interview-en.png` 正好是英文设置页，中文设置页没抓到。
- **「切换后立即生效」没有做视觉验证**（规格 5.3.3 的最小验证做不到，原因同上）。实现方式是 `.environment(\.locale, …)` + `@Published appLanguage`，理论上切换立即刷新，但没实际点过一次。
- 已显示的状态文字（`connectionStatus`、`openAIStatus`、`errorMessage` 等）切换语言后要等下一次刷新才变，是规格写明的已知限制。
- 英文界面在小屏 iPhone 上有没有换行/截断没有逐页检查。截到的两处观察：iOS 导航标题 `Interview Speaking Coa…`（`CFBundleName` 原文，本来就长），macOS 设置页 `Access token (recommended with LAN access)` 左侧被窗口裁掉（没改布局）。
- 真机没看过。

## 遗留问题

- `Text("识别不清：" …)`、`Text("，听成：…")` 这类拼接句里，列表分隔符仍是中文顿号「、」（例如英文界面 `Unclear: sink (30%)、thing (12%)`）。规格没写到，未改，需要的话单独立项。
- `L("模型服务错误：\(reason)")` 里的 `reason` 可能是模型服务返回的原始英文错误，不翻译（符合 5.3.8）。
- `InfoPlist.xcstrings` 只覆盖 `CFBundleDisplayName` 与三条用途说明；`CFBundleName` 仍是 `Interview & Speaking Coach`，iOS 导航标题因此显示英文原文（`Interview Speaking Coa…`），不是本次翻译遗漏。

- `Support/iOS-Info.plist`、`Support/macOS-Info.plist`：`CFBundleDevelopmentRegion` 改为 `$(DEVELOPMENT_LANGUAGE)`；`CFBundleDisplayName` 改为「面试口语教练」，三个用途说明改为中文。

## 翻译对照表（中文 → 英文）

共 218 个键，全部有 `en` 译文；下表按键第一次出现的文件分组（同一个词出现在多个界面时归到第一个文件）。

### 训练历史 / 面试复盘（HistoryView）

| 中文 | English |
|---|---|
| %lld / %lld 题 | %lld / %lld questions |
| 删除 | Delete |
| 删除这次训练？ | Delete this session? |
| 刷新 | Refresh |
| 取消 | Cancel |
| 完成一轮面试后，录音和反馈会保存在本机。 | Recordings and feedback are saved on this device after each interview. |
| 已结束 | Finished |
| 弱项汇总 | Weak points |
| 录音会一起删除。 | The recording is deleted too. |
| 录音共 %@ | Recordings: %@ |
| 录音无法播放 | Can't play the recording |
| 无法删除训练 | Can't delete the session |
| 未知错误 | Unknown error |
| 清理未引用录音失败：%@ | Couldn't clean up unused recordings: %@ |
| 确定 | OK |
| 还没有训练记录 | No practice sessions yet |
| 进行中 | In progress |
| 面试复盘 | Interview review |

### 面试训练（InterviewView）

| 中文 | English |
|---|---|
| %lld WPM | %lld WPM |
| %lld WPM（估算） | %lld WPM (estimate) |
| %lld 秒 | %lld s |
| %lld 道题 | %lld questions |
| 下一题 | Next question |
| 严格模拟 | Strict simulation |
| 严格模拟中：已保存 %lld 段回答。结束后展示评分和纠正。 | Strict mode: %lld answers saved. Scores and corrections appear at the end. |
| 从题库选题 | Pick a question from the bank |
| 停止 | Stop |
| 准备好后点击「开始面试」。面试官将用英语逐题提问。 | When you're ready, tap Start interview. The interviewer asks questions in English, one at a time. |
| 发生问题。请检查提示和模型设置。 | Something went wrong. Check the prompt and the model settings. |
| 回听 | Listen back |
| 回放进度 | Playback progress |
| 回答记录 | Answers |
| 完成面试 | Finish interview |
| 开始新一轮 | Start a new interview |
| 开始模拟面试 | Start interview |
| 开始说话 | Start speaking |
| 当前为按回合录制；不会自动打断你。 | Recording is turn-based; it won't cut you off. |
| 提前结束整场面试 | End the interview early |
| 播放 | Play |
| 改进示范（不应背诵） | Improved answer (don't memorise) |
| 暂停 | Pause |
| 本地模型处理中… | Processing on this device… |
| 模型生成 | Generated by the model |
| 正在分析回答并准备下一道问题… | Analysing your answer and preparing the next question… |
| 正在录音 | Recording |
| 正在生成面试问题… | Generating interview questions… |
| 清晰度基于语音识别置信度，不是音素级发音评分。 | Clarity uses speech recognition confidence, not phoneme-level pronunciation scoring. |
| 现在用英文回答。自动转写会显示在这里… | Answer in English now. The transcript appears here… |
| 示范回答 | Sample answer |
| 练习这些词 | Practise these words |
| 结束回答并提交 | Finish answer and submit |
| 识别不清： | Unclear:  |
| 返回首页 | Back to start |
| 退出当前面试 | Leave this interview |
| 逐题反馈 | Feedback per answer |
| 重听面试官提问 | Replay the interviewer's question |
| 重新尝试开始面试 | Try starting the interview again |
| 重答这一题 | Try this question again |
| 重试 | Retry |
| 重试分析这段录音 | Retry analysing this recording |
| 长停顿：%lld 次 | Long pauses: %lld |
| 面试结束。可查看下方复盘或进入训练历史。 | Interview finished. Review the feedback below or open History. |
| 面试进度 | Progress |

### 弱项汇总（WeakPointsView）

| 中文 | English |
|---|---|
| %lld 次 | %lld times |
| 共 %lld 次，平均每段回答 %@ 次 | %lld in total, %@ per answer on average |
| 时间范围 | Time range |
| 练习 | Practise |
| 练这道题 | Practise this question |
| 继续练 | Keep practising |
| 识别不清的词 | Unclear words |
| 语法 | Grammar |
| 这段时间没有记录到弱项 | No weak points recorded in this period |
| 长停顿 | Long pauses |

### 单词训练（WordDrillView）

| 中文 | English |
|---|---|
| %lld 次识别不清 | Unrecognised %lld times |
| 下一个 | Next |
| 关闭 | Close |
| 其他结果 | Other result |
| 句 %lld | Sentence %lld |
| 听标准 | Listen |
| 学习中 | Learning |
| 对比 | Compare |
| 已过关 | Passed |
| 开始训练 | Start practice |
| 当时的录音 | The original recording |
| 慢速 | Slow |
| 标准音 | Listen |
| 没认出来 | Not recognised |
| 添加 | Add |
| 认出来了 | Recognised |
| 认出来了，但不太确定 | Recognised, but not confidently |
| 训练里识别不清的词会出现在这里 | Words the recogniser struggles with appear here |
| 词库文件已改名：%@ | Word list file renamed: %@ |
| 音标和提示由本地模型生成，可能有误，以标准音为准。 | The IPA and tips come from the local model and may be wrong; trust the Listen audio. |
| ，听成：%@ | , heard as: %@ |

### 设置页（SettingsView）

| 中文 | English |
|---|---|
| API URL (以 /v1 结尾) | API URL (ends with /v1) |
| DOCX 直接导入将在后续版本增加；现阶段可在 Word 中复制文字粘贴。 | Direct DOCX import is coming later; for now, copy the text from Word and paste it. |
| JD 文本 | JD text |
| JD 未导入 | No JD imported |
| Mac 默认连接本机 LM Studio。先加载 MLX 模型并启动 Developer → Server。 | The Mac connects to LM Studio on this machine. Load an MLX model and start Developer → Server first. |
| iPhone 请填写 Mac 的局域网地址，例如 http://192.168.1.20:1234/v1。127.0.0.1 是 iPhone 自己，不是 Mac。 | On iPhone, enter the Mac's LAN address, for example http://192.168.1.20:1234/v1. 127.0.0.1 is the iPhone itself, not the Mac. |
| 严格模拟：整场结束后才展示反馈 | Strict simulation: show feedback only at the end |
| 今日 tokens | Today's tokens |
| 使用 OpenAI | Use OpenAI |
| 发送到 OpenAI？ | Send to OpenAI? |
| 完成 | Done |
| 导入 | Import |
| 导入文件 | Import file |
| 尚未检查 | Not checked yet |
| 已导入。超过 9000 字符的部分不会发给模型。 | Imported. Anything beyond 9000 characters isn't sent to the model. |
| 当本地语音不可用时允许 Apple 在线语音识别 | Allow Apple online speech recognition when on-device speech is unavailable |
| 招聘描述（JD） | Job description (JD) |
| 本地 | Local |
| 检查模型连接 | Check model connection |
| 检查连接 | Check connection |
| 模型 ID | Model ID |
| 模型 ID（留空自动选择第一个） | Model ID (blank uses the first model) |
| 模型服务 | Model service |
| 正在连接… | Connecting… |
| 目标岗位 | Target role |
| 目标问题数：%lld | Questions per interview: %lld |
| 简历、JD 和你的回答转写会发送给 OpenAI。 | Your resume, the job description and your answer transcripts are sent to OpenAI. |
| 简历文本 | Resume text |
| 简历未导入 | No resume imported |
| 简历要点 | Resume notes |
| 编辑 | Edit |
| 职位名称 | Job title |
| 英语语音朗读面试题 | Read interview questions aloud |
| 训练方式 | Practice options |
| 访问令牌（启用 LAN 服务时推荐） | Access token (recommended with LAN access) |
| 语言 | Language |
| 跟随系统 | System |
| 输入 %lld（缓存 %lld）· 输出 %lld | Input %lld (cached %lld) · output %lld |
| 题目与示范回答 | Questions and sample answers |
| 默认关闭在线识别；若启用，设备可能向 Apple 发送录音内容进行转写。 | Online recognition is off by default. When enabled, the device may send audio to Apple for transcription. |

### 模型服务错误与连接状态（LLMClient）

| 中文 | English |
|---|---|
| OpenAI API Key 无效或没填 | The OpenAI API key is invalid or missing |
| 已连接 OpenAI | Connected to OpenAI |
| 已连接：%lld 个模型；首选 %@ | Connected: %lld models; using %@ |
| 无法解析模型返回的内容。 | Couldn't parse the model's response. |
| 未发现已加载/可用模型 | No loaded or available model found |
| 模型服务错误：%@ | Model service error: %@ |
| 模型返回空内容。请加载 Instruct/非 Thinking 模型后重试。 | The model returned nothing. Load an Instruct (non-thinking) model and try again. |
| 请先在 LM Studio 加载一个聊天模型 | Load a chat model in LM Studio first |
| 请在设置中填写模型 API 地址。iPhone 需要 Mac 的局域网 IP，不能用 localhost。 | Enter the model API address in Settings. On iPhone use the Mac's LAN IP, not localhost. |
| 请填写 OpenAI 模型 ID | Enter the OpenAI model ID |
| 输出被长度上限截断，请换一个模型。 | The output hit the length limit; try a different model. |
| ；未找到该模型 | ; model not found |
| ；模型可用 | ; model available |

### 评分维度与语法类型（InterviewModels）

| 中文 | English |
|---|---|
| Q%lld · 重答 %lld | Q%lld · retry %lld |
| 主谓一致 | Subject-verb agreement |
| 介词 | Preposition |
| 其他 | Other |
| 具体证据 | Specific evidence |
| 冠词 | Article |
| 回答结构 | Structure |
| 岗位相关性 | Relevance |
| 表达流利度 | Fluency |
| 语法时态 | Grammar and tense |
| 语音清晰度 | Clarity |
| 过去时 | Past tense |

### 发音练习（PronunciationView）

| 中文 | English |
|---|---|
| WPM 不可用 | WPM unavailable |
| 单词 | Words |
| 句子 | Sentences |
| 听标准读音 | Listen to the target |
| 尝试 %lld | Attempt %lld |
| 尝试记录 | Attempts |
| 开始录音 | Start recording |
| 换一句 | Another sentence |
| 目标词对比 | Word comparison |
| 练习没对上的词 | Practise the unmatched words |
| 结束 | Stop |
| 识别不清不可用 | Unclear words unavailable |
| 识别不清：%@ | Unclear words: %@ |
| 识别不清：无 | Unclear words: none |
| （没有识别到语音） | (no speech recognised) |

### 题库（QuestionBankView）

| 中文 | English |
|---|---|
| 保存 | Save |
| 共 %lld 题 | %lld questions in total |
| 删除失败 | Delete failed |
| 合并 | Merge |
| 导入 Markdown | Import Markdown |
| 导入失败 | Import failed |
| 导入完成 | Import finished |
| 导入题库 | Import question bank |
| 导出 Markdown | Export Markdown |
| 导出失败 | Export failed |
| 文件中没有以 ## 开头的问题。 | The file has no questions starting with ##. |
| 新增 %lld 题，更新 %lld 题 | Added %lld questions, updated %lld |
| 新增题目 | New question |
| 无法保存题目 | Can't save the question |
| 替换全部 | Replace all |
| 没有题目 | No questions |
| 编辑题目 | Edit question |
| 问题 | Question |
| 问题不能为空。 | The question can't be empty. |
| 题库 | Question bank |
| 题库为空 | The question bank is empty |
| 题库操作 | Question bank actions |

### 从题库选题（QuestionPickerView）

| 中文 | English |
|---|---|
| 全不选 | Deselect all |
| 全选 | Select all |
| 开始 | Start |

### 时间范围（WeakPointSummary）

| 中文 | English |
|---|---|
| 全部 | All |
| 最近 30 天 | Last 30 days |
| 最近 7 天 | Last 7 days |

### 单词训练按钮（WordDrillCoach）

| 中文 | English |
|---|---|
| 再来一次 | Try again |

### 标签栏（RootView）

| 中文 | English |
|---|---|
| 发音练习 | Pronunciation |
| 岗位与模型 | Settings |
| 训练历史 | History |
| 面试训练 | Interview practice |

### 面试状态与错误（InterviewCoach）

| 中文 | English |
|---|---|
| 播放录音失败：%@ | Couldn't play the recording: %@ |
| 本地记录保存失败：%@ | Couldn't save the local record: %@ |
| 没有识别到英文回答。录音仍保存在设备中，可重录这道题。 | No English answer detected. The recording is still saved here, so you can answer again. |
| 请先结束当前录音。 | Finish the current recording first. |

### 文档导入错误（DocumentTextImporter）

| 中文 | English |
|---|---|
| 无法提取 PDF 文字（扫描件可能需要 OCR）。 | Couldn't extract text from the PDF (scanned files may need OCR). |

### 语音输入错误（SpeechInput）

| 中文 | English |
|---|---|
| 此设备暂不支持本地 en-AU 语音识别。请检查语音包，或在设置中明确允许系统在线语音识别。 | This device does not support on-device en-AU speech recognition. Check the speech pack, or allow Apple online speech recognition in Settings. |
| 英语语音识别暂不可用。请检查语言包与网络/设备支持情况。 | English speech recognition is unavailable. Check the language pack and network or device support. |
| 请在系统隐私设置中允许语音识别（Speech Recognition）。 | Allow Speech Recognition in System Privacy settings. |
| 请在系统隐私设置中允许麦克风。 | Allow the microphone in System Privacy settings. |
| 麦克风音频格式无效。请重新连接输入设备。 | The microphone audio format is invalid. Reconnect the input device. |

### 单词校验（PracticeWord）

| 中文 | English |
|---|---|
| 请输入 2–30 个英文字母，可含撇号或连字符。 | Enter 2–30 English letters, optionally with apostrophes or hyphens. |

## 下一个角色

Claude 主会话审核。审核通过后由审核方提交并更新 `next-execute-prompt.md`。本执行端接下来按顺序做 OD-3。

完成时间：21:51
