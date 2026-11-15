# InterviewSpeakingCoach 协作规则

## 项目

原生 SwiftUI App（iPhone + Mac），给 Fred 练英语面试口语：模型扮演澳大利亚招聘经理提问，Fred 语音回答，App 本地转写，模型评分并追问。模型走 Mac 上的 LM Studio（OpenAI 兼容接口）。方案见 `docs/SPEECH_ASSESSMENT_PLAN.md`，路线图见 `docs/ROADMAP.md`。

## 角色

- **Fred**：定方向、试用、验收。
- **实现**：外部执行端（文档里不写模型名）。2026-11-15 起由审核方（Claude 主会话）在后台用 `codex exec` 启动，不再由 Fred 手动派发。按 `next-execute-prompt.md` 写代码、自测、交接。
- **审核与疑难修复**：Claude 主会话。不做普通实现。返工升级（全局规则）：外部执行端修 3 次仍失败 → Sonnet 子进程修 2 次 → Opus 子进程。主会话每轮都审。
- 实现者不得给自己的实现签发通过。

## 文档

- **唯一交接文档**：根目录 `next-execute-prompt.md`（Fred 2026-11-05）。给外部执行端的所有任务（新任务、返工）都写在这一个文件里：任务表 + 通用规则 + 每个任务一节完整规格。不另写执行交接或开发文档。Fred 派发时只说"执行 `next-execute-prompt.md`"，不另外指定任务，所以文件开头必须写死本次做哪些任务、什么顺序；执行端照做，不扩大范围。
- 执行端不改 `next-execute-prompt.md`；完成后写 `docs/handoffs/<任务编号>-completed.md`。
- 审核写 `docs/handoffs/<任务编号>-review.md`，并更新 `next-execute-prompt.md`：通过的任务删掉那一节、任务表标「已通过」；需返工的，把返工范围写进该任务那一节，标明返工第 N 次。
- `docs/dev/SA-A_Speech_Metrics.md`、`docs/handoffs/SA-A-execute.md` 是改规则前的历史记录，以后不再这样拆分。

## 工作区

- 目录 `/Users/fredcu/Project/InterviewSpeakingCoach`，本身就是独立 git 仓库（2026-11-10 起），远程 `origin` = `https://github.com/fredcu/InterviewSpeakingCoach`（私有）。**只用 `main`，不建分支、不建 worktree。**
- 上一级 `/Users/fredcu/Project` 是另一个仓库，已忽略本目录。不在上一级运行 git 命令，不改兄弟项目（`../Depthrift`、`../Constellume` 等）。
- 只改开发文档允许的路径。
- 实现者不 `git reset`、不 `git clean`、不 `git add -A`，不提交、不推送；审核通过后由审核方提交并 `git push`。
- 工程由 XcodeGen 生成：改 `project.yml` 或增删文件后运行 `xcodegen generate`，不要手改 `project.pbxproj`。
- 编译通过不等于正确：交接里写清实际跑了哪些命令、结果如何、哪些没验证。

## 模型服务

- LM Studio：`http://127.0.0.1:1234/v1`（iPhone 用 `http://192.168.1.249:1234/v1`）。模型 `google/gemma-4-26b-a4b-qat`，Thinking 关，上下文 16384。
- 不改 LM Studio 的任何设置；它的 System Prompt 框保持空（App 自己发系统提示）。

## 构建产物（强制）

- 每次 `xcodebuild` 都传 `-derivedDataPath ~/Project-work/isc-<任务编号>/dd.noindex`。
- 任务结束时，先打印要删的完整路径，再 `rm -rf` 该路径。不要 `rm -rf` 命令替换的结果。
- 交接前运行 `mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'`，删掉列出的所有构建副本（删 `Build/Products` 的上一层目录）；`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 只在 `pgrep -x Xcode` 和 `pgrep xcodebuild` 都无输出时删。再跑一次 `mdfind`，报告删了几个、共多大。

## 设备

- **真机安装不是默认步骤**：只有审核方提出理由并经 Fred 同意，或 Fred 主动要求时才装。实现端不得自行安装；开发文档和交接的完成步骤里不写真机安装。
- 需要模拟器时复用 `Test - iPhone 18 Pro Max`（`3A6C7AAC-6E98-4124-8916-ADDA5437A7AA`），不新建、不 erase；用完 `xcrun simctl terminate <UDID> net.icuai.interviewspeakingcoach.ios`。不在 `Test - iPad mini` 模拟器上装本项目。
- 签名：团队 `GAFSTKL3RH`，自动签名。Bundle ID：iOS `net.icuai.interviewspeakingcoach.ios`，macOS `net.icuai.interviewspeakingcoach.macos`。

## UI 文案

不加不必要的副标题、说明行、提示文字，用分组、顺序、排版说明。只有主标签和控件本身说不清时才加。

## 交接格式

- 任务编号与角色；
- 实际改动的文件；
- 实际运行的命令和结果；
- 未验证的部分；
- 遗留问题；
- 下一个角色。

总结用中文；代码、命令、路径、错误信息保持原样。

## 完成时间（强制）

总结最后一行固定为 `完成时间：HH:MM`。写之前先运行 `date '+%H:%M'` 读取当地时间，不得估算。无法运行命令时写 `完成时间：无法读取`。
