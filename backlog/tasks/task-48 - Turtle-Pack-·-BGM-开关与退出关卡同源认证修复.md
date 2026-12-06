---
id: TASK-48
title: Turtle Pack · BGM 开关与退出关卡同源认证修复
status: In Progress
assignee: []
created_date: '2026-12-01 16:59'
labels: []
dependencies: []
ordinal: 39000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

为 `AP_AudioBgm` 与 `AP_StageExit` 补齐单人直玩双关卡源（`signalSourceEntity == stage && eventSourceEntity == stage && present == 1 && platform.playerCount == 1 && GameplayMode.Play`）同源认证解析，并收紧多人或多人加载中场景下的 `AP_StageExit` 权限隔离与离线回归验证。
<!-- SECTION:DESCRIPTION:END -->
