---
issue: ON-30
stage: deva_design
author: devA-design-gemini
revision: 1
date: YYYY-MM-DD
upstream_branch: none
upstream_sha: none
upstream_path: none
status: ready-for-review
---

# <ISSUE-KEY> 方案规格（第 <N> 版）

## 1. 需求转述
一句话说明这张票要解决的问题，以及**不做**什么。

## 2. 现状
涉及的文件与行号（`entry/src/main/ets/...:42`），当前行为是什么。

## 3. 做法
按步骤写，每步给出要改的文件与改动要点。不写完整代码。

## 4. 验收标准

| 编号 | 标准 | 验证方式（命令/操作） | 期望结果 | 失败表现 |
|---|---|---|---|---|
| AC-1 |  |  |  |  |
| AC-2 |  |  |  |  |

要求：
- 每条 AC 只描述一个可观察结果，能被一条命令或一次点击验证。
- 不许出现「优化」「合理」「适当」这类无法验证的词。
- 无法在本机验证的环境类 AC，显式标注 `无法验证（原因）`。

## 5. 边界与假设
- 允许改动的文件范围：
- 不允许改动的：
- 已知假设（不成立时需要谁确认）：

## 6. 风险
| 风险 | 触发条件 | 缓解 |
|---|---|---|

## 7. 下一环入口
- 交付给：devA-build-codex（`deva_build`）
- 读取：`docs/devA/issues/<ISSUE-KEY>/01-spec.md` 第 3、4 节
- 阻塞判断：第 4 节任一 AC 无「验证方式」即视为未完成，build 应退回 `deva_design`
