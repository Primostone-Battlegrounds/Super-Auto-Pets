---
id: TASK-44
title: 集成 · 暂存候选的默认关闭预览
status: In Progress
assignee:
  - '@codex'
created_date: '2026-11-29 14:02'
labels: []
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/58'
  - >-
    https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/commit/7626203cbd6844d36f9878064e7e0c9ed5a768a0
type: chore
ordinal: 36000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

收拢旧界面与扩充目录候选，把可独立验证的入口提前集成到 develop。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 命令行显式选择六阶 60 只动物目录，保留兼容和 18 只动物入口。
- [ ] #2 原生内部构建可显式预览大厅玩法说明，现有正式构建不包含该入口。
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
沿现有 CLI 和原生内部构建入口移植隔离切片，保留候选原始提交，验证双版本 Lua 和原生回读。
<!-- SECTION:PLAN:END -->
