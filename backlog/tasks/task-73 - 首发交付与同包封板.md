---
id: TASK-73
title: 首发交付与同包封板
status: In Progress
assignee: []
created_date: '2026-12-06'
labels:
  - delivery
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.0.0

- R — 有效 Proposed 设计可自动交付，首发单人配置可同包封板。
- E — 产品配置、原始 BUILD 和 GIL 指纹、工程证据、Owner 同包裁决。
- A — 复用现有工作流，构建一次并按原始指纹归档。
- S — 交付脚本验证产物，设备和发布记录单向引用原始构建。
- O — 正负对照、独立评审、合入 develop、全量验证、交付真机清单。
- N — 维持工程、设计和千星版本各自的版本规范。
- S — 保留资源预算、回读与真实设备边界，仅操作隔离存档，公开发布须 Owner 授权。

Project Reliability 工程验收沿用此任务与 `v4.0.0`。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria

<!-- AC:BEGIN -->
- [ ] #1 严格 Host 与 GIL 同源，覆盖缺控件、晚挂载和监听生命周期，缺失查询返回空值。
- [ ] #2 双 Lua 下两种正式模式有实际绘制、有效父链、可命中和唯一业务结果的全流程证据。
- [ ] #3 首战命名软锁及相关 12 类故障留永久回归，旧生产代码有针对性红灯，修复后正常及注入场景通过。
- [ ] #4 高风险保护由独立工作树主动破坏并复红，候选身份正确且语义不足的回执被交付门禁拒绝。
- [ ] #5 Owner 使用同一 `--solo` GIL 完成官方设备验收，并核对开局、跨组图鉴、设置、首战命名取消和确认、结算继续及诊断日志。
<!-- AC:END -->
