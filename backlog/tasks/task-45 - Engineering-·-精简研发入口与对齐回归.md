---
id: TASK-45
title: Engineering · 精简研发入口与对齐回归
status: Done
assignee: []
created_date: '2026-11-30 16:24'
updated_date: '2026-12-09 05:39'
labels: []
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/commit/c7931ee'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/70'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/71'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/73'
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
- [x] #1 原生 Git、Backlog、GitHub PR 与工具链可独立工作。
- [x] #2 保留两版 Lua、Turtle 全量回归及分层 GIL 验收。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#70 9eded0b、#71 c221aed、#73 d5f2b26 已集成。现行 AGENTS、check.sh、check-turtle.sh、隔离 GIL 和 PR 流程均保留；#73 独立复核通过双 Lua Fast/Full。两 AC 工程范围满足。
<!-- SECTION:NOTES:END -->
