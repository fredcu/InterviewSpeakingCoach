# OD-0 审核（阶段 A）

- **结论**：阶段 A 通过，有一项数据待补（LM Studio 对照）
- **审核方**：Claude 主会话

## 核对

- 只新增了允许路径（`tools/ondevice-eval/`、`docs/handoffs/OD-0-*`）；产品代码和产品 `project.yml` 没改；模型在 `~/Project-work/isc-OD-0/models/`（11 GB，保留给阶段 B）；构建目录已删，`mdfind` 只剩 `/Applications/InterviewSpeakingCoach.app`。
- 三份 fixtures 各 30 条，满足规格：库存/供应链词 20（要求 ≥10）、重音不在首音节 11（≥5）、带连字符/撇号 5（≥3）；drill 里 `unclear` 15 / `missed` 15。
- 审核方用脚本从 12 个原始 JSON 重新算过指标，和报告一致：每个文件 30 条、0 个 sample 错误；一次通过率、干净率、检查通过率、首 token / 总耗时中位数都对得上。例：E2B wordCard 30/30 与 18/30，E4B wordCard 29/30 与 25/30，Qwen pronunciationFeedback 27/30，Apple wordCard 8/30 与 0/30。
- 内存：报告的「GB」实际是 GiB（E4B 4.18 GiB = 4.49 GB）。阶段 B 对照 4 GB 线时要统一单位。
- 提示词和解析复用产品代码，没有复制；候选 repo id 和 revision 写明；没有「不可用」候选。
- 对照数据：LM Studio 要 API token，执行端没有，也没去读 Keychain，`reference-*.json` 只有 `loadError`。这是正确的停手，不算执行端的错。

## 观察（不是选型结论）

- Apple Foundation Models：wordCard 一次通过率 26.7%，明显不合格；内存和速度口径不可比。
- E2B：wordCard 一次通过 100% 但干净率 60%（常有音节或例句被 `validated` 丢掉）；wordDrillFeedback 检查通过率 66.7%。
- E4B：质量最好（wordCard 96.7% / 83.3%，两个文字任务 100%），但 Mac 上峰值 4.18 GiB，超过 4 GB 线，iPhone 上能不能跑要阶段 B 才知道。
- Qwen3.5 4B：内存 2.53 GiB；wordCard 干净率 60%；pronunciationFeedback 90%（2 条 Markdown 符号、1 条口音判断）。
- 以上全是 Mac 数据，iPhone 上的内存、首 token、发热都没测。

## 待办

1. **LM Studio 对照**：需要 Fred 提供 LM Studio 的 API token（`ISC_EVAL_LM_API_TOKEN`），执行端或审核方再跑一次 `OnDeviceEval --run-all --candidates reference --output-dir docs/handoffs/OD-0-data`。不改 LM Studio 设置。
2. **阶段 B**：iPhone 真机装评测工具，要先在开发者账号给 App ID 打开 Increased Memory Limit capability（否则签名失败）。真机安装需要 Fred 同意，审核方会单独提理由。
