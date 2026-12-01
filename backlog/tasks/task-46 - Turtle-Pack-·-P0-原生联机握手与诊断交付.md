---
id: TASK-46
title: Turtle Pack · P0 原生联机握手与诊断交付
status: In Progress
assignee:
  - '@codex-native'
created_date: '2026-12-01 00:17'
labels: []
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/66'
priority: high
type: bug
ordinal: 37000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

官方大厅查询停在重试同步。需要用同一候选追溯 Lua 发送、服务端认证与回包、客户端接收，在不改变玩法与玩家身份边界的前提下交付隔离候选。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 真实大厅服务端源码与客户端 Lua 通路覆盖握手、身份拒绝、无效参数、超时与过期回执、双人与八席补位。
- [ ] #2 候选 GIL 回读验证多人配置、图、信号、变量和五段诊断。
- [ ] #3 独立评审和 Project checks 验证同一提交并上传 GIL，官方运行状态单独标注。
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
A 对照固定工具与实测样例。B 修复原生链路、诊断和打包。C 执行真实大厅图源并补齐工件上传。合并专项后冻结候选、独立评审、运行 Project checks 与回下载核验。
<!-- SECTION:PLAN:END -->
