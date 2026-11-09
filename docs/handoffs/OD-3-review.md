# OD-3 审核（只审 3.4）

- **结论**：3.4 通过；其余未做，OD-3 拆成 OD-3a / OD-3b 重新派发
- **审核方**：Claude 主会话

## 3.4 核对

- 顺序正确：先写快照测试 `Tests/EvaluatePromptSnapshotTests.swift`（3 组入参：有历史有指标、有历史无指标、无历史无指标，`hasNext` 真假都有），在改产品代码前通过；再把 user 提示原样提成 `LLMClient.evaluatePrompt(question:transcript:earlier:hasNext:metrics:)`。
- `evaluate` 现在只调 `evaluatePrompt`，system 仍是 `PromptLibrary.system(job:)`，解析不变。
- 快照里写死的是 EN-1 之后的英文提示，所以它同时把 EN-1 的评分提示固定住了。
- 119 条测试审核方复跑通过。

## 关于没做完的部分

执行端停下的判断是对的（做一半会留下工具改了一半、数据不全的状态）。但工作量估计偏高，重新派发时更正：
- 阶段 A 每条只跑 1 次（不是 2 次），13 个候选约 13 × (90 + 1 预热) ≈ 1200 次短生成；
- OD-0 的 1.5 MB/s 是单连接初值，后来执行端改成 16 段并行下载才跑完，不是实际上限；
- 流水线下载和测试是重叠的，下载时间大部分被测试时间盖住。

## 拆分

- **OD-3a**：工具和数据准备（候选表、fixtures、`evaluate` 任务、3.10 四个变体的代码、`downloadInProgress` 记录），用已经在磁盘上的 Qwen3.5 4B 做冒烟，不下载其他模型。
- **OD-3b**：13 个候选的完整流水线 + 3.10，无人值守长时间运行。
