---
id: TASK-61
title: Engineering · 隔离 Turtle 既有依赖环与长职责
status: To Do
assignee: []
created_date: '2026-12-04 03:11'
labels:
  - engineering
  - architecture
dependencies:
  - TASK-62
ordinal: 52000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

保留首次基线的 catalog → tier1 → shop → catalog 延迟环。juice.lua 和 turtle_ui.lua 继续受棘轮约束。仅在独立观察到可验证的职责收益时拆分，避免机械搬运既有复杂函数。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 单独验证目录装载、Lua 两版规则、历史诊断与两档 GIL 的等价性。
<!-- AC:END -->
