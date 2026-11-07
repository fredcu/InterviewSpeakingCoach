# BR-1 完成报告

## 任务与角色

- 任务：BR-1 改名与新图标。
- 角色：执行端。
- 基线 HEAD：`9c75019 docs(interview-coach): BR-1 rename and icon, WD-1/WD-2 word pronunciation drill specs`。

## 改动文件

- `Support/iOS-Info.plist`、`Support/macOS-Info.plist`：显示名均改为 `Interview & Speaking Coach`。
- `README.md`：产品标题改名。
- `CHANGELOG.md`：新增改名与图标记录。
- `tools/make-icon.swift`：新增 CoreGraphics 图标生成脚本。
- `Resources/Assets.xcassets/AppIcon.appiconset/ios-1024.png`、`mac-1024.png`、`mac-512.png`、`mac-256.png`、`mac-128.png`、`mac-64.png`、`mac-32.png`、`mac-16.png`：按规格重绘。

以下为报告写入前的 `git -C /Users/fredcu/Project status --short InterviewSpeakingCoach` 原样输出；后续 WD-1 文件已在此时出现：

```text
 M InterviewSpeakingCoach/CHANGELOG.md
 M InterviewSpeakingCoach/InterviewSpeakingCoach.xcodeproj/project.pbxproj
 M InterviewSpeakingCoach/Models/InterviewModels.swift
 M InterviewSpeakingCoach/Models/PronunciationPractice.swift
 M InterviewSpeakingCoach/README.md
 M InterviewSpeakingCoach/Resources/Assets.xcassets/AppIcon.appiconset/ios-1024.png
 M InterviewSpeakingCoach/Resources/Assets.xcassets/AppIcon.appiconset/mac-1024.png
 M InterviewSpeakingCoach/Resources/Assets.xcassets/AppIcon.appiconset/mac-128.png
 M InterviewSpeakingCoach/Resources/Assets.xcassets/AppIcon.appiconset/mac-16.png
 M InterviewSpeakingCoach/Resources/Assets.xcassets/AppIcon.appiconset/mac-256.png
 M InterviewSpeakingCoach/Resources/Assets.xcassets/AppIcon.appiconset/mac-32.png
 M InterviewSpeakingCoach/Resources/Assets.xcassets/AppIcon.appiconset/mac-512.png
 M InterviewSpeakingCoach/Resources/Assets.xcassets/AppIcon.appiconset/mac-64.png
 M InterviewSpeakingCoach/Services/LLMClient.swift
 M InterviewSpeakingCoach/Services/SpeechInput.swift
 M InterviewSpeakingCoach/Services/SpeechMetrics.swift
 M InterviewSpeakingCoach/Services/SpeechOutput.swift
 M InterviewSpeakingCoach/Support/iOS-Info.plist
 M InterviewSpeakingCoach/Support/macOS-Info.plist
 M InterviewSpeakingCoach/Tests/PronunciationPracticeTests.swift
 M InterviewSpeakingCoach/Tests/SpeechMetricsTests.swift
 M InterviewSpeakingCoach/ViewModels/InterviewCoach.swift
?? InterviewSpeakingCoach/Models/PracticeWord.swift
?? InterviewSpeakingCoach/Models/WordDrill.swift
?? InterviewSpeakingCoach/Services/PracticeWordStore.swift
?? InterviewSpeakingCoach/Tests/PracticeWordTests.swift
?? InterviewSpeakingCoach/Tests/WordDrillTests.swift
?? InterviewSpeakingCoach/tools/make-icon.swift
```

## 实际命令与结果

- `qlmanage -t -s 1024 -o "$HOME/Project-work/isc-BR-1" docs/design/icon-v2.svg`：成功生成预览。
- `swift tools/make-icon.swift Resources/Assets.xcassets/AppIcon.appiconset`：成功生成 8 个 PNG，可重复运行。
- `plutil -lint Support/iOS-Info.plist Support/macOS-Info.plist`：两个 plist 均为 `OK`。
- `sips -g hasAlpha Resources/Assets.xcassets/AppIcon.appiconset/ios-1024.png`：`hasAlpha: no`。
- `sips -g pixelWidth -g pixelHeight Resources/Assets.xcassets/AppIcon.appiconset/*.png`：8 个 PNG 的宽高均与文件名及规格一致。
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath "$HOME/Project-work/isc-BR-1/dd.noindex" build`：`BUILD SUCCEEDED`。
- `xcodebuild -scheme InterviewSpeakingCoach-iOS -destination 'generic/platform=iOS' -derivedDataPath "$HOME/Project-work/isc-BR-1/dd.noindex" build`：`BUILD SUCCEEDED`。
- `xcodebuild -scheme InterviewSpeakingCoach-macOS -derivedDataPath "$HOME/Project-work/isc-BR-1/dd.noindex" test`：57 项通过，0 失败。
- `plutil -p` 检查两个构建 App 的 `Info.plist`，原文行相同：

```text
  "CFBundleDisplayName" => "Interview & Speaking Coach"
  "CFBundleName" => "Interview & Speaking Coach"
```

- 图标目视检查：`ios-1024.png` 的气泡、隔离缝、五根声波和渐变与 SVG 预览一致；`mac-1024.png` 保持相同图形并按规格缩至圆角背景内；`mac-128.png` 保留完整问号和五根声波；`mac-32.png` 去掉问号并保留三根简化声波。
- 构建使用的 `/Users/fredcu/Project-work/isc-BR-1/dd.noindex` 已删除。

## 未验证与遗留

- iPhone 主屏显示名是否截断，留给 Fred 验收；没有自行设置短名。
- 未在真机查看图标。

## 下一个角色

Claude 主会话独立审核。

完成时间：14:46
