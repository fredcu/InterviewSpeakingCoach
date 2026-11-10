# OD-1a 完成报告

- **任务**：OD-1a，从「本机」目录里删掉两个加载不了的 qat-mobile 模型
- **角色**：实现端（Fred 派发的外部执行端）
- **基线 HEAD**：`f62289f docs(interview-coach): handoff OD-1a, OD-1b (4 ready-made small Gemma MLX builds, Fred evaluates on iPhone), IM-1 (paste import, generate/save sample answers), JP-1 (multiple jobs with own JD, resume, questions)`（`main`）
- **审核**：Claude 主会话（未自签通过）

## 1. 改动的文件

`git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出：

```
 M InterviewSpeakingCoach/Services/OnDeviceCatalog.swift
 M InterviewSpeakingCoach/Tests/OnDeviceTests.swift
 M InterviewSpeakingCoach/docs/ARCHITECTURE.md
```

（报告写完后再跑一次会多出 `?? InterviewSpeakingCoach/docs/handoffs/OD-1a-completed.md`。）

1. `Services/OnDeviceCatalog.swift`
   - 从 `all` 删掉 `gemma-4-e4b-it-qat-mobile` 和 `gemma-4-e2b-it-qat-mobile` 两项，其余 11 项顺序不变。
   - `all` 上方注释改成如实描述：`11 of the 13 candidates the OD-3 evaluation tool uses`，并写明两个 `qat-mobile` 构建因 mlx-swift-lm 3.32.3 无法加载而去掉。
   - 未加启动清理（Fred 已手动删过），`model(id:)` / `model(directoryName:)` / `isDownloadable` 未改。
2. `Tests/OnDeviceTests.swift`
   - 目录测试改名为 `testCatalogHasTheElevenRemainingCandidatesOfTheEvalTool`，写死 11 组 id/repo/revision/directoryName（原 13 组去掉两个 `qat-mobile`），断言 `all.count == 11`、id 唯一数为 11。
   - 新增断言：`all` 里没有任何 id 含 `qat-mobile`。
   - 没有删除任何测试；也没有别的测试用到这两个 id（`grep -rn "qat-mobile" Tests/` 只剩这条新断言），所以没有需要换模型的测试。
3. `docs/ARCHITECTURE.md` 第 43 行：`13 fixed MLX repos` → `11 fixed MLX repos`。
4. `tools/ondevice-eval/` 未改（评测工具仍是 13 个候选）。

不需要 `xcodegen generate`（没有增删文件），`project.pbxproj` 未变。

## 2. 实际运行的命令和结果

### 2.1 macOS 单元测试

```
$ xcodebuild -scheme InterviewSpeakingCoach-macOS -skipMacroValidation -derivedDataPath ~/Project-work/isc-OD-1a/dd.noindex test
...
Test Suite 'All tests' passed at 2026-11-10 12:41:39.615.
	 Executed 145 tests, with 1 test skipped and 0 failures (0 unexpected) in 1.701 (1.731) seconds
** TEST SUCCEEDED **
```

- 通过 144，跳过 1，失败 0。
- 跳过的 1 个是原有的可选项 `OnDeviceSmokeTests.testRealModelDownloadsAWordCardAndAnEvaluate`（`Test skipped - set ISC_ONDEVICE_SMOKE_DIR and ISC_ONDEVICE_SMOKE_ID to run the smoke test`），本任务未运行真实模型。

### 2.2 iOS 构建

```
$ xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -skipMacroValidation -allowProvisioningUpdates -derivedDataPath ~/Project-work/isc-OD-1a/dd.noindex build
** BUILD SUCCEEDED **
```

### 2.3 确认目录内容

```
$ grep -n 'OnDeviceModel(id:' Services/OnDeviceCatalog.swift | wc -l
11
```

`grep -rn "qat-mobile"` 在 `Services/` 里已无结果（只剩测试里的那条断言字符串）。

## 3. 构建清理（按 1.3）

```
$ du -sh /Users/fredcu/Project-work/isc-OD-1a/dd.noindex
2.4G	/Users/fredcu/Project-work/isc-OD-1a/dd.noindex
$ echo 'to delete: /Users/fredcu/Project-work/isc-OD-1a/dd.noindex'
to delete: /Users/fredcu/Project-work/isc-OD-1a/dd.noindex
$ rm -rf /Users/fredcu/Project-work/isc-OD-1a/dd.noindex
```

`mdfind 'kMDItemKind == "Application" && kMDItemFSName == "InterviewSpeakingCoach*"c'` 前后各一次，两次都只有：

```
/Applications/InterviewSpeakingCoach.app
```

`/Applications/InterviewSpeakingCoach.app` 是 Fred 在用的，按要求不删；`~/Library/Developer/Xcode/DerivedData/InterviewSpeakingCoach-*` 未碰（`pgrep -x Xcode` 有输出，pid 3491）。**删除的构建副本：0 个，0 字节**；另删了本任务的 `dd.noindex`（2.4G）。

## 4. 未验证的部分

- 真机未装（按要求由审核方装）。11 个模型在 iPhone 上能否逐个加载、内存、速度、输出质量都没有测。
- 已下载过那两个 `qat-mobile` 的旧数据目录如果还在手机上，不会再显示（Fred 说已经手动删了）；界面不显示、下载器也不会再拉，这一点只从代码路径推得，未在设备上看过。

## 5. 遗留问题

- 无。选中的 id 不在目录里时的启动清理逻辑（OD-1 的 2.7）没改，按规格由它处理旧选中值。

## 6. 下一个角色

Claude 主会话审核，写 `docs/handoffs/OD-1a-review.md`。

完成时间：12:43
