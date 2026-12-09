---
id: TASK-60
title: Platform · 验证 960 控件与 4 MiB 专项预算
status: To Do
assignee: []
created_date: '2026-12-04 03:09'
updated_date: '2026-12-09 05:39'
labels:
  - engineering
  - platform
  - blocked
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/118'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/141'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/159'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/207'
ordinal: 51000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

专项控件上限与 v3 的 960 对齐，GIL 继续执行 4 MiB 专项上限。以保留已批准的榜单功能、布局和输入行为为前提，复验单人及好友档的原生读回与专项预算。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 在两档同 GUID 隔离候选中实测 ≤960 控件、单容器 ≤48、单 Lua ≤320 KB、总 Lua ≤800 KB、GIL ≤4 MiB。
- [ ] #2 通过双 Lua 回归、原生读回和两档模拟器，独立复核图形化榜单与布局。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：历史 #118 严格专项读回返回 1，#141 实为 TASK-66，不构成本卡通过。现行单人 #207 实测 1000 超出本卡 960 专项目标，#159 曾 992。另一档与完整专项证据也未达。 解除条件为平台和交付验证方以同包回读确认专项阈值及双档证据。
<!-- SECTION:NOTES:END -->
