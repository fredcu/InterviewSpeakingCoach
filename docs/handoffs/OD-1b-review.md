# OD-1b 审核

- **审核方**：Claude 主会话（2026-11-10）
- **结论**：**通过**

## 核对

- 4 个新项紧跟 `gemma-4-e2b-it-4bit`，id / repo / revision / directoryName / downloadBytes 与规格表一致，`thinking` 都是 `.none`。
- `OnDeviceStore.download`：路径检查（`fileURL(for:fileName:)` 抛 `outsideModelsDirectory`）在循环开头，建父目录在它之后、`moveItem` 之前，符合规格。
- 测试：子目录下载 + 第二次全部跳过；`../x.json` 被 `isDownloadable` 当隐藏文件过滤（`emptyManifest`），`a/../../x.json` 被路径检查拒绝（`outsideModelsDirectory`），两种情况模型目录外都没有文件。执行端把原规格的一个用例拆成两段，理由成立。
- 桩 `OnDeviceStubProtocol` 改成按路径后缀匹配，只影响测试。

## 审核方自己运行

见本文末尾「测试结果」。

## 未验证（留给 Fred 在 iPhone 上）

4 个模型能否在 mlx-swift-lm 3.32.3 下加载、内存峰值、速度、输出质量都没测；maglun 仓库的真实子目录下载也只在桩上验证过。

## 下一步

审核方装机前先备份 App 数据容器；装机要 Fred 在对话里同意（`AGENTS.md`「设备」）。JP-1 返工通过后再一起装，避免 Fred 手机上的数据先经过有缺陷的迁移。

## 测试结果（审核方 2026-11-10 自己运行，工作区含 OD-1a/OD-1b/IM-1/JP-1 全部改动）

```
$ xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-review-batch/dd.noindex test
	 Executed 161 tests, with 1 test skipped and 0 failures (0 unexpected)
** TEST SUCCEEDED **
```

跳过的 1 个是可选的真实模型冒烟测试。iOS 构建和评测工程编译审核方没有重跑，以执行端报告为准。
