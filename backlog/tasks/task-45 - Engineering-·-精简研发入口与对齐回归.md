---
id: TASK-45
title: Engineering · 精简研发入口与对齐回归
status: In Progress
assignee: []
created_date: '2026-11-30 16:24'
labels: []
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/commit/c7931ee'
type: chore
ordinal: 37000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

移除 OpenHarness cooperative 入口，将仓库知识和工具集中到根索引。让本地、PR 与隔离交付使用同一回归入口。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 原生 Git、Backlog、GitHub PR 与工具链可独立工作。
- [ ] #2 保留两版 Lua、Turtle 全量回归及分层 GIL 验收。
<!-- AC:END -->
