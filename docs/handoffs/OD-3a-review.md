# OD-3a 审核

- **审核方：** Claude 主会话
- **对象：** `docs/handoffs/OD-3a-completed.md`，`tools/ondevice-eval/` 未提交改动
- **结论：** **需返工**（返工第 1 次，执行端：外部执行端）
- **原因：** 流水线编排有会让 OD-3b 一开跑就出错的缺陷（第 1、2 条），而这正是 OD-3a 要交付的东西；测试只测了零件，没测编排，所以没抓到。

## 核对通过的部分

- 13 个候选的 repo、revision、体积与 3.2 表逐项一致；三个无条件进入阶段 B 的候选标记正确；LFM2.5 许可证单独标出。
- 阶段 A→B 判定、阶段 C 排名是机械的，阈值与规格一致。
- `fixtures/evaluate.json`：30 条，strong/mid/weak 各 10，普通 20 / 最长 10，带指标 20，`hasNext` 15/15，`earlier` 0/2/5 各 10，`costStudy` 15 条（10 最长 + 普通 strong 2、mid 2、weak 1）。字符数与报告一致（pair-a 3028/2433、8363/9482；pair-b 2684/2233、9301/8502），最长版无重复句。虚构公司和人名，不含 Fred 的资料。
- 3.7 的 7 项检查与规格一致，走产品的 `extractJSONObject` + `CoachReview` 解码。
- 第 6 节五处修正都必要，不算越权。说明一点：第 1 条不是"提交后改坏"，OD-0 的提示是中文，那时检查要求**含**中文；EN-1 之后才需要反过来。改法本身正确。
- `Localizable.xcstrings` 加进评测工程、强制 `appLanguage = en`：必要，否则提示里按钮名是中文。

## 必须修

1. **第一轮会同时下载两个模型，还会出现第 3 个目录**（`EvalRunner.runPipeline`）。循环每轮先启动下一个的预下载，再下载当前候选。第 0 轮当前候选（`gemma-4-e4b-it-qat-mobile`）没下载，所以两个下载并行，违反「同一时间只下载一个」；加上已有的 Qwen 目录，`models/` 下会有 3 个目录。`ModelStore.beginDownload` 要么因竞态放行（3 个目录、两路下载），要么抛「超过 2 个」，那么 e4b-qat 这个**必进阶段 B** 的候选会被当成「下载失败」跳过。`downloadingCandidate` 只有一个槽位，两路下载会互相覆盖，`isDownloading` 也就不准。任何一次预下载失败后的下一轮也是同样情况。
   - 修法：每轮先确保当前候选已下载并校验完，**之后**才启动下一个的预下载。`beginDownload` 在已有下载进行中时直接报错，不要覆盖。
   - 顺序：3.0 写了「OD-3b 第一个测它（Qwen3.5 4B）」。流水线把磁盘上已有的候选排在最前面（或直接把 Qwen 放第一个），其余按 3.2 表的顺序。
2. **「已安装」只看目录非空，不看校验**（`installedDirectory`）。预下载失败时下载器只删出错的那个文件，已下好的文件留着，下一轮就把这个不完整的目录当成可用，直接加载，报一个误导性的「加载失败」。3.2 要求「下载完并校验后才算可用」。
   - 修法：流水线里每个候选测试前都调用 `downloader.download(candidate:)`。它对已有 `.verified.json` 的目录直接复用；对 Qwen 这种没有标记的目录会按清单的大小和 sha256 校验，正好补上 Qwen 的校验。不要再用「目录非空」判断可用。
3. **空间不足要停下整个流水线**。现在 `notEnoughSpace` 只让当前候选失败，然后继续下一个，结果是剩下的候选全被记成「下载失败 / 不可用」，还往 `docs/handoffs/OD-3-data/` 写一堆失败 JSON。3.2：「低于 15 GB 就停下报告」。修法：遇到 `notEnoughSpace` 立即结束流水线，`pipeline-summary.json` 写明停在哪个候选、`df -h /` 原文。其他下载错误（网络、需要登录）照旧记下继续下一个。
4. **编排本身要有测试**。`testTestThenDeleteNeverHoldsMoreThanTwoDirectories` 是测试里手写的顺序循环，没跑 `runPipeline`，所以第 1、2 条都没被发现。把流水线的编排（下载 → 测试 → 删除 → 预下载）提成可注入「测试一个候选」这一步的函数，`runPipeline` 和测试都用它；测试里用本地桩下载源（每个文件下载时加一点延迟，让重叠真的发生）和一个只记录调用的测试步骤，断言：
   - 任何时刻正在进行的下载数 ≤ 1；
   - 任何时刻 `models/` 下的目录数 ≤ 2，开头已有一个目录（模拟 Qwen）时也成立；
   - 已有目录的候选第一个测；
   - 每个候选测完后目录被删，结束时 `models/` 为空；
   - 一次预下载失败后（桩里让某个文件 sha256 不符），下一轮重新下载而不是直接测不完整目录；
   - 空间不足时整个流水线停下，后面的候选不再下载也不写失败 JSON。
5. **V1 的做法改掉（审核方改规格，不是执行端的错）**。3.10 原先让「system + 固定 user "OK" 生成 1 token 再保存」，这样恢复后的上下文多了一轮假对话（"OK" 和一个没结束的助手回复），评分的输入和基线不同，温度 0 的逐字对比也就没有意义。冒烟里这一条确实不一致。新做法见 `next-execute-prompt.md` 3.10 的 V1 一行：按 token 取前缀，直接预填充，不经过 `ChatSession` 的假对话。
6. **V3 精简提示里 `notes` 后面的逗号没删掉**。`trimmedEvaluatePrompt` 里替换的是 `",",`，而那一行结尾是 `accent.",`，替换没有生效，冒烟的提示里是 `"...Do not judge accent.",` 紧跟 `}`，给模型的 JSON 模板本身不合法。改成去掉该行末尾的逗号，并在测试里断言精简后的模板片段能被 `JSONSerialization` 解析（把示例值换成合法值后），或至少断言 `notes` 行不以逗号结尾。
7. **V3 的检查要去掉不适用的项**。V3 不要求 `nextQuestion` 和 `suggestedAnswer`，所以检查 4、5 对 V3 不适用，现在检查 4 让 V3 通过率必然为 0，这个数没用。V3 的 sample 记这两项为「不适用」，不计入通过率；其余 5 项照常。
   - 另：报告第 4.3 节说 V3「其余检查都通过」，冒烟 JSON 里这一条还有 `分数范围(fluency)`（有指标但模型给了 `null`）。报告要按 JSON 原文写。
8. **轻量任务 fixtures 里的中文改成英文（审核方决定）**。`fixtures/word-drill-feedback.json` 的 `card.tip` / `pitfall` 有 15 行中文（3 种：「重音在第二音节」「别吞掉最后一个音节」「第一个音节重读」）。EN-1 之后产品生成的单词卡是英文，这些中文不真实，还会让模型输出带汉字，阶段 A 被「不含汉字」判失败，影响谁进阶段 B。改为 `Stress the second syllable`、`Don't swallow the final syllable`、`Stress the first syllable`，其他字段不动。OD-0 的数据本来就不能和英文提示比，所以这里不需要保持一致。改完后 `grep` 所有 fixtures 不含汉字，写进测试。

## 建议修（同一轮做掉，改动都很小）

9. 检查 5 允许的数字只取了 JD、简历、当前转写和历史转写，漏了**当前问题和历史问题**。3.7 写的是「JD、简历、转写或历史」，历史包括问题。把问题文本也加进 `inputNumbers`。
10. V2 摘要的输出上限是 600 token（约 2400 字符），冒烟里 JD 摘要 2559 字符，很可能是被截断的。每份摘要记 `completionTokens` 和是否达到上限，报告里列出。上限本身不改。

## 返工后验收

- `tools/ondevice-eval` 的 macOS 测试全部通过，包括第 4 条的新编排测试和第 6、8 条的断言。
- 冒烟按 3.0 重跑一遍，只用磁盘上的 Qwen3.5 4B：V1（新做法）跑 1 条，并做 1 条温度 0 有缓存 / 无缓存逐字对比，把结果原样写进报告（不一致就写差异，不调参数）；V3 跑 1 条；阶段 A 的 wordDrill 跑 3 条。其余冒烟不用重跑。
- iOS 目标 `CODE_SIGNING_ALLOWED=NO` 仍能构建；产品 macOS 测试仍通过。
- **不要真的下载模型**，流水线只用本地桩测。Qwen3.5 4B 继续保留给 OD-3b。
- 报告写 `docs/handoffs/OD-3a-completed.md`（覆盖原文件，开头注明返工第 1 次），第 9 节的 OD-3b 命令按改后的行为更新。

## 审核方实际运行

（见文末）
- `tools/ondevice-eval`：`xcodebuild -scheme OnDeviceEval-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-3a-review/dd.noindex test` → `Executed 10 tests, with 0 failures`，`** TEST SUCCEEDED **`。测试通过，但第 4 条说明它们没覆盖编排。
- 产品：`xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-3a-review/dd-app.noindex test` → `Executed 120 tests, with 0 failures`。
- 读了冒烟 JSON（`~/Project-work/isc-OD-3a/smoke/`）：V3 的提示和输出、wordDrill 的 3 条输出。
- 读了 `mlx-swift-lm` 3.32.3 检出的 `ChatSession.swift`（`promptCache:` 初始化器是 fragment 续写，不带对话记录）和 `KVCache.swift`（`savePromptCache`、`loadPromptCacheSnapshot`、`trimPromptCache`、`canTrimPromptCache`），`Evaluate.swift` 里有接受 `cache:` 的 `generate(input:cache:state:...)`。V1 的新做法据此写。
- 没有下载模型，没有跑模型。
