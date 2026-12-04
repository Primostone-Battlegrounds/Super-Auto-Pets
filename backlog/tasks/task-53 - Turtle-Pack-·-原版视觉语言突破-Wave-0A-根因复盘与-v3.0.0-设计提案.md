---
id: TASK-53
title: Turtle Pack · 原版视觉语言突破 Wave 0A（根因复盘、预算审计与 v3.0.0 设计提案）
status: In Progress
assignee: []
created_date: '2026-12-03'
labels: [design, polish, wave0, spdd]
dependencies: [TASK-52]
ordinal: 44000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

REASONS Canvas · 原版视觉语言与产品质感突破专项 **Wave 0A**：
1. **W0.1 上一轮漏检根因复盘**：基于 PR #114（`e220f07`）、`DESIGN.md`、实际布局与运行时代码，核查生命值图形化未覆盖实时/结算榜单、敌方战绩数据在客户端丢弃、视觉优化被 `920` 预算与深色禁令锁死在旧原型骨架的系统性根因，沉淀至 [`docs/evidence/w0-root-cause-and-budget-audit.md`](../../docs/evidence/w0-root-cause-and-budget-audit.md)。
2. **W0.2 资源盘点与多控件组隔离可行性验证**：全量盘点 `platform/turtle_layout.mjs` 916/918 控件、共享肖像池 `11×44L + 2×20L` 精确图元需求、冗余控件清单及三波 960 控件收支账本；在隔离 GIL 中实测多 `UIControlGroup`（`919 + 95 + 4 = 1,018` 静态控件），记录 MCP 静态跨组寻址约束及 `PENDING_OFFICIAL_CLIENT` 结论，明确生产路径继续采用单组 `<= 960`。
3. **W0.3 提案 `v3.0.0` 设计规范与修订 `DESIGN.md`**：在不动历史冻结 `docs/design/revisions/v2.0.0/` 前提下，新增 `docs/design/revisions/v3.0.0/`（`SPECIFICATION.md`、`INTERACTIONS.md`、`ACCEPTANCE.md`、`prototype/index.html`），在 `docs/design/manifest.json` 注册 `v3.0.0 (Proposed)`，并修订 `DESIGN.md` 解禁半透明深色浮动控件、近物紧凑浮层、图形化排行与新工程预算（单组 `<= 960` / `maxChildren <= 48` / `GIL <= 5 MiB`）。

[设计总纲](../../DESIGN.md) · [v3.0.0 规范](../../docs/design/revisions/v3.0.0/SPECIFICATION.md) · [Wave 0 审计](../../docs/evidence/w0-root-cause-and-budget-audit.md)
<!-- SECTION:DESCRIPTION:END -->
