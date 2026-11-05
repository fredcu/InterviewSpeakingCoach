# SA-B 之后：现成方案调研

- **作者：** Claude 主会话（2026-11-05） · **依据：** `docs/research/SA-B-asr-verbatim.md`、`docs/handoffs/SA-B-review.md`
- 只查资料，没有跑任何新方案。GitHub 数据（星数、许可证、最近更新）用 `gh api` 在当天读取。

## SA-B 留下的四个问题

1. **识别器替用户改语法。** 最好的 W3 也只保留 55/66 个错误点（不算 Flo），A1 只有 41/66。
2. **文字转写看不出发音错。** 最多只暴露 12/36 个发音偏差。
3. **音素识别（PH）误报过半。** 正常词有 63/116 被标成发错。
4. **没有真实的中文口音录音。** Flo 声音几乎识别不出内容，合成偏差又比真人明显，结论都不牢。

## 根本原因

- Whisper 是"编码器 + 解码器"结构，解码器本身就是一个语言模型；SFSpeechRecognizer、SpeechAnalyzer 也都带语言模型。语言模型会把 `we has` 往更常见的 `we had` 上拉，调参关不掉。
- **CTC 模型**逐帧直接输出字符或音素，不带语言模型，用贪心解码，音频里是什么就写什么。所以要保留原话，应该选 CTC，而不是继续调 Whisper。
- PH 误报高，是因为判法太粗：目标词里"任何一个音素不一致"就算错。合成声音、口音和 eSpeak 参考读音本来就有差异，这样判必然误报。

## 找到的方案

### 语法：保留原话

| 方案 | 是什么 | 许可证 | 能上 iPhone 吗 | 判断 |
|---|---|---|---|---|
| [FluidAudio](https://github.com/FluidInference/FluidAudio)（3.2k 星，11-02 还在更新） | Swift + CoreML 语音 SDK，有 **Parakeet CTC 110M / 0.6B**、TDT-CTC-110M | Apache-2.0 | 能，Swift Package，iOS 17+ | **首选**。CTC 头没有语言模型；文档里 CTC 目前用于关键词重打分，能否单独取 CTC 贪心结果要先确认 |
| [CrisperWhisper](https://github.com/nyrahealth/CrisperWhisper)（1.5k 星） | 专门微调成"逐字转写"的 Whisper，2.0 版能同时输出逐字稿和"本意"稿（INTERSPEECH 2024） | 代码 MIT；**权重仅限非商业用途** | 不能直接用（Python + 大模型）；可以跑在 Mac 上 | Fred 自用不违反许可证。逐字稿 + 本意稿一对比，就能看出改了哪里，很契合需求 |
| FluidAudio **Bark 3.0** | Parakeet 的"逐字"后训练版，保留 um、uh 和重复 | 同上 | 能，iOS 18+ | 它保留的是口头禅和重复，没说会保留语法错误，需要实测 |
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)（15.8k 星） | 离线语音工具包，有 Swift 接口和英文 CTC 模型 | Apache-2.0 | 能 | FluidAudio 不合适时的备选 |

相关研究：口语语法纠错的论文（如 [arXiv 2506.18532](https://arxiv.org/html/2506.18532v2)）指出，"先识别再交给大模型"这条路会同时继承识别错误和大模型的过度纠正，对学习者反馈不利。有团队把 Whisper 微调成逐字转写 L2（第二语言）口语（[arXiv 2307.09378](https://arxiv.org/pdf/2307.09378)）。这说明没有现成的开关能关掉纠正，要么换 CTC，要么用逐字微调过的模型。

### 发音：少误报

| 方案 | 是什么 | 许可证 | 判断 |
|---|---|---|---|
| [OpenPronounce](https://github.com/Halleck45/OpenPronounce)（185 星，08-15 更新） | 和 SA-B 的 PH 用**同一个**模型 `wav2vec2-lv-60-espeak-cv-ft`，加对齐、置信度和打分；用 speechocean762 校准 | MIT | 现成可用（Python、CPU）。但作者自己写明：系统标出的错词里，只有约 1/5 人工也判为发错。**误报高是这条路本身的问题**，不是 SA-B 做错了 |
| [CTC-based-GOP](https://github.com/frank613/CTC-based-GOP)（INTERSPEECH 2024） | 用 CTC 概率算 GOP（发音好坏分数），不需要先强制对齐 | **没有许可证**，代码不能直接拿来用，只能参考方法 | 方法可借鉴 |
| [GOPT](https://github.com/YuanGongND/gopt) | 在 GOP 特征上训练的 Transformer，用 speechocean762 训练 | BSD-3 | 依赖 Kaldi 特征，2023 年后没再更新，不适合 App |
| [speechocean762](https://github.com/jimbozhang/speechocean762) | 250 名中文母语者读英语，5000 句，有词级和音素级的人工评分 | 仓库未标许可证；OpenSLR 页面写的条款要另行确认 | **正好对上 Fred 的口音**，可以拿它当真人测试集 |

### 低置信度标记

没找到把识别置信度当"被改过"信号的可靠做法。SA-B 的数字（命中约 55%，A1 误报 33%）已经说明它不够用，建议放弃这条路。

## 建议的下一轮识别实验（已搁置，见文末）

**思路：不让模型自由判断，只做"二选一的声学验证"。** SA-B 测的偏差都是中文母语者常见的固定混淆对：th/s、th/t、v/w、r/l、sh/s、词尾 -ed、主谓一致。对文字稿里每个可疑的词，生成它的混淆版本（`think`/`sink`、`talk`/`talked`、`has`/`have`），用 CTC 模型分别对两个版本强制对齐，看音频更支持哪一个。好处：

- 只比较两个候选，不再要求每个音素都对上，误报应该大幅下降；
- 语法和发音用同一套机制，`talk`/`talked` 本来就同时是语法问题和发音问题；
- 有现成工具：`torchaudio.functional.forced_align` 可在 Mac 上验证，FluidAudio 的 CTC 模型可以放到 iPhone 上。这条路目前没找到现成仓库，是组合方案，要靠实验证明。

这一轮要做的：

1. **测试集**：speechocean762 里挑出含上述混淆的句子（真人、中文母语），加 Fred 的录音（如果有）。不再用 Flo。
2. **转写候选**：FluidAudio Parakeet CTC 贪心、CrisperWhisper（Mac 上跑，逐字稿和本意稿对比）、A3 作为基线。
3. **发音候选**：OpenPronounce 原样跑一遍作为基线，再试二选一声学验证。
4. **判分**：分三类——保留、改对、听错（SA-B 审核第 3 条）。

**部署方向：** 这个 App 本来就依赖 Mac 上的 LM Studio，所以重的识别（CrisperWhisper、PH）也可以放在 Mac 上跑：iPhone 只录音，把音频传给 Mac。这样就不受手机上模型大小和速度的限制。代价是要在 Mac 上多跑一个服务。

## 来源

- [nyrahealth/CrisperWhisper](https://github.com/nyrahealth/CrisperWhisper)、[模型卡](https://huggingface.co/nyrahealth/CrisperWhisper)
- [FluidInference/FluidAudio](https://github.com/FluidInference/FluidAudio)（`Documentation/Models.md`）、[parakeet-tdt-0.6b-v3-coreml](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml)
- [k2-fsa/sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)、[文档](https://k2-fsa.github.io/sherpa/onnx/)
- [Halleck45/OpenPronounce](https://github.com/Halleck45/OpenPronounce)
- [frank613/CTC-based-GOP](https://github.com/frank613/CTC-based-GOP)、[arXiv 2507.16838](https://arxiv.org/html/2507.16838v3)、[arXiv 2506.12067](https://arxiv.org/pdf/2506.12067)
- [YuanGongND/gopt](https://github.com/YuanGongND/gopt)、[jimbozhang/speechocean762](https://github.com/jimbozhang/speechocean762)
- [crazycloud/mispronunciation-detection-diagnosis-wav2vec2-and-llm](https://github.com/crazycloud/mispronunciation-detection-diagnosis-wav2vec2-and-llm)
- [arXiv 2506.18532](https://arxiv.org/html/2506.18532v2)、[arXiv 2307.09378](https://arxiv.org/pdf/2307.09378)、[arXiv 1708.04469](https://arxiv.org/pdf/1708.04469)

## 搁置（Fred 2026-11-05）

以下暂不做，以后再考虑：

- **CrisperWhisper 上 iPhone。** 许可证：Fred 自用、无收益时，运行和转换格式都允许；条款里"非商业用途不包括生产或运营部署"一句有模糊处，上架或给别人用前要买商业许可。技术：官方只有 Python 版，有 small / medium / turbo / large 四个大小；要用 WhisperKit 的转换工具自己转 CoreML。"逐字稿 / 本意稿"切换转换后能否保留，还没验证。先在 Mac 上测效果，再决定是否转换。
- **上面"建议的下一轮"整个识别实验**（FluidAudio CTC、OpenPronounce、二选一声学验证、speechocean762）。等 Fred 决定后再写成任务。
