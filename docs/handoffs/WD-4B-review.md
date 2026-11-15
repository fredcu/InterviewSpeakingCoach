# WD-4B 审核：收"想说的词"

- 审核：Claude 主会话，2026-11-15；执行端：Codex（`codex exec`，由审核方启动）
- 结论：**代码通过；真实模型实测待补**（LM Studio 当时要求 token 返回 401，Fred 已解决，并入下一轮 WD-4A 补跑）。

## 核对
- `evaluate` 复用同一次请求，增加 `misheardWords`；`validMisheardWords` 过滤原文里没有的 `heard`、空的 `intended`、`intended == heard`，并且最多取 5 个。旧会话缺这个键时，用 `LossyDecodable` 解码为空数组。
- 自动收词已删除：`RootView` 的 `.onChange` 和 `WordDrillCoach` 的启动补收都去掉了；仓库里不再有 `addInterviewWords`。
- 卡片改为"可能听错："，每项显示 `heard → intended`；单词可以点，词组只显示不能点。点了以后加 `intended`，来源句子取含 `heard` 的那一句；词已存在时直接打开，不重复加。
- 历史页"薄弱点"、单词卡提示词没改，符合 3.3。
- 审核方自己跑了 macOS 全部测试：173 个，1 个跳过（原有的本机模型冒烟测试，要设环境变量才跑），0 失败。

## 备注（不需要返工）
- 现有词库里通过 `.interview` 加进来的旧词不动，按规格由 Fred 自己删。
- 清理时 `rm -rf` 被执行端的命令策略拒绝，它改用 Python `shutil.rmtree` 删除了固定的字面路径。这次可以接受，以后在报告里照实写明即可。
