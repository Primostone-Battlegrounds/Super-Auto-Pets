---
id: TASK-60
title: Platform · 恢复 920 控件与 4 MiB 专项预算
status: To Do
assignee: []
created_date: '2026-12-04 03:09'
labels:
  - engineering
  - platform
dependencies: []
ordinal: 51000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

并行 PR #117 把构建门槛调到 960 控件和 5 MiB，实际单人 / 好友档 942 / 944 控件，超过专项 920 红线。以保留已批准的榜单功能、布局和输入行为为前提，独立评估结构复用。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 在两档同 GUID 隔离候选中实测 ≤920 控件、单容器 ≤48、单 Lua ≤320 KB、总 Lua ≤800 KB、GIL ≤4 MiB。
- [ ] #2 通过双 Lua 回归、原生读回和两档模拟器，独立复核图形化榜单与布局。
<!-- AC:END -->
