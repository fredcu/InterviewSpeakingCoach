# SA-B 执行交接：逐字转写实验

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）
- **开发文档：** `docs/dev/SA-B_Verbatim_ASR_Spike.md`
- **基线：** `main`（开工时 `git log --oneline -1` 记入完成报告）
- **授权：** Fred 派发本任务即同意下载开发文档第 3 节列出的内容：WhisperKit Swift 包和 3 个 Whisper 模型；P1 用的 `facebook/wav2vec2-lv-60-espeak-cv-ft` 模型、Python 包 `transformers` / `torch`（装在 `~/Project-work/isc-SA-B/venv`）、`brew install espeak-ng`。不下载其他内容。

## 1. 开工前

1. 读 `AGENTS.md`、`docs/SPEECH_ASSESSMENT_PLAN.md` 第 5 节、`docs/handoffs/SA-A-review.md`「复跑」、开发文档。
2. 读 `Services/SpeechInput.swift`，A1 基线必须与它的识别配置一致。
3. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 无输出；
   - `df -h ~` 可用空间 ≥ 10 GB（模型约数 GB）。

   任一不符就停下，报告实际输出。
4. 工作目录：`~/Project-work/isc-SA-B/`。

## 2. 执行

按开发文档第 4–6 节：生成音频（语法 48 段 + 发音 32 段） → 搭实验程序 → 跑全部候选 → 判分 → 写研究报告。

- 某个候选跑不起来（例如 A3 资源下载失败、某模型在本机加载失败）：记录报错原文，跳过该候选继续，不要为它改系统设置。
- 系统弹出语音识别授权框时，告诉 Fred 并等待，不要绕过。

## 3. 验证（结果写进完成报告）

- 判分脚本对同一份转写 CSV 跑两次，输出一致（贴两次输出的 `shasum -a 256`）。
- 手工抽查：从 CSV 随机挑 5 行，人工判断错误点是否保留，与脚本结果对照，写出 5 行原文和两边结论。
- `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 只多出 `docs/research/SA-B-asr-verbatim.md` 和 `docs/handoffs/SA-B-completed.md`。

## 4. 不做

- 不改 App 源码、`project.yml`、工程；不加项目依赖。
- 不提交、不推送、不建分支、不 `git reset` / `git clean` / `git add -A`。
- 不装真机、不用模拟器、不改 LM Studio、不碰兄弟项目。
- 不调用云端识别。

## 5. 完成

1. 构建清理：按 `AGENTS.md`「构建产物」执行。实验程序如用 `xcodebuild`，传 `-derivedDataPath ~/Project-work/isc-SA-B/dd.noindex`，结束时先打印完整字面路径再删除。运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 和 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "SRCheck*"c'`，删除列出的所有构建副本（`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删），再跑一次，报告删了几个、共多大。
2. **保留**：音频、转写 CSV、判分脚本、实验源码留在 `~/Project-work/isc-SA-B/`，供审核复跑。下载的模型也保留，报告里写明路径和大小，由 Fred 决定是否删除。
3. 写 `docs/handoffs/SA-B-completed.md`，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、新增的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、跳过的候选及原因、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
4. 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
5. 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。
