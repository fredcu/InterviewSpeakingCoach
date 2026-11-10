# JP-1 审核

- **审核方**：Claude 主会话（2026-11-10）
- **结论**：**返工第 1 次**（执行端：外部执行端）

数据结构、迁移、写回、切换、两层题目、题库两个入口、面试页菜单、选题页分组、英文都符合规格，截图与规格一致。下面两个问题必须修，第 1 个会丢 Fred 的数据。

## 必须修

### 1. `Jobs.json` 读不出来时会被覆盖（丢数据）

`JobStore.load(in:)` 在文件存在但解码失败时返回 `[]`（`try? decoder.decode(...) ?? []`）。`JobsModel.migrateIfNeeded()` 把 `[]` 当成「第一次启动」，用设置里的五个字段建一个岗位并 `save`，原来的 `Jobs.json`（所有岗位、它们的 JD、简历、本岗位题）被覆盖，找不回来。

会触发的情况：写到一半的文件（虽然是原子写入，但仍可能有外部改动）、以后给 `JobProfile` 加了非可选字段而旧版本 App 读新文件、手工改坏。规格只允许「`Jobs.json` 不存在时」迁移。执行端在报告「遗留问题 3」里自己写到了这个行为，但没有处理。

### 2. 面试进行中可以从设置页切换岗位

面试页的岗位菜单在面试中是禁用的，但设置页的「当前岗位」Picker、「新增岗位」「删除此岗位」随时能点。面试进行中切换后：

- 后面的提问和评分用的是新岗位的 JD 和简历（`LLMConfiguration(from:)` 每次读设置），而这次面试记录的 `jobTitle` / `jobID` 是旧岗位的；
- `clearModelAnswerCache()` 只清缓存，不清 `currentModelAnswer`，屏幕上还是旧岗位的示范回答，点「存入题库」会把它存进**新岗位**；
- 正在生成的示范回答（`prepareModelAnswer` 里的 `Task`）返回后仍写进 `modelAnswerCache`，旧岗位的答案又回到了缓存里。

## 审核方自己运行

见 `OD-1b-review.md`「测试结果」。

## 没要求改、记下来的

- 「当前岗位」Picker 只有 1 个岗位时也显示：按规格保留。
- `flush()` 里 `try? JobStore.save` 失败不提示：本次不改。

---

# 返工第 1 次审核（执行端：外部执行端）

- **审核方**：Claude 主会话（2026-11-10）
- **结论**：**通过**

## 核对

- R1：`JobStore.load` 返回 `.missing` / `.loaded` / `.unreadable`，`[]` 算缺失。读不出来时先改名为 `Jobs.unreadable-<时间>.json` 再迁移；改名失败则 `canWriteJobs = false`，所有写盘（`flush`、增删、存题）都跳过。`loadPracticeQuestions` 读不出来时只给通用题。测试用可注入的 `moveFile` 模拟改名失败，确认 `Jobs.json` 字节不变、目录里没有多出文件。
- R2：设置页 Picker、「新增岗位」「删除此岗位」在 `phase` 不是 `.idle` / `.finished` 时禁用。
- R3：`clearModelAnswerCache()` 清显示答案、来源、错误、生成状态，并递增 `answerGeneration`；生成的 `Task` 返回时计数变了就丢弃结果。`reset()` 同样递增。
- R4：旧词条已删，`LocalizationTests` 检查它不在。

## 审核方自己运行

```
$ xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-review-JP-1r1/dd.noindex test
	 Executed 167 tests, with 1 test skipped and 0 failures (0 unexpected)
** TEST SUCCEEDED **
```

iOS 构建、评测工程编译以执行端报告为准。

## 记下来、不要求改

- 改名失败的那次启动里，存题、改 JD 在界面上看起来成功，但没写盘（规格如此，路径极少见）。
- 真机迁移未测：装机前审核方先备份 App 数据容器，装后核对岗位、题库、历史。
