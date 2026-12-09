---
id: TASK-48
title: Turtle Pack · BGM 开关与退出关卡同源认证修复
status: Done
assignee: []
created_date: '2026-12-01 16:59'
updated_date: '2026-12-09 05:40'
labels:
  - epic-core-play
milestone: m-5
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/77'
ordinal: 39000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

为 `AP_AudioBgm` 与 `AP_StageExit` 补齐单人直玩双关卡源（`signalSourceEntity == stage && eventSourceEntity == stage && present == 1 && platform.playerCount == 1 && GameplayMode.Play`）同源认证解析，并收紧多人或多人加载中场景下的 `AP_StageExit` 权限隔离与离线回归验证。
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#77 de3b8d4 已合。修复 BGM 和退出关卡单人来源分支；原生大厅测试 18/18、GIL 回读及设计绑定。需求明确为能力实现与离线回归；当前正式端退出和音频实机按 TASK-73。
<!-- SECTION:NOTES:END -->
