# BR-1 审核

- 审核：Claude 主会话（2026-11-07）
- 结论：**通过**

## 核对项

| 项 | 结果 |
|---|---|
| 两个 plist | `CFBundleName`、`CFBundleDisplayName` 均为 `Interview &amp; Speaking Coach`；`PRODUCT_NAME`、Bundle ID、`documentsDirectory()` 目录名、权限说明都没动 |
| README、CHANGELOG | 只改产品名；CHANGELOG 新增 Unreleased 一条；`MARKETING_VERSION` 未动 |
| 图标目视 | `ios-1024.png`、`mac-1024.png`、`mac-128.png`、`mac-32.png` 与 `docs/design/icon-v2.svg` 预览一致：提问气泡在后、隔离缝露出渐变、回答气泡在前、五根声波；`mac-32` 去掉「?」改三根声波；mac 版圆角底板四角透明 |
| 像素与透明通道 | `ios-1024.png` `hasAlpha: no`；8 个 PNG 尺寸与文件名一致 |
| 生成脚本 | `tools/make-icon.swift` 无依赖，数字为常量 |
| 测试 | 审核方在含 WD-1/WD-2 半成品的工作区上重跑 macOS 全部测试：81 项，0 失败 |

## 备注

- iPhone 主屏名字截断（26 个字符）留给 Fred 看后再定，未自行设短名，符合规格。
- 提交只含 BR-1 文件；CHANGELOG 只提交 BR-1 那一行，WD 那一行留在工作区。
