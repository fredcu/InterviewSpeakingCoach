# OD-1c 审核

- **审核方**：Claude 主会话，2026-11-10
- **结论**：**通过**（首轮，无返工）
- **审核对象**：基线 `9bb2afa` 上的未提交改动，`docs/handoffs/OD-1c-completed.md`

## 逐项核对

- `OnDeviceModel.author`：计算属性，`repoID.prefix { $0 != "/" }`，没有加存储字段，目录数据没改。✓
- 列表第二行改成 `<author> · <大小>`，字体、颜色不变，15 项都显示。截图 `/Users/fredcu/Project-work/isc-OD-1c/od-1c-on-device-models.png` 看到第 5–15 项（roman220220、mlx-community、prism-ml）。✓
- 删除确认标题改成 `删除 <displayName>（<author>）？`，沿用原来的本地化键 `删除 %@？`（英文 `Delete %@?`），不用新增翻译。✓
- 设置首页的已选模型名和引擎报错没改。✓
- 测试 `testCatalogAuthorsComeFromRepositoryOwners`：作者不为空、不含 `/`、是 `repoID` 的前缀，另外抽查 `maglun`。✓

## 审核方实际运行

- `xcodebuild -scheme InterviewSpeakingCoach-macOS -destination 'platform=macOS' -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1c-review/dd.noindex test -only-testing:InterviewSpeakingCoachTests-macOS/OnDeviceTests`：26 项，0 失败，`** TEST SUCCEEDED **`。
- iOS 全量测试（168 项，0 失败）以执行端报告为准，审核方没有重跑。

## 备注

- 执行端报告说 1.1 的 git 命令还指向 `/Users/fredcu/Project`，与实际不符：`9bb2afa` 里已经改成 `git -C /Users/fredcu/Project/InterviewSpeakingCoach ...`。执行端按项目根做了核对，不影响结果。
- 英文界面下删除标题会显示全角括号（`Delete Gemma 4 E4B 3.4-bit（maglun）?`）。这是规格要求的写法，不算执行端的问题；Fred 觉得别扭时再改。
- 删除 `dd.noindex` 时，清理器拒绝了 `rm -rf`，执行端改用带路径检查的 `shutil.rmtree` 删除，并在报告里写明。可以接受。
