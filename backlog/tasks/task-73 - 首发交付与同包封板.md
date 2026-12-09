---
id: TASK-73
title: 首发交付与同包封板
status: In Progress
assignee: []
created_date: '2026-12-06'
updated_date: '2026-12-09 05:40'
labels:
  - delivery
  - delivery-verify
  - epic-release
milestone: m-5
dependencies: []
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/155'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/156'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/159'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/213'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/212'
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

Stage2 终审采用单人原生单根路线。历史官服日志反复观察到第二组不可用，底层原因待独立证据；隔离探针和正式 `--solo` 候选分别留档。正式首发继续等待同包设备验证和 Owner 放行。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 严格 Host 与 GIL 同源，单人唯一原生根且不超过 996 控件。缺失查询返回空值，正常玩家流程零辅助挂载、零跨根调用。
- [x] #2 双 Lua 下两种正式模式有实际绘制、有效父链、可命中和唯一业务结果的全流程证据。
- [x] #3 首战命名软锁及相关 12 类故障留永久回归，旧生产代码有针对性红灯，修复后正常及注入场景通过。
- [x] #4 独立工作树分别破坏必需控件、输入绑定和共享页面复位，正常功能断言准确复红。交付门禁拒绝错身份、人工挂载或缺失及失败的业务观察。
- [ ] #5 Owner 使用同一 `--solo` GIL 完成 PC 和手机官方验证，核对图鉴、设置、两模式首战命名取消和确认、竞技场战斗结算、1+7 终局榜和回大厅重开，以同包启动日志与画面归档。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#156 dae147f 和 #159 395a731 覆盖两版双模式实际流程、FI-01–12、原始故障复红、独立变异及交付负控。#159 旧候选原生单根 992/996，支持 AC1 历史证据；当前包 #207 是 1000，仍符合现有正式门禁但未满足原任务格 996，原卡 AC1 待同包核对且不改门禁。#213 将当前官方验收对齐七现行观察；原卡命名取消留待确认与对照。AC5 官方同包、原始日志和 Owner GO 未完成。

补证：#212 的精确合入树 a1622a4e 晚于 #207，单人本地同包复审与回读证明唯一根 992/996、最大直属 45/48，并通过双模式模拟器。历史 #207 的 1000 不再作为最新源码证据。托管 run 48095184589 的工件身份与本地复审包分开记录；官方 AC5 仍未验。
<!-- SECTION:NOTES:END -->
