---
id: TASK-59
title: Engineering · 校准 G0/M1 历史原生诊断工具链
status: To Do
assignee: []
created_date: '2026-12-04 03:04'
updated_date: '2026-12-09 05:39'
labels:
  - engineering
  - diagnostic
dependencies:
  - TASK-62
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/118'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/140'
ordinal: 50000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

发布和手动 Full 路径仍能调用 G0/M1 验证。其固定 MCP 59c576e4 与共享安装器 67772f2d 有漂移。保留原型、历史证据及回归入口。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 明确各历史诊断的支持范围，验证各入口使用兼容的固定工具链。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#140 实际为 TASK-65 视觉，#118 保留历史探针入口。两 MCP 基线不同，未找到跨入口兼容复核；G0/M1 诊断工具链维护非首发范围。
<!-- SECTION:NOTES:END -->
