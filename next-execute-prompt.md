# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

**目前没有待做任务。** 下一个任务由审核方写进这里之前，执行端不要开工。

WD-4C（把实测出的 12 个易错词加进词库）由 Fred 在 App 里手动做，不是执行端的任务。

已通过任务的状态：

| 任务 | 状态 | 审核 |
|---|---|---|
| WD-4A | 已通过（返工后；真机实时录音待 Fred 同意后实测） | `docs/handoffs/WD-4A-review.md` |
| WD-4B | 已通过 | `docs/handoffs/WD-4B-review.md` |
| WD-4D | 已通过（WD-4A 补了一处：目标词置信度为 0 时判断不了） | `docs/handoffs/WD-4D-review.md` |
| OD-1c | 已通过 | `docs/handoffs/OD-1c-review.md` |
| JP-1 | 已通过（返工 1 次后） | `docs/handoffs/JP-1-review.md` |
| IM-1 | 已通过 | `docs/handoffs/IM-1-review.md` |
| OD-1b | 已通过（待装 Fred 的 iPhone 评测） | `docs/handoffs/OD-1b-review.md` |
| OD-1a | 已通过 | `docs/handoffs/OD-1a-review.md` |
| EN-1 | 已通过 | `docs/handoffs/EN-1-review.md` |
| L10N-1 | 已通过（运行中切换语言待 Fred 手动确认） | `docs/handoffs/L10N-1-review.md` |
| OD-3 | 3.4 已通过；其余拆成 OD-3a / OD-3b | `docs/handoffs/OD-3-review.md` |
| OD-3a | 已通过（返工 2 次后） | `docs/handoffs/OD-3a-review.md` |
| OD-3b | 取消（Fred 2026-11-09）：改为 OD-1 之后真机实际使用 | — |
| OD-1 | 已通过（返工 1 次后） | `docs/handoffs/OD-1-review.md` |
| FX-1 | 已通过 | `docs/handoffs/FX-1-review.md` |
| PV-1 | 已通过 | `docs/handoffs/PV-1-review.md` |
| TK-1 | 已通过 | `docs/handoffs/TK-1-review.md` |
| OD-0 | 阶段 A 已通过。Fred 2026-11-09 决定：跳过 LM Studio 对照数据（他没有 token）；阶段 B 待定 | `docs/handoffs/OD-0-review.md` |

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1、QS-1、PH-1、BR-1、WD-1、WD-2、WD-3、PV-1、TK-1、EN-1、L10N-1、FX-1、OD-3a、OD-1、OD-1a、OD-1b、IM-1、JP-1、OD-1c（审核见 `docs/handoffs/<任务>-review.md`）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project/InterviewSpeakingCoach log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project/InterviewSpeakingCoach branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project/InterviewSpeakingCoach status --short` 只允许出现 `next-execute-prompt.md`（审核方刚写的，尚未提交），以及本批里前面任务的改动（审核通过后才由审核方提交，所以做第 2、3 个任务时状态里会有前一个任务的文件，这是预期的）；其余路径出现就停下，报告实际输出，不要自行修正。本目录是独立仓库；不在上一级 `/Users/fredcu/Project` 运行 git 命令。
3. 临时目录：`~/Project-work/isc-<任务编号>/`。

### 1.2 不做
- 不提交、不推送、不建分支或 worktree、不 `git reset` / `git clean` / `git add -A`。
- 不装真机、不改 LM Studio 设置、不碰兄弟项目。
- 只改任务里"允许改动的路径"；超出时先停下，在报告里说明理由。
- 改了 `project.yml` 或增删文件后运行 `xcodegen generate`，不手改 `project.pbxproj`。

### 1.3 构建清理
按 `AGENTS.md`「构建产物」：
- 每次 `xcodebuild` 传 `-derivedDataPath ~/Project-work/isc-<任务编号>/dd.noindex`；结束时先打印完整字面路径，再删除该路径。
- 运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删除列出的所有构建副本（删 `Build/Products` 的上一层目录；`~/Library/Developer/Xcode/DerivedData/` 下的只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删；`/Applications/InterviewSpeakingCoach.app` 是 Fred 在用的，不删）。再跑一次，报告删了几个、共多大。

### 1.4 完成报告
- 写到上表"完成报告"一栏的路径，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project/InterviewSpeakingCoach status --short` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
- 不要改本文件；任务状态由审核方更新。
- 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
- 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。

### 1.5 UI 文案
不加不必要的副标题、说明行、提示文字，用分组、顺序、排版说明（`AGENTS.md`「UI 文案」）。下面规格里列出的文字就是全部文字；要多加一行，先想排版能不能解决。

---

## 2. 审核方备注（执行端不用管）
- **OD-2 预案（HF 导入，Fred 2026-11-09 要求过，OD-1 之后再写规格）**：输入 `owner/repo`，先请求 `https://huggingface.co/api/models/<id>` 看文件清单和大小。必须是 MLX 格式（`config.json`、`*.safetensors`、tokenizer 文件齐全）；`model_type` 要在所链接的 `mlx-swift-lm` 版本支持范围内；受限（需登录）仓库不支持；总大小超过内存门槛直接拒绝（iOS 因内存超限被系统杀掉无法捕获，必须在下载前拦）；只允许 `huggingface.co` 的 https，按 HF 给的 sha256 校验；启用前先跑一遍 OD-0 的自动检查，不过关不启用；显示许可证。导入的模型也只服务轻量任务。
- **模型调研结论（审核方 2026-11-09）**：判断依据是 iPhone 17 Pro Max 单 App 约 6 GB（开发者论坛实测，`increased-memory-limit` 不提高；不是 Apple 官方数字）。Gemma 4 E2B 按 Fred 要求回到候选（英文提示重测）。Ternary Bonsai 8B / 4B（第一代，标准 MLX 2-bit）加入候选。排除：Bonsai 2 系列（含 Fred 在 LM Studio 手机版看到的 Ternary Bonsai 2 4B；`model_type` `prism_hadamard_qwen35`，需要激活值 Hadamard 变换，`mlx-swift-lm` 3.32.3 和 2026-11-09 的 main 都不支持，只有 Python 的 mlx-vlm 0.7.8 支持，等上游 Swift 支持再加）、1-bit Bonsai（4B/8B/27B，都要 PrismML 的 mlx-swift 分支）、Bonsai 27B（1-bit，4K 上下文峰值约 5.9 GB，要换 PrismML 的 mlx-swift 分支，iPhone 上解码约 11 tok/s）、Qwen3-8B 和 Qwen3.5 9B（权重 4.6–6 GB）、LFM2.5 8B-A1B（4.76 GB）、Ornith 9B（写代码的 agent 模型，只有 GGUF）、Apple Foundation Models（OD-0 wordCard 26.7%）、LFM3（mlx-community 没有 MLX 版，且 3.32.3 不认这个架构）。
- **OD-1 之后的待决事项**：(1) E4B 普通版在 Mac 上峰值 4.18 GiB，iPhone 单 App 上限约 6 GB，长提示时几乎没有余量，被系统杀掉无法捕获。OD-3 后看 `qat-mobile` 版能否替代。(2) 需要 Fred 在开发者账号给 iOS App ID 打开 Increased Memory Limit capability，然后才能加权限、真机安装。(3) 下载速度：OD-0 时单连接约 1.5 MB/s，Qwen 2.9 GB 要约 30 分钟；OD-1 冒烟会给出产品下载器的真实速度，慢再另立项做分段并行。
- PV-1 已通过，但还需要 Fred 用真实 OpenAI key 试一次（模型 ID 由 Fred 填）；`temperature` 不发是我的保守选择，若 Fred 觉得输出太发散，再单独加。
- `earlier.suffix(5)` 已经只带最近 5 题，`max_tokens` 只是上限不是花费，所以都不动；等 PV-1 的用量日志有真实数据再决定要不要精简 `evaluate` 的历史。
- 旧备注：单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 旧备注：如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
