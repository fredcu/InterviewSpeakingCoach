# PH-1 完成报告

## 任务与角色

- 任务：PH-1 音素评分离线实验
- 角色：实现端
- 基线 HEAD：`b7d6279 docs(interview-coach): PH-1 offline phoneme scoring experiment spec`
- 分支：`main`
- 结论：按 handoff §2.2 的“需要别的就停下报告”，在下载或修改文件前停止。没有运行评分实验。

## 停止原因

Handoff 只允许下载 `facebook/wav2vec2-lv-60-espeak-cv-ft`，没有列入 OpenPronounce 所需的第二个语音模型。指定的 OpenPronounce commit `74bc17ea406e` 在其 `openpronounce/speech.py` 中把 `MODEL_NAME` 设为 `facebook/wav2vec2-large-960h`；`compare_audio_with_text` 会调用这个模型做转写和声学 embedding。其 README 说明首次使用要下载两个各约 1.2 GB 的 checkpoint（word 和 phone）。若不下载第二个模型、或把它替换为白名单中的 phone 模型，就不能按要求运行“OpenPronounce 原样”，也不能声称四种方法使用同一 acoustic model。[固定版本 README](https://github.com/Halleck45/OpenPronounce/blob/74bc17ea406e6f057f15eea0e70951e1931af868/README.md)、[固定版本 speech.py](https://github.com/Halleck45/OpenPronounce/blob/74bc17ea406e6f057f15eea0e70951e1931af868/openpronounce/speech.py)

此外，该版本默认 TTS 是 `gtts`，第一次合成参考句会联网；改用 Piper 或 Kokoro 又需要下载 handoff 未列出的 TTS 模型。因本任务限定为离线实验，没有调用 gTTS，也没有安装额外 TTS 资源。[OpenPronounce README 配置](https://github.com/Halleck45/OpenPronounce/blob/74bc17ea406e6f057f15eea0e70951e1931af868/README.md)

请先更新 handoff 明确以下事项，之后才能继续实验：

1. 是否允许额外下载 `facebook/wav2vec2-large-960h`（约 1.2 GB），以及 M1 因此使用第二个 acoustic model 时如何解释“所有方法同一模型”的控制条件。
2. M1 参考 TTS 是否允许向 gTTS 发送句子文本，或允许下载 Piper/Kokoro 的离线 TTS 模型；如均不允许，则需规定另一种不改变 M1 判法的复现实验方案。

TorchAudio 2.8 文档还标记 `torchaudio.functional.forced_align` 已弃用，并注明将在 2.9 移除。若保留 M2/M3 方案，依赖需固定到兼容版本；本次没有创建 venv 或安装包。[TorchAudio 2.8 forced_align 文档](https://docs.pytorch.org/audio/2.8/generated/torchaudio.functional.forced_align.html)

## 实际改动文件

- `InterviewSpeakingCoach/docs/handoffs/PH-1-completed.md`：本停止报告。
- 未创建 `tools/phoneme-lab/` 或 `docs/research/PH-1-phoneme-scoring.md`，避免把未运行的实验写成结果。

开工时 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 无输出；写入本报告后状态为：

```text
?? InterviewSpeakingCoach/docs/handoffs/PH-1-completed.md
```

## 实际运行的命令和结果

- `git -C /Users/fredcu/Project log --oneline -1`：`b7d6279 docs(interview-coach): PH-1 offline phoneme scoring experiment spec`。
- `git -C /Users/fredcu/Project branch --show-current`：`main`。
- `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach`：开工时无输出。
- `sed -n ... AGENTS.md`、`docs/research/SA-B-followup-solutions.md`、`docs/research/SA-B-asr-verbatim.md`：读取项目规则和先前实验方案。
- `df -h /Users/fredcu/Project-work`：约 55 GiB 可用。
- `sysctl -n hw.memsize`：`34359738368` 字节（32 GiB）。`uname -a` 显示本机为 arm64。`/opt/homebrew/bin/espeak-ng --version` 显示 `1.52.0`。
- `python3 --version`：`Python 3.15.0`；另检查到 Homebrew `Python 3.14.8`、`Python 3.11.17`。没有创建 venv。
- `ls -la /Users/fredcu/Project-work/isc-PH-1` 与 `test ! -e ...`：PH-1 工作目录不存在。
- OpenSLR 101 页面确认数据为 5000 英语句、母语为普通话的非母语者、5 位人工评分，许可为 CC BY 4.0，归档约 520 MB；没有下载数据。[OpenSLR 101](https://openslr.org/101/)
- `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`：检查前后都只列出 `/Applications/InterviewSpeakingCoach.app`。没有 `Build/Products` 副本可删除；该已安装 App 未触碰。PH-1 不执行 `xcodebuild`。
- 没有下载数据、模型、OpenPronounce 源码或 Python 包；没有运行 Python 实验；没有调用云端 ASR/TTS；没有改 App 或 LM Studio。

## 未验证部分与遗留问题

- M0、M1、M2、M3 均未运行；没有校准/测试划分、指标、速度或内存实测结果，也没有 SHA-256 结果文件。
- 磁盘下载量为 0；`~/Project-work/isc-PH-1/` 尚未创建，按 handoff 不需要清理或删除。
- 需要 Fred / Claude 主会话决定是否扩展模型/TTS 白名单，并修订 M1 和“同一 acoustic model”的实验定义后再重派 PH-1。

## 下一个角色

Fred / Claude 主会话：明确上述下载与离线 TTS 条件，更新 `next-execute-prompt.md`。本实现端不修改唯一 handoff。

完成时间：00:25

## 重新执行（2026-11-06）

### 任务与角色

- 任务：PH-1 离线音素评分实验，按修订后的 handoff 只比较 M0、M2、M3。
- 角色：实现端；研究与实验已执行，尚待 Claude 主会话独立审核。
- 基线 HEAD：`ffd1bfa feat(interview-coach): QS-1 pick questions from bank in feedback mode`。
- 分支：`main`。开工时 `git status --short InterviewSpeakingCoach` 仅有本文件的既存停止报告；未改 `next-execute-prompt.md`。
- 结果：M2 综合最好，但没有方法满足全部 PH-1 接入门槛；不建议现在做 PH-2。详细指标和十句逐词判定见 `docs/research/PH-1-phoneme-scoring.md`。

### 实际改动文件

- 新增 `InterviewSpeakingCoach/tools/phoneme-lab/experiment.py`、`requirements.txt`、`README.md`、`arpabet_ipa.tsv`。
- 新增 `InterviewSpeakingCoach/docs/research/PH-1-phoneme-scoring.md`。
- 在 `InterviewSpeakingCoach/docs/handoffs/PH-1-completed.md` 末尾追加本节；原停止报告保留。
- 完成后 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```text
?? InterviewSpeakingCoach/docs/handoffs/PH-1-completed.md
?? InterviewSpeakingCoach/docs/research/PH-1-phoneme-scoring.md
?? InterviewSpeakingCoach/tools/phoneme-lab/
```

### 下载、环境与实验

- 用 `/opt/homebrew/bin/python3.11 -m venv /Users/fredcu/Project-work/isc-PH-1/venv` 创建隔离环境；`/Users/fredcu/Project-work/isc-PH-1/venv/bin/python -m pip install -r /Users/fredcu/Project/InterviewSpeakingCoach/tools/phoneme-lab/requirements.txt` 成功。Torch `2.8.0`、TorchAudio `2.8.0`、Transformers `4.56.2` 等 29 项依赖均已固定版本。因 Transformers tokenizer 会额外要求 `phonemizer`/`protobuf`，改用模型特征提取器和模型词表；未安装额外包。
- `curl --fail --location --retry 3 --output /Users/fredcu/Project-work/isc-PH-1/data/archive/speechocean762.tar.gz https://openslr.trmal.net/resources/101/speechocean762.tar.gz`：成功，496 MiB；SHA-256 `876c34b828c2ebcc35ba2ff1ba5947d50e6b0162fc4a4af91db0942422b3bdd5`。
- 通过 `experiment.py --extract` 安全解压到 `/Users/fredcu/Project-work/isc-PH-1/data/extracted/`。脚本拒绝目录穿越、链接和特殊文件，并限制展开大小 2 GB。全量检查到官方 train/test 各 2,500 句，抽样的所有音频均存在；修正 `IH`、`UH` 无重音后缀映射后，样本所需 ARPAbet 映射完整。
- 模型固定为 `facebook/wav2vec2-lv-60-espeak-cv-ft` revision `ae45363bf3413b374fecd9dc8bc1df0e24c3b7f4`；`pytorch_model.bin` 为 1,263,535,127 字节，SHA-256：`3173bde9e9ce490fa0f989e413c42f25bc1820c020adc1e6b9b87025b3cfcc5e`。HF 缓存曾同时有同一模型仓库 PR revision 的 `model.safetensors` 副本；确认它不是固定实验 revision 后，删除了该副本和引用，只保留实际使用的主 revision，没有下载其他模型 ID。
- 实验先有一次测试输出变量名错误，在第一条测试记录处停止、未写结果；修正后，以同一固定模型 revision 完整重跑成功：500 句校准、1,000 句测试。测试结果文件 `~/Project-work/isc-PH-1/results/experiment-results.json` SHA-256 `3f594d399a722b50f6bc01c03f51d70c1fc3755978657ceba63a4b362e85c673`；划分 ID 文件 `split-ids.json` SHA-256 `6ff73445ca19eb8e9136a6efdebfdd0f78baab20aa8e21617160f8514b3cf9de`。
- 主标准词级结果：M0 精确率 8.9%、召回率 98.3%、正常词误报率 67.5%；M2 为 16.7%、69.7%、23.4%；M3 覆盖词为 13.5%、67.8%、19.1%。准确率与速度全表见研究报告。主标准下错误覆盖率：M3 音素 49.3%、词 58.6%。
- 加载模型后短句组（≤10 词）p95：M0 0.309 秒、M2 0.310 秒、M3 0.309 秒。官方全部 test 句长 1–10 词，11–30 词组为 0 条，故该速度门槛未验证。冷加载 1.19 秒，进程峰值 RSS `4598824960` 字节。
- 工作目录保留数据、HF 模型缓存、venv 和结果，合计约 3.1 GB（数据目录约 1.2 GB、HF 缓存约 1.2 GB、venv 约 712 MB），低于 6 GB。由 Fred 决定是否删除；命令为 `rm -rf /Users/fredcu/Project-work/isc-PH-1`，本次没有执行。

### 实际运行的命令与检查

- `git -C /Users/fredcu/Project log --oneline -1`：`ffd1bfa feat(interview-coach): QS-1 pick questions from bank in feedback mode`；`git -C /Users/fredcu/Project branch --show-current`：`main`。
- `/Users/fredcu/Project-work/isc-PH-1/venv/bin/python -I -m py_compile tools/phoneme-lab/experiment.py`：退出码 0。脚本启动时的自检覆盖 CTC 折叠、编辑对齐、二分类指标和 TorchAudio forced alignment。
- `HF_HOME=/Users/fredcu/Project-work/isc-PH-1/hf /Users/fredcu/Project-work/isc-PH-1/venv/bin/python -I tools/phoneme-lab/experiment.py --extract --work /Users/fredcu/Project-work/isc-PH-1 --archive /Users/fredcu/Project-work/isc-PH-1/data/archive/speechocean762.tar.gz`：退出码 0，安全解压完成。
- 完整实验命令：`HF_HOME=/Users/fredcu/Project-work/isc-PH-1/hf /Users/fredcu/Project-work/isc-PH-1/venv/bin/python -I tools/phoneme-lab/experiment.py --work /Users/fredcu/Project-work/isc-PH-1 --data /Users/fredcu/Project-work/isc-PH-1/data/extracted/speechocean762 --calibration-count 500 --test-count 1000`：固定 revision 全量重跑退出码 0，生成结果 JSON。
- `git diff --check -- InterviewSpeakingCoach/tools/phoneme-lab InterviewSpeakingCoach/docs/research`：无输出，退出码 0。
- 按 handoff 要求执行两次 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`：两次均只返回 `/Applications/InterviewSpeakingCoach.app`；没有 `Build/Products` 构建副本可删，已安装 App 未触碰。
- 未运行 `xcodebuild`、测试套件、Simulator、设备安装；这是 PH-1 明确排除的范围。没有改 App 工程/源码、LM Studio、兄弟项目，没有提交或暂存文件。

### 未验证部分、遗留问题与下一个角色

- 11–30 词句延迟、App 接入、HTTP 服务、iPhone 局域网请求、真实澳洲口音及 Fred 本人录音均未验证；本任务范围不允许 App、设备或 Fred 音频实验。
- M2/M3 的“正常音素误报 ≤10%”是在校准集满足；测试集词级误报仍为 23.4% / 19.1%，精确率远低于 0.60。M3 只检查指定混淆，覆盖不足。因此不建议进入 PH-2。
- TorchAudio 2.8.0 的 `forced_align` 出现已知弃用警告；本任务按 handoff 固定 2.8.0 并成功运行。
- 下一个角色：Claude 主会话独立审核；实现端未对自身工作签发通过结论。

完成时间：01:37
