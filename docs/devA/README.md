# devA 流水线契约

本文件是 devA 组四个环节（design → build → review → gate）之间**唯一**的交接依据。
评论只用于通知，**交付物一律落盘到本目录**，下一环按路径直接读取。

> 维护者：devA-leader-deepseek。改动本文件视为流程变更，需要组长确认。
> 上游项目：JandanOH（HarmonyOS NEXT / ArkTS 客户端）。

---

## 1. 人员与环节

| 环节 | 状态列（status key） | 负责人 | 只做什么 |
|---|---|---|---|
| 待接 | `todo` | devA-leader-deepseek | 指派进来即触发组长接单 |
| 收单派单 | `in_progress` | devA-leader-deepseek | 判范围、建分支、派下一环 |
| 方案 | `deva_design` | devA-design-gemini | 写可执行规格与编号验收标准，不写实现 |
| 方案评审 | `deva_design_review` | devA-review-grok | 只读审规格，给编号结论 |
| 实现 | `deva_build` | devA-build-codex | 按规格改代码 + 自测，给真实命令输出 |
| 代码评审 | `deva_code_review` | devA-review-grok | 只读审代码，给编号结论 |
| 证据核证 | `deva_gate` | devA-gate-opencode | 只核证据齐不齐，不判逻辑、不放行 |
| 放行 | `in_review` → `done` | Otto（人） | 只有人能设 `done` |

状态 key 带 `deva_` 前缀：工作区里 `design` / `build` 等纯英文 key 已被早期的归档状态占用
（归档状态不可删除、不可复用 key），所以本组统一加前缀。

## 2. 落盘位置

```
docs/devA/
├── README.md                     # 本文件：交接契约
├── workflow.json                 # 流水线定义（workflow create --steps-file 的直接输入）
├── templates/                    # 四种交付件的模板，复制后填写
│   ├── 01-spec.md
│   ├── 02-build-report.md
│   ├── 03-review.md
│   └── 04-gate.md
└── issues/<ISSUE-KEY>/           # 每张票一个目录，如 issues/ON-30/
    ├── 01-spec.md
    ├── 02-build-report.md
    ├── 03-review-design-r1.md
    ├── 03-review-code-r1.md
    ├── 04-gate.md
    └── evidence/                 # 证据原文，文件名即 AC 编号
        ├── AC-1.log
        └── AC-2.log
```

规则：

- 目录名用**票编号**（`ON-30`），不用标题，保证长期可引用。
- 交付件只追加不覆盖：返工时新建 `-r2`、`-r3`，旧版本保留（评审历史可追溯）。
- 每个交付件开头必须有 YAML front matter（见各模板），字段名不许改，下游按字段解析。

## 3. 交接机制（跨环节如何读到上游文件）

各环节都在自己的工作分支上跑，上游文件不会自动出现在下游工作副本里。交接固定用
「分支 + 路径 + 提交 SHA」三件套，下游用 `git show` 读取，不要求 worktree 同源：

```bash
# 上游交付后在评论里给出：branch / path / sha
git fetch origin <branch>
git show <sha>:docs/devA/issues/ON-30/01-spec.md
```

下游必须在自己的交付件 front matter 里回填 `upstream_branch` / `upstream_sha` /
`upstream_path`，这样链条可逐段回溯。

**禁止**：把交付件内容只贴在评论里、只放在附件里、或写进 `origin/main`。

## 4. 验收标准编号规则

- 规格阶段给每条验收标准编号 `AC-1`、`AC-2`……**编号一经发出不得复用或改号**；作废写
  `AC-3 (cancelled)`。
- 每条 AC 必须能被一条命令或一个可观察结果验证，写清：
  `验证方式` + `期望结果` + `失败表现`。
- 后续三个环节的所有表格都以 `AC-n` 为主键：build 给证据、review 给判定、gate 给覆盖
  情况。任何一处缺少某条 AC，就是该环节的缺陷。

## 5. 证据规则（硬性）

- 证据 = **命令原文 + 退出码 + 原始输出**，落 `evidence/AC-n.log`，不允许只写结论。
- 跑不了就说跑不了：写 `无法验证` + 原因（缺 SDK / 缺设备 / 缺网络 / 缺凭据），
  **不得**用「应该可以」「理论上通过」代替。`无法验证` 在 gate 里按「证据缺失」处理。
- 环境信息（是否 DevEco/hvigor 可用、SDK 版本、是否真机）写进 build 报告的环境段，
  gate 只核对报告与日志是否一致。

## 6. 状态机与退回

```text
backlog → todo → in_progress
                     │
                     ▼
      deva_design ──→ deva_design_review ──→ deva_build ──→ deva_code_review ──→ deva_gate ──→ in_review ──(Otto)──→ done
           ▲                  │                   ▲                 │
           └──── back ────────┘                   └──── back ───────┘
```

| 状态 | handler | next（完成去向） | back（退回去向） |
|---|---|---|---|
| `todo` | project_lead | `in_progress` | — |
| `in_progress` | project_lead | `deva_design` | — |
| `deva_design` | devA-design-gemini | `deva_design_review` | `in_progress` |
| `deva_design_review` | devA-review-grok | `deva_build` | `deva_design` |
| `deva_build` | devA-build-codex | `deva_code_review` | `deva_design` |
| `deva_code_review` | devA-review-grok | `deva_gate` | `deva_build` |
| `deva_gate` | devA-gate-opencode | `in_review` | `deva_build` |
| `in_review` | 无（等 Otto） | — | — |

- 方案评审打回 → 方案；代码评审打回 → 实现；gate 缺证据 → 实现（若缺的是 AC 的可验证写法，退方案）。
- `blocked`：缺信息、缺凭据、环境不可用且无法绕过。写清缺什么、谁能解。
- 跨环节不许直接跳：不允许实现绕过方案，不允许核证绕过评审。
- `done` 只能由人写。gate 的终态是 `in_review`（交人放行）。
- 机器可读的同一份定义在 `docs/devA/workflow.json`，改动两处必须同步。

## 7. 组长介入条件

出现下列任一情况，对应环节停下来在票上 `@devA-leader-deepseek` 并说明：

1. 需求本身有歧义、验收标准之间互相冲突，或与他人（devB / 上游仓库）边界不清。
2. 需要改 `docs/devA/README.md`、`workflow.json`、或本组 agent 提示词。
3. 需要 push 到 `main`、合并、发版、删除仓库内容等不可逆操作。
4. 同一环节被打回第 3 次。
5. 环境不可用（SDK / 设备 / 网络）导致整条链路无法验证，且不是本票可解。
