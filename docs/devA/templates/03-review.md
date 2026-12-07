---
issue: ON-30
stage: deva_design_review | deva_code_review
author: devA-review-grok
round: 1
date: YYYY-MM-DD
verdict: approve
blocking_ac: none
upstream_branch: agent/deva-design-gemini/<task>
upstream_sha: <被评审的提交>
upstream_path: docs/devA/issues/ON-30/01-spec.md
---

# <ISSUE-KEY> 评审结论 · 第 <N> 轮

`stage` 取 `review-design` 或 `review-code`；`verdict` 取 `approve` 或 `request-changes`。
文件名：`03-review-design-r<N>.md` / `03-review-code-r<N>.md`。

## 1. 结论
一句话：通过 / 打回。打回时必须给出下一条要改什么。

## 2. 逐条 AC 判定

| 编号 | 判定（满足/不满足/无法判定） | 依据（文件:行 或 证据文件） | 说明 |
|---|---|---|---|
| AC-1 | 满足 | `entry/src/main/ets/...:42` | |

## 3. 问题清单

按严重度排序，每条必须可执行：

| # | 级别（blocker/major/minor） | 位置 | 问题 | 建议改法 | 关联 AC |
|---|---|---|---|---|---|
| 1 | blocker |  |  |  |  |

规则：
- `blocker` = 会让 AC 不成立、会破坏已有行为、有安全/数据风险。必须打回。
- `major` = 明显缺陷但可带条件通过，由组长决定是否本票修。
- `minor` = 记录不拦，写「不影响本轮结论」。
- 只写这次真实发现的问题；没问题就写「未发现问题」，不要凑数。

## 4. 未覆盖的检查项
| 检查项 | 为什么没查（缺环境/超范围） |
|---|---|

## 5. 下一环入口
- approve 时交付给：`deva_design_review` → devA-build-codex（`deva_build`）；`deva_code_review` → devA-gate-opencode（`deva_gate`）
- request-changes 时退回：`deva_design_review` → `deva_design`；`deva_code_review` → `deva_build`
- 下游读取：本文件第 2 节（逐条判定）+ 第 3 节（blocker 是否已清）
