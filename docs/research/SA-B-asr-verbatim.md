# SA-B：逐字转写实验

## 结论

在这 80 段合成音频里，WhisperKit W3（large-v3 turbo，无提示词）保留的语法错误最多：59/88（67.0%），但磁盘模型为 1.5 GB，模型首次加载 288 秒，首轮推理也有明显冷启动。Apple SpeechTranscriber A3 为 49/88（55.7%），平均每段约 0.063 秒；现有 SFSpeechRecognizer A1 为 43/88（48.9%）。没有候选能可靠保留所有语法错误。

文字转写对发音偏差的暴露率仍然很低：最高是 W1/W2 的 12/36（33.3%）。音素候选 PH 标出 32/36 个目标词偏差，但把 63/116 个正常词也标成不匹配（54.3% 误报），当前对齐法不适合直接给学习者打分。

**建议暂不更换 App 识别器。** A3 是值得用 Fred 真人录音继续验证的低延迟候选；W3 的语法保留率较高，但 1.5 GB 和 288 秒冷加载成本明显。W1p 看起来好于无提示词，但提示词直接含有 `we has`、`don't know` 等本组测试错误形式，结果有提示词覆盖测试句的风险。PH 只保留为研究方向。没有真人录音，不能据此选定生产方案。

## 环境与模型

| 项目 | 实测 |
|---|---|
| 机器 | `Mac17,3`，Apple M5，arm64 |
| 系统 / Xcode / SDK | macOS 27.2 / Xcode 27.2 / macOS SDK 27.2 |
| SA-B 开工剩余磁盘 | `df -h ~` 显示约 57 GiB；运行后约 48 GiB |
| WhisperKit | `argmaxinc/argmax-oss-swift` v1.1.1，SwiftPM 实际解析版本；MIT。官方 [v1.1.1 release](https://github.com/argmaxinc/argmax-oss-swift/releases/tag/v1.1.1) 是当前最新正式版 |
| WhisperKit 模型仓库 | `argmaxinc/whisperkit-coreml`，Hugging Face 标注 MIT；[模型仓库](https://huggingface.co/argmaxinc/whisperkit-coreml) |
| W1 | `openai_whisper-base.en`，落盘 143 MB；首次加载 273.96 秒 |
| W2 | `openai_whisper-small.en`，落盘 479 MB；首次加载 213.28 秒 |
| W3 | `openai_whisper-large-v3-v20240930_turbo`，落盘 1.5 GB；首次加载 288.38 秒 |
| Apple Speech 系统资源 | A3 运行 en-AU。系统 Speech 自动识别资源目录总计 728 MB；目录含多项系统资源，无法单独归因 en-AU。资源由 `AssetInventory` 管理 |
| PH | `facebook/wav2vec2-lv-60-espeak-cv-ft`，Apache-2.0；[模型卡](https://huggingface.co/facebook/wav2vec2-lv-60-espeak-cv-ft)，缓存 1.3 GB |
| PH 工具 | Python 3.15、`torch 2.15.0`、`transformers 5.22.1`、`espeak-ng 1.52.0` |

WhisperKit 1.1.1 的模型注册表列出 iPhone 15–17（A16–A18）对 base、small 及部分 large/turbo 变体的支持；注册表没有列出 iPhone 18。W1/W2/W3p 的实际手机速度、内存峰值和 iPhone 18 兼容性都没有测量。Apple A1/A3 在此 Mac 上使用本地识别；A1 运行时检查 `supportsOnDeviceRecognition` 并设置 `requiresOnDeviceRecognition = true`。WhisperKit 权重只按任务授权从 Hugging Face 下载，推理在本机进行；没有调用云端 ASR。

## 音频与判分

- 12 条语法句、8 条发音句，由 `Karen`、`Samantha`、`Daniel (English (UK))`、`Flo (Chinese (China mainland))` 各合成一次，共 80 段 WAV，16 kHz、单声道、Int16，6.7 MB。
- 语法句有 20 个错误点/voice；P6 和 P7 的过去时丢失也计入语法，故总分母为 22×4 = 88。P6 还有两个发音点，P7 一个；8 条发音句合计 9 点/voice，总分母 36。
- WER 以小写、去标点后的词序列算编辑距离；语法音频参考传给 `say` 的原文，发音音频参考实际读音句。点位按词/短语是否出现在标准化转写中判断。
- A1 保存 `SFSpeechRecognitionSegment` 置信度；WhisperKit 保存可得的词概率。置信度命中指被改掉的错误点/被藏起来的发音点附近 `<0.5`；误报率是非目标正常词 `<0.5` 的比例。A3 未取置信度。
- A2 分别测试 `.dictation` 和 `addsPunctuation = false`。两者在全部 80 段上与 A1 的标准化词稿完全相同，所以不重复列分数；仅标点格式可能变化。
- `~/Project-work/isc-SA-B/fred/` 不存在，没有 Fred 真人录音。合成偏差是刻意拼成另一个词，比自然口音偏差明显。

### 语法错误保留率、WER 与时间

单元格格式为“保留点数/22；WER；平均秒/段”。时间为 M5 上该 voice 的 20 段平均值，包含模型首次推理的冷启动影响。

| 候选 | Karen | Samantha | Daniel (UK) | Flo (中文) |
|---|---|---|---|---|
| A1 SFSpeechRecognizer | 15/22; .1310; .072s | 14/22; .1172; .063s | 12/22; .1310; .066s | 2/22; .9310; .274s |
| A3 SpeechTranscriber en-AU | 15/22; .1172; .064s | 16/22; .1241; .062s | 16/22; .0966; .064s | 2/22; .9310; .061s |
| W1 base.en | 18/22; .1034; .710s | 15/22; .0897; .082s | 16/22; .1034; .098s | 1/22; 1.0345; .228s |
| W1p base.en + prompt | 19/22; .0828; .191s | 18/22; .0690; .158s | 19/22; .0828; .158s | 1/22; .9793; .628s |
| W2 small.en | 16/22; .1034; 1.132s | 16/22; .1103; .195s | 15/22; .0828; .194s | 1/22; .9172; .733s |
| W2p small.en + prompt | 18/22; .0897; .428s | 14/22; .1448; .419s | 17/22; .0690; .412s | 1/22; .9103; 1.023s |
| W3 large-v3 turbo | 20/22; .0552; 4.305s | 19/22; .0690; .470s | 16/22; .0828; .480s | 4/22; .8690; .800s |
| W3p large-v3 turbo + prompt | 11/22; .4828; .684s | 10/22; .4690; .642s | 10/22; .4207; .642s | 3/22; .9517; 1.131s |

W3p 有 31/80 条空稿；A3 4/80、W1 10/80、W1p 7/80、W2/W2p 各 6/80、W3 4/80。空稿计入 WER。W3p 的提示词版本整体变差。

### 按语法错误类型

| 候选 | 主谓一致 /20 | 过去时 /40 | 比较级 /4 | 介词 /8 | 复数 /8 | 其他 /4 | 冠词 /4 | 总计 /88 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| A1 | 14 | 14 | 3 | 6 | 3 | 3 | 0 | 43 |
| A3 | 17 | 17 | 3 | 3 | 4 | 2 | 3 | 49 |
| W1 | 14 | 19 | 3 | 6 | 3 | 2 | 3 | 50 |
| W1p | 16 | 25 | 3 | 6 | 3 | 1 | 3 | 57 |
| W2 | 16 | 17 | 3 | 3 | 3 | 3 | 3 | 48 |
| W2p | 16 | 19 | 2 | 4 | 3 | 3 | 3 | 50 |
| W3 | 18 | 24 | 3 | 5 | 4 | 3 | 2 | 59 |
| W3p | 12 | 10 | 0 | 6 | 4 | 0 | 2 | 34 |

### 发音偏差暴露率

单元格为“暴露点数/9”；合计分母 36。

| 候选 | Karen | Samantha | Daniel (UK) | Flo (中文) | 总计 |
|---|---:|---:|---:|---:|---:|
| A1 | 3/9 | 3/9 | 1/9 | 0/9 | 7/36 |
| A3 | 4/9 | 3/9 | 3/9 | 0/9 | 10/36 |
| W1 | 4/9 | 4/9 | 4/9 | 0/9 | 12/36 |
| W1p | 4/9 | 4/9 | 4/9 | 0/9 | 12/36 |
| W2 | 4/9 | 4/9 | 4/9 | 0/9 | 12/36 |
| W2p | 4/9 | 4/9 | 4/9 | 0/9 | 12/36 |
| W3 | 4/9 | 4/9 | 3/9 | 0/9 | 11/36 |
| W3p | 1/9 | 1/9 | 1/9 | 0/9 | 3/36 |

PH 按目标词内任一音素不匹配即标记：共标出 32/36 个偏差词（88.9%）；29/32 段至少标出一个目标词。正常词误报 63/116（54.3%）。分类型：th 6/8、v/w 4/4、r/l 12/12、词尾 -ed 6/8、sh 4/4。合成音素和 eSpeak 参考之间的口音差异也会造成误报；该误报率不适合作为用户评分。

### 低置信度能否标出错误

| 候选 | 语法错误命中 | 发音偏差命中 | 正常词误报 |
|---|---:|---:|---:|
| A1 | 25/45 (55.6%) | 18/29 (62.1%) | 144/438 (32.9%) |
| W1 | 12/38 (31.6%) | 14/24 (58.3%) | 35/386 (9.1%) |
| W1p | 11/31 (35.5%) | 13/24 (54.2%) | 34/395 (8.6%) |
| W2 | 8/40 (20.0%) | 11/24 (45.8%) | 27/393 (6.9%) |
| W2p | 9/38 (23.7%) | 14/24 (58.3%) | 29/390 (7.4%) |
| W3 | 16/29 (55.2%) | 11/25 (44.0%) | 33/426 (7.7%) |
| W3p | 16/54 (29.6%) | 8/33 (24.2%) | 34/279 (12.2%) |

分母分别是转写中实际被改掉/藏起来的目标点与有概率值的正常词。低置信度对语法最多也只命中 55.6%，且 A1 正常词误报 32.9%；不能用它直接推断识别器改写了错误。

## 五条随机记录人工核对

用 `random.Random(20261105).sample` 从 800 行汇总 CSV 固定抽取 5 行。人工判断按同一标准化词/短语规则与脚本对照：

| 候选 / 记录 | 实际读音句 | 转写 | 人工判断 | 脚本判断 |
|---|---|---|---|---|
| A2-dictation / G12 / Karen | `I was responsible for inventory planning and replenishment.` | `I was responsible for inventory planning and replenishment` | 对照句，无错误点 | 无语法错误点；通过 |
| W3 / P6 / Karen | `We check the plice.` | `We check the place.` | 过去时 `check` 保留；`plice` 被改成 `place` | 语法点保留；`-ed` 偏差暴露、`r/l` 偏差隐藏 |
| A2-dictation / P3 / Samantha | `It was a wery busy week.` | `It was a very busy week` | `wery` 被修正为 `very` | v/w 偏差隐藏 |
| W2p / P8 / Karen | `The self was full.` | `The self was full.` | `self` 保留 | sh 偏差暴露 |
| A2-dictation / G01 / Flo | `Yesterday we has a meeting with the supplier.` | `Yes, cause we have` | `has` 被改成 `have` | 主谓一致错误隐藏 |

## 推荐与限制

- **语法转写：** A3 在本组比 A1 多保留 6 个错误点（49/88 对 43/88），速度约 0.063 秒/段；可作为真人录音复测候选，但仍修正或漏掉 39/88 个点。W3 保留最高（59/88），体积 1.5 GB，冷加载 288 秒；不适合作为当前 iPhone 默认方案。W1p 的 57/88 受提示词直接包含目标错误形式影响，不能据此认定泛化能力。
- **发音：** 文字转写最高只暴露 12/36 个目标偏差；PH 虽有 32/36 命中，正常词误报超过一半。现阶段没有合格的直接评分方案。
- **iPhone：** 设备端能力只根据 WhisperKit v1.1.1 注册表和实测模型落盘体积判断，没有 iPhone/模拟器实测；时延、热量、内存和 iPhone 18 兼容性未验证。合成录音与真实 Fred 录音表现可能明显不同。
- 结果支持继续用真人录音验证 A3 与 PH 对齐策略；在这之前不应把它们的得分当成已验证的产品结论。

## 复现与数据

实验源码、生成音频、模型、缓存与 CSV 保留在 `~/Project-work/isc-SA-B/`。判分脚本：`Scripts/score_transcriptions.py`；合并脚本：`Scripts/combine_transcriptions.py`；判分命令：

```sh
/Users/fredcu/Project-work/isc-SA-B/venv/bin/python /Users/fredcu/Project-work/isc-SA-B/Scripts/combine_transcriptions.py
/Users/fredcu/Project-work/isc-SA-B/venv/bin/python /Users/fredcu/Project-work/isc-SA-B/Scripts/score_transcriptions.py /Users/fredcu/Project-work/isc-SA-B/transcriptions_all.csv
```

同一份 800 行 CSV 连跑两次，输出哈希一致：`scored_summary.csv` 为 `9b4c39fb28a7bb972f2c5d699eac898e42a8af6a121d5e8267e1dc76b1d35fa1`；`scored_points.csv` 为 `cac2208d5bd0d96267ac536f6e1e5d13e3c89afaf629dfc9a5068c1d8ce8b52e`。脚本内的 token、WER、错误点、P6/P7 清单断言均通过。

| 文件 | 路径 | SHA-256 |
|---|---|---|
| 完整转写 CSV（800 行） | `~/Project-work/isc-SA-B/transcriptions_all.csv` | `884e19b49e0a773f1489dbadcacd005e6d099492e1691a948c905e40e992c433` |
| PH 转写 CSV | `~/Project-work/isc-SA-B/ph_transcriptions.csv` | `68f10717c7a019503762ec12df4da0e2a211ced5cdbf43f8f7b3896a35dd2edc` |
| PH 逐词对齐 CSV | `~/Project-work/isc-SA-B/ph_phone_details.csv` | `7c419e5d1cb171ab1973d122b6ba8e24654fa9a38505ea79fcded311ad508ae7` |
| 判分汇总 | `~/Project-work/isc-SA-B/scored_summary.csv` | `9b4c39fb28a7bb972f2c5d699eac898e42a8af6a121d5e8267e1dc76b1d35fa1` |
| 错误类型/置信度明细 | `~/Project-work/isc-SA-B/scored_points.csv` | `cac2208d5bd0d96267ac536f6e1e5d13e3c89afaf629dfc9a5068c1d8ce8b52e` |

所有识别都在 Mac 本机完成；没有运行模拟器、iPhone 或云端 ASR。第一版音频读取器遇 EOF 后生成 `eofErr`，修正为按帧长读取并保留缓冲区后，A1/A2 全部完成。第一版 A3 重用同一个转写模块时触发 Speech worker 崩溃；改为每段音频新建模块后，A3 的 80 条均完成。当前报告只采用最终修正后的 CSV。
