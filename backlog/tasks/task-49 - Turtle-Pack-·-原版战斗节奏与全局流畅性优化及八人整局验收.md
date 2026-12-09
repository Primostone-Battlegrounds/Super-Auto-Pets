---
id: TASK-49
title: Turtle Pack · 原版战斗节奏与全局流畅性优化及八人整局验收
status: In Progress
assignee: []
created_date: '2026-12-01 17:07'
updated_date: '2026-12-09 05:43'
labels:
  - delivery-verify
  - epic-core-play
milestone: m-5
dependencies:
  - TASK-48
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/78'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/184'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/195'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/199'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/204'
ordinal: 40000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

对照 Steam 原版《Super Auto Pets》的战斗节奏，优化本地 1+7 AI 八席与单人竞技场的共用战斗表现。
- 实际经营、配对和固定当轮种子后立即开战，保留轮空、淘汰与最终名次。回放不得改变规则、随机性、经济或结算。
- 商店开店、AI 准备、战斗开场跳过与碰撞采用平台预算内的安全批量步进，独立工作帧号与游戏时间各自推进。
- 保留慢速、跳过、重播、淘汰后查看最终榜，以及单人返回大厅继续、正常退出与重开。下一轮不得截断当前动画、技能表现、胜负反馈或结算。
- 用同一单人候选核对真实播控、原作节奏差异、官方 PC 和手机。
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#78 185726e 的在线服务端轨迹属于历史。仍适用本地 1+7 和共用战斗的即时开战、配对/种子、慢速/跳过/重播、轮空/淘汰及完整整局。#184 实跑自然冠军/轮空/回流，#195/#199/#204 实现回放和真实播控补证。最后同包双端与原作节奏对照未证实。

历史多人房调度验收保留（#78）。同步、提前继续、真人优先调度与实时掉线恢复退出当前和下一版本范围。原记录：

Design-Version: v2.0.0

对照 Steam 原版《Super Auto Pets》节奏，优化八人房服务端调度与客户端演出解耦：
- 单真人模式消除无意义的 5s 开房等待与 10s 结算硬等；多人模式保留同步与提前继续（`action=2`）。
- 商店开店、AI 机器人准备、战斗开场跳过与碰撞步进采用平台预算内安全批量步进，解耦独立单调递增战斗工作帧号 `workSeq` 与游戏时间。
- 进入战斗前先固定当轮配对与各组随机种子，再按真人对局优先调度，不改变战斗规则、随机性与席位公平性。
- 改造客户端切页与结算快照状态机，避免下一轮快照截断当前战斗动画、技能表现、胜负反馈或结算，兼顾慢速播放、跳过、重播、淘汰观战与断线恢复。
<!-- SECTION:NOTES:END -->
