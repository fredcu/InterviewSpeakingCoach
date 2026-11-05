# SA-B 完成报告

## 任务与角色

- 任务编号：SA-B，逐字转写实验
- 角色：执行
- 基线 HEAD：`0609819 docs(interview-coach): handoff states the run order (PB-1 then SA-B)`
- 分支：`main`
- 执行顺序：已先完成 PB-1，再执行 SA-B；SA-B 只做实验，没有改 App。

## 实际改动文件

- `docs/research/SA-B-asr-verbatim.md`：实验设计、完整汇总、推荐、限制和复现信息。
- `docs/handoffs/SA-B-completed.md`：本报告。

SA-B 开始时已有的 PB-1 源码和报告改动保持原样。SA-B 期间没有改 `next-execute-prompt.md`、App 源码、工程配置或兄弟项目。

SA-B 完成后的 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```text
 M InterviewSpeakingCoach/Models/InterviewModels.swift
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Services/SpeechMetrics.swift
 M InterviewSpeakingCoach/Services/SpeechOutput.swift
 M InterviewSpeakingCoach/Tests/SpeechMetricsTests.swift
 M InterviewSpeakingCoach/Views/HistoryView.swift
 M InterviewSpeakingCoach/Views/InterviewView.swift
?? InterviewSpeakingCoach/docs/handoffs/PB-1-completed.md
?? InterviewSpeakingCoach/docs/handoffs/SA-B-completed.md
?? InterviewSpeakingCoach/docs/research/
```

## 命令与结果

- `git -C /Users/fredcu/Project log --oneline -1`：`0609819 docs(interview-coach): handoff states the run order (PB-1 then SA-B)`。
- `git -C /Users/fredcu/Project branch --show-current`：`main`。
- `df -h ~`：开工可用空间约 57 GiB，超过要求的 10 GB。
- `brew install espeak-ng`：成功，版本 `1.52.0`。
- `xcodegen generate`（只在临时 `SRCheck` 工程目录运行）：成功。
- `xcodebuild -quiet -project SRCheck.xcodeproj -scheme SRCheck -derivedDataPath /Users/fredcu/Project-work/isc-SA-B/dd.noindex build`：退出码 0；有多 destination 提示。
- SRCheck 已作为带 `NSSpeechRecognitionUsageDescription`、Bundle ID `net.icuai.isc.srcheck` 的 `.app` 启动。系统弹出 Speech Recognition 权限时已告知 Fred 并等待；Fred 回复“已允许”。A1 检查了 `supportsOnDeviceRecognition` 并要求本机识别。
- WhisperKit 使用官方最新正式版 `argmaxinc/argmax-oss-swift` v1.1.1（MIT），PH 模型 `facebook/wav2vec2-lv-60-espeak-cv-ft`（Apache-2.0）。所有识别均在本机进行。
- 共生成 80 段合成音频，并完成 A1、A2 两种调参、A3、W1/W1p、W2/W2p、W3/W3p 共 800 条转写记录，以及 PH 发音实验。具体结果见 `docs/research/SA-B-asr-verbatim.md`。
- A2 `.dictation` 和关闭标点两种配置在 80 段上与 A1 标准化后的词稿完全一致，因此不列重复分数。
- 判分命令：

  ```sh
  /Users/fredcu/Project-work/isc-SA-B/venv/bin/python /Users/fredcu/Project-work/isc-SA-B/Scripts/combine_transcriptions.py
  /Users/fredcu/Project-work/isc-SA-B/venv/bin/python /Users/fredcu/Project-work/isc-SA-B/Scripts/score_transcriptions.py /Users/fredcu/Project-work/isc-SA-B/transcriptions_all.csv
  ```

- 同一份 `transcriptions_all.csv`（800 行）重跑两次，输出确定且哈希相同：

  ```text
  run 1: 9b4c39fb28a7bb972f2c5d699eac898e42a8af6a121d5e8267e1dc76b1d35fa1  scored_summary.csv
  run 1: cac2208d5bd0d96267ac536f6e1e5d13e3c89afaf629dfc9a5068c1d8ce8b52e  scored_points.csv
  run 2: 9b4c39fb28a7bb972f2c5d699eac898e42a8af6a121d5e8267e1dc76b1d35fa1  scored_summary.csv
  run 2: cac2208d5bd0d96267ac536f6e1e5d13e3c89afaf629dfc9a5068c1d8ce8b52e  scored_points.csv
  ```

  `transcriptions_all.csv` SHA-256：`884e19b49e0a773f1489dbadcacd005e6d099492e1691a948c905e40e992c433`。脚本里的 token、WER、错误点及 P6/P7 清单断言通过。
- 固定随机种子 `20261105`，从 800 行中人工核对以下五条，人工结论与脚本一致：

  | 候选 / 记录 | 原话 | 转写 | 人工与脚本结论 |
  |---|---|---|---|
  | A2-dictation / G12 / Karen | `I was responsible for inventory planning and replenishment.` | `I was responsible for inventory planning and replenishment` | 对照句；无语法错误点，脚本通过。 |
  | W3 / P6 / Karen | `We check the plice.` | `We check the place.` | `check` 保留；`-ed` 偏差暴露，`r/l` 偏差隐藏；脚本相同。 |
  | A2-dictation / P3 / Samantha | `It was a wery busy week.` | `It was a very busy week` | `v/w` 偏差隐藏；脚本相同。 |
  | W2p / P8 / Karen | `The self was full.` | `The self was full.` | `sh` 偏差暴露；脚本相同。 |
  | A2-dictation / G01 / Flo | `Yesterday we has a meeting with the supplier.` | `Yes, cause we have` | 主谓一致错误被改写隐藏；脚本相同。 |

## 结论

- 合成数据中，W3 的语法错误保留最多（59/88），但模型 1.5 GB、首次加载 288.38 秒。A3 为 49/88，M5 平均约 0.063 秒/段；A1 为 43/88。没有候选保留全部错误。
- 文字识别暴露发音偏差最多为 12/36；PH 标出 32/36 个目标偏差词，但对 63/116 个正常词误报。当前没有可直接用于 App 评分的合格方案。研究建议和误差细节见研究文档。
- 没有真人录音；合成偏差是刻意拼成另一个词，明显强于自然口音偏差。因此结论只能用于筛选下一轮实验候选，不能作为产品准确率或生产选型结论。

## 未验证与遗留

- 未运行 iOS 模拟器或真机；没有测 iPhone 速度、内存、热量，也未验证 iPhone 18 兼容性。
- 未用 Fred 真人录音；`~/Project-work/isc-SA-B/fred/` 不存在。未调用云端 ASR。
- A3 未提供可比较的词级置信度；PH 对齐存在较高误报率。
- 首版音频读取器产生 `eofErr`，改为按帧长读取并保留缓冲区后完成 A1/A2。首版 A3 复用转写模块触发 Speech worker 崩溃，改为每段新建模块后 80 条均完成；统计仅使用修正后的最终 CSV。
- 没有跳过候选：A1、A2 两种设置、A3、W1/W1p、W2/W2p、W3/W3p 和 PH 均完成。
- 实验源码、模型和音频仍保留在 `/Users/fredcu/Project-work/isc-SA-B/`，含 WhisperKit v1.1.1 源码副本、SwiftPM `Package.resolved`、三个 Whisper 模型、PH 模型、80 段音频、CSV 和判分脚本。模型目录大小与许可证记录在研究文档；由 Fred 决定后续是否删除。
- 构建清理：先打印完整路径 `/Users/fredcu/Project-work/isc-SA-B/dd.noindex`，再通过 `python3 -c 'import shutil; shutil.rmtree("/Users/fredcu/Project-work/isc-SA-B/dd.noindex")'` 删除，原目录为 336 MB。前后运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 和 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "SRCheck*"c'` 均无结果，故没有额外 mdfind 构建副本待删除（0 个，0 bytes）。Xcode 进程仍运行，未删除 Xcode 管理的 DerivedData。

## 下一个角色

Claude 主会话审核。实现者不签发通过；审核方决定是否接受研究结论和后续真人录音验证范围。

完成时间：21:01
