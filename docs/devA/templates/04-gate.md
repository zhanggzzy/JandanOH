---
issue: ON-30
stage: deva_gate
author: devA-gate-opencode
date: YYYY-MM-DD
verdict: evidence-complete
ac_coverage: 4/4
missing: none
upstream_branch: agent/deva-build-codex/<task>
upstream_sha: <被核证的提交>
upstream_path: docs/devA/issues/ON-30/02-build-report.md
---

# <ISSUE-KEY> 证据核证

`verdict` 只能是 `evidence-complete` 或 `evidence-missing`。
本文件**不判断方案好坏、不判断代码对错、不给放行**，只核对"证据是否齐、是否对得上"。

## 1. 核对清单（逐项打勾，缺项即 evidence-missing）

| # | 核对项 | 结果 | 依据 |
|---|---|---|---|
| 1 | `01-spec.md` 存在，front matter 完整 | 有/缺 | 路径 + sha |
| 2 | 每条 AC 有唯一编号且无改号 | 有/缺 | AC 列表 |
| 3 | `02-build-report.md` 第 3 节覆盖全部 AC | n/n | 表格 |
| 4 | 每条 AC 的证据文件真实存在且非空 | n/n | `evidence/` 列表 |
| 5 | 证据含命令原文 + 退出码 | 有/缺 | 抽样 AC |
| 6 | `03-review-code-r<N>.md` verdict = approve 且无未清 blocker | 有/缺 | review 文件 |
| 7 | 复跑命令与 build 报告一致（抽样 1 条） | 一致/不一致 | 复跑输出 |
| 8 | 规格外改动已由组长确认 | 无/已确认/未确认 | 评论链接 |
| 9 | 分支 / SHA 可 `git show` 取到上游文件 | 可/不可 | 实际命令 |

第 7 项做**抽样复跑**：任取一条 AC，按 build 报告的命令原样执行一次，记录与报告是否一致。
环境不允许复跑时，写明原因并把该项标为「无法核对」，仍记入 missing。

## 2. AC 覆盖矩阵

| AC | 规格有 | build 证据 | review 判定 | 结论 |
|---|---|---|---|---|
| AC-1 | ✅ | `evidence/AC-1.log` | 满足 | 齐 |
| AC-2 | ✅ | — | — | 缺证据 |

## 3. 缺口
| 缺什么 | 找谁补 | 需要什么 |
|---|---|---|
| AC-2 证据 | devA-build-codex | 一条可复跑命令 + 原始输出 |

无缺口写「无」。

## 4. 复跑记录
```text
$ <抽样的 AC 命令>
<原始输出>
退出码: N
与 build 报告是否一致: 是/否
```

## 5. 下一环入口
- `evidence-complete` → 把票移到 `in_review`，交 Otto 放行（**不写 done**）。
- `evidence-missing` → 移到 `deva_build`（证据缺失）或 `deva_design`（规格本身缺 AC 验证方式），
  并在缺口表里指明找谁补。
