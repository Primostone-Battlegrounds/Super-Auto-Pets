---
id: TASK-34
title: 交付本地 1+7 AI 八席淘汰赛
status: In Progress
assignee:
  - '@p02'
created_date: '2026-11-23 08:53'
updated_date: '2026-12-09 05:40'
labels:
  - v0.6.0
  - epic-core-play
  - delivery-verify
milestone: m-5
dependencies:
  - TASK-28
references:
  - docs/PRODUCT.md
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/113'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/184'
documentation:
  - platform/M3-host.md
priority: high
type: feature
ordinal: 28000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

按产品单人首发范围交付本地 solo_room。复用 TASK-28 商店与战斗契约和完整 106 项 Turtle 目录，验证 7 名 AI 真实经营、八席赛程、即时战斗、淘汰榜、退出与异常恢复。正式同包设备验收与 TASK-73 联动。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 七名本地 AI 真实经营，双 Lua 源码回归覆盖 1+7 八席、零倒计时开战、完整淘汰排名、十次连续重开、两种单人模式共享 106 项且受注入联机事件时保持隔离。
- [ ] #2 隔离 v0.6.0 正式单人候选，用同一 GIL 验证开局、AI 入席、结算、退出重开及可离线复现的异常恢复，记录源码与 GIL 身份。
- [ ] #3 按 TASK-73 用同一 --solo GIL 回收官方 PC/手机八席终局榜、退出与重开证据。
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. 核对本地八席的商店经营、配对和结算，用双 Lua 复验立即开战、零入房依赖、冠军与淘汰。
2. 用隔离正式 GIL 核对开局、退出重开和可离线复现的异常恢复。
3. 由 TASK-73 同一 --solo GIL 回收 PC 与手机官方终局榜及退出重开证据。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
纯 Lua 领域层已覆盖 1 至 8 名真人及空余房位机器人补位。tests/room.lua 验证空阵经营、机器人实际交战、准备超时、奇数轮空、同轮淘汰、退出、序号拒绝、共享回放与全局名次。千星原生完整对局和官方房间匹配均待验。

离线八席宿主验证连接请求路由、商店定向回执、同身份恢复、主动退出及并发到期；真实千星连接事件和恢复语义仍待验。

六阶共享目录经已认证的 Lua 宿主完成 256 场，覆盖 1–8 真人席且全部由最后存活者取胜。两版 Lua 的完整报告 SHA-256 cf2d178dcb01f6b5aa4341a45cdbb1c14a985d5ec182571b49c6e173047763da。源码压力、CPU/内存与宿主定向帧见 docs/design/ROOM-LOAD.md，千星实际玩法及匹配待继续验收。

三阶兼容原生八席候选完成独立经营、机器人补位、准备、配对、战斗回放、淘汰与最终名次。隔离 GIL 读回 1–8 人，通过全部真人数量的源码图整赛及双画布客户端验证，含单人加七机器人、超时、退出、轮空与重复请求。官方平台匹配、设备、事件来源和实际性能仍待验，六阶原生接入继续跟踪。

六阶首发池已接通完整八席原生关卡；全部真人数量可打到唯一冠军，正式六阶技能与共享 Lua 的完整原生回执核对。淘汰后界面明确显示已淘汰。官方匹配、身份、重连和负载证据待写。

历史工作以双人同步探针验证共享契约。现行八席实现已经使用已完成的 TASK-28，独立的 1v1 产品验收不再是此任务前置。

原生图在同一已入席玩家请求同步时按权限补发当轮已自然结算的回放。只回放锁定阵容、原种子和原结果，交易和准备序号不变。节点图测试覆盖回执丢失、相同实体、替换实体、请求重试和下一轮边界。

2026-12-09 对账：#113 已合入本地 1+7，#184 核验自然冠军/轮空与结算回流；fcfa9f0 双 Lua 运行 tests/turtle/test_solo_room_perf.lua、test_solo_isolation.lua、test_round_entry.lua、test_compendium.lua 通过。保留旧 M3 的实时联机历史验收：原 #1「覆盖 1 至 8 名真人的入场、奇数存活、机器人对战、退出、淘汰和最终名次。」当时已勾（离线），原 #2「用官方环境记录匹配等待和实际开局。」始终待验，随实时公共匹配退出。原 #3「隔离 v0.6.0 候选验证开局、补位、结算、退出和可离线复现的异常恢复。」继续纳入当前本地范围，保持未勾。当前精确正式 GIL 与 PC/手机官方端同包证据仍待补。
<!-- SECTION:NOTES:END -->
