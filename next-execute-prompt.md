# 外部执行端交接

本文件是给外部执行端的**唯一交接文档**：所有待做任务都写在这里，不再另有执行交接或开发文档。

- **执行：** Fred 派发的外部执行端
- **审核：** Claude 主会话（实现者不得自签通过）

## 本次要做的

当前没有待办任务。有新任务时，审核方在这里写任务表，并在下面加一节完整规格。

已通过：PB-1、SA-B、SA-C、RA-1、WK-1、FB-1、PR-1、QS-1、PH-1、BR-1、WD-1、WD-2、WD-3（审核见 `docs/handoffs/<任务>-review.md`）。

---

## 1. 通用规则（每个任务都适用）

### 1.1 开工前
1. 记下基线：`git -C /Users/fredcu/Project log --oneline -1`。
2. 确认：
   - `git -C /Users/fredcu/Project branch --show-current` 输出 `main`；
   - `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 里出现的路径，只有任务表里写明"预期未提交"的才算预期；其余路径出现就停下并报告。该命令只看 `InterviewSpeakingCoach` 目录；上一级仓库里兄弟项目（`Depthrift` 等）的改动不在其中，也不是你的，别动。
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
- 写到上表"完成报告"一栏的路径，按 `AGENTS.md`「交接格式」：任务编号与角色、基线 HEAD、实际改动的文件（附 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出）、实际运行的命令和结果、未验证的部分、遗留问题、下一个角色（Claude 主会话审核）。
- 不要改本文件；任务状态由审核方更新。
- 给 Fred 的总结用中文；代码、命令、路径、错误信息保持原样。
- 总结最后一行恰为 `完成时间：HH:MM`。写之前运行 `date '+%H:%M'` 读取，不得估算；无法运行命令时写 `完成时间：无法读取`。

### 1.5 UI 文案
不加不必要的副标题、说明行、提示文字，用分组、顺序、排版说明（`AGENTS.md`「UI 文案」）。下面规格里列出的文字就是全部文字；要多加一行，先想排版能不能解决。

---

## 4. 审核方备注（执行端不用管）
- 单词训练不打分的原因和边界见 `docs/SPEECH_ASSESSMENT_PLAN.md` 第 8 节。
- 如果以后要更准的判断：先和 Fred 重新确认 PH-1 的门槛，并修掉 PH-1 审核第 2 点的参考音素映射问题，再单独立项，不在本批任务里。
