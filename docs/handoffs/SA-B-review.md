# SA-B 审核：逐字转写实验

- **审核：** Claude 主会话 · **被审：** `docs/handoffs/SA-B-completed.md`、`docs/research/SA-B-asr-verbatim.md`（外部执行端，第 1 轮）
- **结论：通过。** 候选都跑完了，判分可复现，结论（暂不换识别器，用真人录音再测 A3 和 PH）站得住。研究文档有两处不足，下面由审核方补上，不返工。

## 通过的部分

- 工作区：仓库内只新增 3.8 节的两个文件，没有改 App 源码和工程，没有提交。
- 范围：A1、A2（两种调参）、A3、W1–W3、W1p–W3p、PH 都跑了，800 条转写 + PH 结果。下载只有授权的内容：WhisperKit（现名 `argmaxinc/argmax-oss-swift` v1.1.1，MIT）、3 个 Whisper 模型、`facebook/wav2vec2-lv-60-espeak-cv-ft`（Apache-2.0）、venv 里的 `torch`/`transformers`、`espeak-ng`。模型缓存放在 `~/Project-work/isc-SA-B/Models/`；`~/.cache/huggingface/hub/` 下只多出一个 28 KB 的索引目录。
- 本地识别、授权框等 Fred 允许、`.app` 打包和 Bundle ID 都按 3.6 节做了。
- 自己发现并写明了两个风险：W1p 的提示词直接含 `we has`、`don't know`，等于把答案告诉了模型；合成偏差比真人明显。

## 复跑（审核方）

- `transcriptions_all.csv` 的 SHA-256 与报告一致：`884e19b4…c433`。
- 用 `venv/bin/python -I Scripts/score_transcriptions.py transcriptions_all.csv` 连跑两次，`scored_summary.csv`、`scored_points.csv` 两次哈希相同，且和执行端留下的文件逐字节相同（`cmp`）。
- 审核方另用种子 7 抽了 6 行，和判分规则对照一致，例如 `A1 / G10 / Karen` 转写为 `so I called them and ask for a reason`：`call` 被改成 `called`（隐藏），`ask` 保留，`for reason` 被补了冠词（隐藏）。

## 研究文档的不足（审核方补充）

### 1. 缺每句错误点表（3.4 节要求）

清单在 `audio_manifest.json` 里有，文档里没列。补在这里：

| 句 | 错误点（类型） | 数 |
|---|---|---:|
| G01 | `has`（主谓一致） | 1 |
| G02 | `talk`、`agree`（过去时） | 2 |
| G03 | `become`、`change`（过去时）；`more better`（比较级） | 3 |
| G04 | `don't`（主谓一致） | 1 |
| G05 | `about`（介词）；`time`（复数） | 2 |
| G06 | `since three years`（介词） | 1 |
| G07 | `is`（主谓一致）；`SKU`（复数） | 2 |
| G08 | `go`、`check`（主谓一致） | 2 |
| G09 | `lead`（过去时） | 1 |
| G10 | `call`、`ask`（过去时）；`for reason`（冠词） | 3 |
| G11 | `reduce`（过去时）；`by improve`（其他） | 2 |
| G12 | 无（对照句） | 0 |
| P6 | `check`（过去时） | 1 |
| P7 | `work`（过去时） | 1 |
| 合计 | | 22 |

### 2. Flo 声音的数据不能用来比较候选

Flo 的 WER 在 0.87–1.03，几乎所有候选都识别不出内容（例：`W3 / G01` 转写为 `Yes, third of us, I am the weak result, Pierre.`，`W3 / P1` 为空稿）。这时"错误没保留"是**听不懂**，不是**被改对**。它对所有候选都是 1–4/22，只会稀释差距。去掉 Flo 后的语法保留率（分母 66）：

| 候选 | 保留 /66 |
|---|---:|
| A1 | 41 |
| A3 | 47 |
| W1 | 49 |
| W1p | 56（提示词含答案，不作数） |
| W2 | 47 |
| W2p | 49 |
| W3 | 55 |
| W3p | 31 |

排序不变，结论不变。Flo 作为"中文口音"模拟不成立，下一轮不再用它，以 Fred 的真人录音为准。

### 3. 判分把"听错"也算成"改对"

保留与否只看转写里有没有原话的错误形式。`G07` 的 `SKU` 几乎都被听成 `school` / `screw` / `skew`，判为"没保留"，但 `many school` 其实仍是单数，语法错误还在。这类专有名词让复数一项偏低。下一轮判分应分三类：保留、改对（转写含正确形式，如 `had`、`called`）、听错。

## 对后续的判断

- 合成语音只能筛候选。A3（系统自带、0.06 秒/段、无额外体积）和 W3（保留最多但 1.5 GB）值得用真人录音再比；PH 方向可行但误报过半，先不进 App。
- 下一步需要 Fred 的真人录音（`~/Project-work/isc-SA-B/fred/01.m4a`–`12.m4a`、`P1.m4a`–`P8.m4a`）。这个任务是否做、什么时候做，由 Fred 定，暂不写进 `next-execute-prompt.md`。
- 实验目录 `~/Project-work/isc-SA-B/`（4.4 GB）已按 Fred 要求于 2026-11-05 删除。研究文档里的 CSV 路径和复跑命令因此失效，只剩上面记下的哈希可供对照。`brew` 装的 `espeak-ng` 还在。
- 后续方案调研见 `docs/research/SA-B-followup-solutions.md`。
