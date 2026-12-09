---
id: TASK-51
title: Turtle Pack · 联机生命周期与完整 GIL 交付
status: In Progress
assignee: []
created_date: '2026-12-02'
updated_date: '2026-12-09 05:40'
labels: []
dependencies:
  - TASK-46
  - TASK-47
  - TASK-48
  - TASK-49
  - TASK-50
ordinal: 42000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

完成八人房与好友 1v1 的授权开局、回大厅继续、取消和放弃、断线回收及重新开局。在交付工作流中构建并回读同一份完整 Turtle GIL，为客户端和服务端注入同一个运行构建标识。使用隔离原生回归和模拟器分别核对可复验行为及工件，另行记录官方运行负载及验收结论。

[原始 SPDD 请求](../../docs/specs/platform/requests/online-match-lifecycle-2026-12-02.md) · [联机生命周期规格](../../docs/specs/platform/turtle-match-lifecycle.md)
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 范围对账：#80 e5adccd 旧三模式生命周期/整包与离线证据已合，官方当时 NO-GO；#159 建立正式单人单根产物并提供同包闭环，仍待 TASK-73 官方验证。 TASK-52 依赖本卡，且需保全返回大厅继续/取消/放弃/重开、正式 GIL 身份共用要求。先退出本版统计，暂缓归档。若迁移，保留历史依赖链或明示可审计替代证据，不能删共享功能。
<!-- SECTION:NOTES:END -->
