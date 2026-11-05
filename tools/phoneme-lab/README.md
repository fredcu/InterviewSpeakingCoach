# PH-1 音素评分实验

在 macOS arm64、Python 3.11 上离线比较 M0、M2、M3。使用同一份 `facebook/wav2vec2-lv-60-espeak-cv-ft` 模型，固定 revision `ae45363bf3413b374fecd9dc8bc1df0e24c3b7f4`；音频和模型均留在本机。模型词表由 `vocab.json` 读取，ARPAbet 参考音素映射见 `arpabet_ipa.tsv`。脚本只使用模型特征提取器，不需要 tokenizer 的 `phonemizer` 依赖。

## 一次性准备

```sh
/opt/homebrew/bin/python3.11 -m venv ~/Project-work/isc-PH-1/venv
~/Project-work/isc-PH-1/venv/bin/python -m pip install -r tools/phoneme-lab/requirements.txt
mkdir -p ~/Project-work/isc-PH-1/data/archive ~/Project-work/isc-PH-1/data/extracted ~/Project-work/isc-PH-1/results ~/Project-work/isc-PH-1/hf
curl --fail --location --retry 3 --output ~/Project-work/isc-PH-1/data/archive/speechocean762.tar.gz https://openslr.trmal.net/resources/101/speechocean762.tar.gz
shasum -a 256 ~/Project-work/isc-PH-1/data/archive/speechocean762.tar.gz
```

本次下载归档的 SHA-256：`876c34b828c2ebcc35ba2ff1ba5947d50e6b0162fc4a4af91db0942422b3bdd5`。

## 安全解压与运行

```sh
HF_HOME=~/Project-work/isc-PH-1/hf ~/Project-work/isc-PH-1/venv/bin/python -I tools/phoneme-lab/experiment.py --extract
HF_HOME=~/Project-work/isc-PH-1/hf ~/Project-work/isc-PH-1/venv/bin/python -I tools/phoneme-lab/experiment.py
```

脚本拒绝 tar 链接、设备文件、目录穿越和非空目标目录，展开上限为 2 GB。固定随机种子 `20261106`：从官方 train 抽 500 句校准，从官方 test 抽 1000 句评估。ID 写到 `~/Project-work/isc-PH-1/results/split-ids.json`，指标、阈值和 10 条例句写到 `experiment-results.json`。M2/M3 分别针对两个人工分数标准在校准集选择不超过 10% 正常音素误报率的阈值；测试集不参与调阈值。

M2 GOP = 参考音素对数后验均值 − 同一强制对齐片段上最佳其他非 blank 音素对数后验均值。M3 =（混淆版本强制对齐路径对数似然 − 参考路径对数似然）/ 声学帧数；词尾辅音漏读通过删除该词最后一个辅音形成候选。M0 贪心 CTC 解码后，与参考音素做 Levenshtein 对齐；插入错误归到前一个参考音素，句首插入归到第一个参考音素，以便给出固定长度的音素和词级判定。

TorchAudio 2.8.0 的 `torchaudio.functional.forced_align` 会显示弃用警告；实验按 handoff 固定使用该版本。脚本启动时有小型断言自检，覆盖 CTC 折叠、编辑对齐、二分类指标和 forced alignment。
