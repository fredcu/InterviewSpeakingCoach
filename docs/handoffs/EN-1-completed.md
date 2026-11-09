# EN-1 完成报告

- 任务：EN-1 模型输出的反馈改成英文
- 角色：实现端（外部执行端）
- 基线 HEAD：`3e3cc34`（`git -C /Users/fredcu/Project log --oneline -1` = `3e3cc34 docs(interview-coach): OD-3 delete each model right after testing; add Ternary Bonsai 8B/4B (2-bit MLX); exclude Bonsai 2 and 1-bit (unsupported upstream)`）
- 分支：`main`

## 实际改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```
 M InterviewSpeakingCoach/Models/PracticeWord.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Tests/PronunciationPracticeTests.swift
 M InterviewSpeakingCoach/Tests/ProviderTests.swift
 M InterviewSpeakingCoach/Tests/WordDrillTests.swift
```

- `Services/LLMClient.swift`：`wordCardPrompt`、`wordDrillFeedbackPrompt`、`pronunciationFeedbackPrompt`、`evaluate` 的 `notes` 字段说明改成英文；占位词改英文。`PromptLibrary.lightSystem()`、`PromptLibrary.system(job:)`、`LLMError` 文案、其余 UI 文案未动。
- `Models/PracticeWord.swift`：`WordCard.validated` 的 `tip` 截断 80 → 160 字符（`pitfall` 不截断，未动）。
- `Tests/WordDrillTests.swift`：中文提示断言改英文；`tip` 截断断言 80 → 160；新增 2 条测试。
- `Tests/PronunciationPracticeTests.swift`：中文提示断言改英文。
- `Tests/ProviderTests.swift`：新增 1 条 `evaluate` user 消息「无汉字」测试（复用 `StubURLProtocol` 抓请求）。

没有改 `project.yml`，没有增删文件，所以没有运行 `xcodegen generate`。

## 实际运行的命令和结果

1. `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath ~/Project-work/isc-EN-1/dd.noindex test`
   - 第一次：编译失败，`Tests/ProviderTests.swift:401:32: error: cannot convert value of type '[Any]' to expected argument type 'String'`（`XCTAssertEqual(strays, [], user)` 的 `[]` 被推断成 `[Any]`）。改成 `XCTAssertTrue(strays.isEmpty, String(strays))`。
   - 第二次：`** TEST SUCCEEDED **`，`Executed 111 tests, with 0 failures (0 unexpected)`（改前 108 条，新增 3 条）。
2. `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath ~/Project-work/isc-EN-1/dd.noindex build`
   - `** BUILD SUCCEEDED **`。
3. 构建清理（按 1.3）：
   - 删除前打印字面路径 `/Users/fredcu/Project-work/isc-EN-1/dd.noindex`，`du -sh` = `282M`，已 `rm -rf` 该字面路径。
   - `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 只列出 `/Applications/InterviewSpeakingCoach.app`（Fred 在用的，未删）。
   - `pgrep -x Xcode` 有输出（PID 3491，已开 7 天），所以按规则**没有**删 `~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*`。
   - 复跑 `mdfind` 仍只列出 `/Applications/InterviewSpeakingCoach.app`；本次删除构建副本 0 个，删除 `dd.noindex` 1 个（282 MB）。


## 提示改前改后全文对照

### 1. `wordCardPrompt`

改前：

```
Create one cached study card for the English word: \(word)
Context sentence (may be empty; use only to tailor examples): \(上下文为 nil/空时 "（空）")

Follow these rules:
- Output only one JSON object with exactly these fields: "ipa", "syllables", "stressIndex", "tip", "pitfall", "examples".
- "syllables" must be an array of strings, e.g. ["re","plen","ish","ment"]; "stressIndex" is an integer.
- Give the IPA for Australian English (en-AU).
- Split the spelling into syllables; joining the syllables must reproduce the original word exactly. stressIndex is zero-based.
- Write tip in Chinese for a Mandarin-speaking learner, at most 40 Chinese characters, about the most useful point such as stress, final consonants, or a syllable that may be omitted.
- Write pitfall in Chinese, at most 25 Chinese characters, for the most likely mistake; omit it when there is none.
- Give zero to two interview-context example sentences. Each must contain the word and have 8–16 words. Do not invent personal experience, numbers, or outcomes.
- Do not assess or comment on the user's pronunciation.
```

改后（只改了三行，其余逐字不动）：

```
Create one cached study card for the English word: \(word)
Context sentence (may be empty; use only to tailor examples): \(上下文为 nil/空时 "(empty)")

Follow these rules:
- Output only one JSON object with exactly these fields: "ipa", "syllables", "stressIndex", "tip", "pitfall", "examples".
- "syllables" must be an array of strings, e.g. ["re","plen","ish","ment"]; "stressIndex" is an integer.
- Give the IPA for Australian English (en-AU).
- Split the spelling into syllables; joining the syllables must reproduce the original word exactly. stressIndex is zero-based.
- Write tip in English for a Mandarin-speaking learner, at most 15 words, about the most useful point such as stress, final consonants, or a syllable that may be omitted.
- Write pitfall in English, at most 10 words, for the most likely mistake; omit it when there is none.
- Give zero to two interview-context example sentences. Each must contain the word and have 8–16 words. Do not invent personal experience, numbers, or outcomes.
- Do not assess or comment on the user's pronunciation.
```

### 2. `wordDrillFeedbackPrompt`

改前：

```
目标词：\(word)
词卡：\(cardText)          // pitfall 为空时 "无"，无词卡时 "无"
目标文本：\(targetText)
语音识别转写：\(transcript 为空时 "（空）")
识别结果：\(result.rawValue)
识别器听成：\(heardAs ?? "无")
置信度：\(confidence 为 nil 时 "不可用")
识别器备选：\(空时 "无")
最近五次结果：\(空时 "无")

只在 unclear 或 missed 时提供建议。用中文纯文本，最多 3 句，必须引用具体英文词。措辞用“可能”。给一条可马上尝试的做法，并提示可以使用「标准音」「慢速」「对比」。不要给分数或作出确定判断。
你不能根据这些文字信息判断音素或口音；不要给口音打分，也不要描述用户的口音像什么。识别器没认出来只说明它没听懂，不一定是发音错误。
\(最近五次里 missed ≥ 3 时："建议先听几遍标准音和对比，再录。\n")
只输出中文纯文本，不用 Markdown。
```

改后：

```
Target word: \(word)
Word card: \(cardText)          // pitfall 为空时 "none"，无词卡时 "none"
Target text: \(targetText)
Speech recognition transcript: \(transcript 为空时 "(empty)")
Recognition result: \(result.rawValue)
Recogniser heard: \(heardAs ?? "none")
Confidence: \(confidence 为 nil 时 "unavailable")
Recogniser alternatives: \(空时 "none")
Last five results: \(空时 "none")

Only give advice when the result is unclear or missed. Use plain English, at most 3 sentences, and quote the specific English word. Use hedged wording such as "may" or "might". Give one thing to try right now and mention that the user can use the「标准音」「慢速」「对比」buttons. Do not give a score or make a definite judgement.
You cannot judge phonemes or accent from this text; do not score accent and do not describe what the user's accent sounds like. The recogniser not catching a word only means it did not understand it; it is not necessarily a pronunciation error.
\(最近五次里 missed ≥ 3 时："Suggest listening to the「标准音」a few times and using「对比」before recording again.\n")
Output plain English text only, no Markdown.
```


### 3. `pronunciationFeedbackPrompt`

改前：

```
目标句：\(target)
语音识别转写（来自 ASR，可能包含识别错误）：\(transcript 为空时 "（空）")
没对上的目标词：\(空时 "无")
识别不清的词及置信度（0 到 1）：\(空时 "无"；无指标时 "不可用")
语速：\(无指标时 "不可用")
长停顿：\(空时 "无"，每项 "word: 1.80 秒"；无指标时 "不可用")

请用简短中文反馈，最多 3 条；每条都引用具体的英文词。重点指出哪些词可能不容易被听清，并给出说得更清楚的做法，例如重音位置、词尾辅音、连读、语速或停顿位置。措辞使用“可能”，不要把推测说成确定结论。你不能根据这些文字指标判断音素或口音；不要给口音打分，也不要描述用户的口音像什么。
如果所有目标词都对上，且没有识别不清的词，请简短肯定，再给一条最值得注意的节奏或重音建议。
只输出纯文本，不要 Markdown。
```

改后：

```
Target sentence: \(target)
Speech recognition transcript (from ASR, may contain recognition errors): \(transcript 为空时 "(empty)")
Target words that did not match: \(空时 "none")
Unclear words and confidence (0 to 1): \(空时 "none"；无指标时 "unavailable")
Speaking rate: \(无指标时 "unavailable")
Long pauses: \(空时 "none"，每项 "word: 1.80s"；无指标时 "unavailable")

Give short feedback in plain English, at most 3 points; quote the specific English word in each point. Point out which words may be hard to hear and give one way to say them more clearly, such as stress placement, final consonants, linking, speaking rate, or where to pause. Use hedged wording such as "may" or "might"; do not state guesses as facts. You cannot judge phonemes or accent from these text metrics; do not score accent and do not describe what the user's accent sounds like.
If all target words matched and no word was unclear, give brief praise, then one point about rhythm or stress that is most worth attention.
Output plain text only, no Markdown.
```

### 4. `evaluate` 的 `notes` 字段说明

改前：

```
"notes": "简短中文反馈，指出最重要的2个问题；如有语法问题引用英文片段。不要对口音进行判断。"
```

改后：

```
"notes": "Brief English feedback on the 2 most important issues; quote English fragments for grammar issues. Do not judge accent."
```

`evaluate` 的其余字段说明、评分规则、指标块本来就是英文，未动。

## 测试

- 新增 `Tests/WordDrillTests.swift`：`testPromptsOnlyContainHanCharactersForTheThreeButtonLabels`（`wordCardPrompt` 两种上下文、`wordDrillFeedbackPrompt`、`pronunciationFeedbackPrompt`，去掉三个按钮名后不含 `\u4E00-\u9FFF`）、`testWordCardTipKeepsLongEnglishAndTruncatesOnlyBeyond160`（150 字符完整保留、170 截到 160）。
- 新增 `Tests/ProviderTests.swift`：`testEvaluateUserPromptIsEnglishExceptButtonLabels`（桩抓 `evaluate` 的 user 消息，整段不含汉字，且含新的 `notes` 说明）。
- 改写已有断言：`testWordDrillPromptIncludesEveryInputAndLimit`、`testPromptIncludesInputsAndRecognitionOnlyLimits`、`testWordCardParsingAndValidation`（`tip` 200 字符截到 160）。
- 保留的中文样例：`"tip":"词尾轻收"`、`"pitfall":"吞掉 k"`、`"tip":"注意重音"` 等只用于解析测试，按 4.4 第 3 条未改。

## 未验证

- 没有用真实模型（LM Studio / OpenAI / 端侧）看过英文反馈的实际效果，模型是否遵守 15 词 / 10 词 / 3 句限制没验证。OD-3 阶段 A 会用端侧模型跑这三个任务。
- 没有做真机或模拟器人工试用。

- 已缓存单词卡里的旧中文 `tip` 按规格不迁移，界面上会继续显示中文，直到该词卡重新生成（本任务没做迁移，也没验证重新生成路径）。

## 遗留问题

- `L10N-1` 要把提示里的「标准音」「慢速」「对比」换成随界面语言变化的按钮名（英文 `Listen` / `Slow` / `Compare`），届时 EN-1 的「不含汉字」测试要相应改成英文界面下完全不含汉字。当前这三个名字仍是中文，是 EN-1 允许的唯一例外。
- `LLMError` 文案、`connectivityCheck` 结果、`complete()` 里的服务端错误仍为中文，按 4.1 不改。

## 下一个角色

Claude 主会话审核。审核通过后由审核方提交并更新 `next-execute-prompt.md`。本执行端接下来按顺序做 L10N-1。


完成时间：21:33
