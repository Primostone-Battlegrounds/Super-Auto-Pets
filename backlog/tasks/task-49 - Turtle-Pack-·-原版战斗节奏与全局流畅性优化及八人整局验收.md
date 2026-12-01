---
id: TASK-49
title: Turtle Pack · 原版战斗节奏与全局流畅性优化及八人整局验收
status: In Progress
assignee: []
created_date: '2026-12-01 17:07'
labels: []
dependencies: [TASK-48]
ordinal: 40000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

对照 Steam 原版《Super Auto Pets》节奏，优化八人房服务端调度与客户端演出解耦：
- 单真人模式消除无意义的 5s 开房等待与 10s 结算硬等；多人模式保留同步与提前继续（`action=2`）。
- 商店开店、AI 机器人准备、战斗开场跳过与碰撞步进采用平台预算内安全批量步进，解耦独立单调递增战斗工作帧号 `workSeq` 与游戏时间。
- 进入战斗前先固定当轮配对与各组随机种子，再按真人对局优先调度，不改变战斗规则、随机性与席位公平性。
- 改造客户端切页与结算快照状态机，避免下一轮快照截断当前战斗动画、技能表现、胜负反馈或结算，兼顾慢速播放、跳过、重播、淘汰观战与断线恢复。
<!-- SECTION:DESCRIPTION:END -->
