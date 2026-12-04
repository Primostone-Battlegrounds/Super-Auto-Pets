---
id: TASK-58
title: Platform · 好友桥与客户端生命周期所有权
status: To Do
assignee: []
created_date: '2026-12-04 03:04'
labels:
  - engineering
  - platform
dependencies:
  - TASK-57
ordinal: 49000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

梳理 turtle_online_bridge、turtle_client_state 与 turtle_session_adapter 的权威切换、迟到回执、重连和诊断回退。冻结基线记录现有 session → adapter 延迟依赖。显示用固定 HUD 快照由 TASK-55 承接。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 以运行时证据界定生命周期所有权，并覆盖单人隔离、好友加载、代际回执和超时。
- [ ] #2 确认原生入口注入与兼容回退的调用闭包，再决定收敛路径。
<!-- AC:END -->
