---
issue: ON-30
stage: deva_build
author: devA-build-codex
revision: 1
date: YYYY-MM-DD
branch: agent/deva-build-codex/<task>
base_sha: <origin/main 的 sha>
upstream_branch: agent/deva-design-gemini/<task>
upstream_sha: <spec 所在提交>
upstream_path: docs/devA/issues/ON-30/01-spec.md
status: ready-for-review
---

# <ISSUE-KEY> 实现报告（第 <N> 版）

## 1. 环境
| 项 | 值 |
|---|---|
| hvigor / DevEco | 可用 / 不可用（版本） |
| SDK | API xx |
| 设备 / 模拟器 | 有 / 无 |
| 构建命令 | `...` |

环境不可用时必须写明缺什么，不要省略本节。

## 2. 改动清单
| 文件 | 类型（新增/修改/删除） | 对应 AC | 说明 |
|---|---|---|---|

`git diff --stat <base_sha>..HEAD` 的原始输出贴在第 5 节。

## 3. 逐条 AC 证据

| 编号 | 结论（通过/不通过/无法验证） | 命令 | 退出码 | 证据文件 |
|---|---|---|---|---|
| AC-1 | 通过 | `...` | 0 | `evidence/AC-1.log` |
| AC-2 | 无法验证 | `...` | - | `evidence/AC-2.log` |

证据文件必须真实存在，内容为命令原文 + 原始输出，不许手写摘要。

## 4. 规格外改动（默认不允许）
| 为什么必须改 | 影响面 | 是否已告诉组长 |
|---|---|---|

没有就写「无」。有则本环节结束前必须先 @devA-leader-deepseek 确认。

## 5. 原始输出
```text
$ git diff --stat <base_sha>..HEAD
<原文>

$ <验证命令>
<原文 + 退出码>
```

## 6. 未解决 / 风险
没有就写「无」。

## 7. 下一环入口
- 交付给：devA-review-grok（`deva_code_review`）
- 分支 / 提交：`<branch>` @ `<sha>`
- 读取：`docs/devA/issues/<ISSUE-KEY>/02-build-report.md` 第 3 节表格 + `evidence/`
- 阻塞判断：第 3 节任一 AC 缺证据文件或退出码 → review 直接 request changes
