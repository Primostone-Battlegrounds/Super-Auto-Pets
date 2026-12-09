---
id: TASK-52
title: Turtle Pack · 成品化突破与封版前精品精修
status: In Progress
assignee: []
created_date: '2026-12-03'
updated_date: '2026-12-09 05:40'
labels:
  - polish
  - ui-ux
  - audio
  - vfx
  - delivery
  - delivery-verify
  - epic-visual-quality
milestone: m-5
dependencies:
  - TASK-51
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/114'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/159'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/162'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/212'
ordinal: 43000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

围绕封版前精品化与全屏视觉/交互一致性，完成四条协同工作流集成与真模拟器复验：
1. **WS1 视觉统一、文案清扫与新手体验（G1/G2/G3）**：经真实 Beyond Simulator 双候选对比锁定 **Candidate A（柔和绘本牧场风 60-30-10 + 6px 立体按键 + 竞技场/八人平级双卡）**，覆盖主菜单、商店、战斗、结算、图鉴与全部弹窗；统一全局攻命/金币/胜场语义；实现在途对局主次层级、严格上下文显隐冻结/出售、近物动态技能提示（含渡渡鸟/螃蟹/公鸡/豹子动态预览与触发上限提示）、合法拖拽落位高亮、120ms 按键弹感，以及非阻塞首轮 3 步交互引导与设置内「护眼弱闪」开关；建立 `DESIGN.md` 三层视觉 SSOT 文档。
2. **WS2 战斗演出与可读性**：完善因果语义光效、区分普通/重击星芒、完整离场幽灵动效与 `reduce_flash` 护眼弱闪衰减。
3. **WS3 音频 SSOT 与 2 声道自然尾音仲裁**：统一 `autopets.audio_catalog` 温暖低毛刺音库与双声道防打断仲裁。
4. **WS4 千星原生平台闭环**：落地分层早退判定与坦诚提示、Lv.4 成就事件与多轨 BGM（3x 稳定保护），同步最新 MCP 基线（`67772f2d`）。

[设计总纲](../../DESIGN.md) · [美术圣经](../../docs/design/ART_BIBLE.md) · [v4 视觉方向](../../docs/design/v4-visual-direction.md)
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#114 e220f07 集成视觉、弱闪、真实退场/成就、多轨音频；原生双档与模拟器通过，PC/手机听感、适用时原生成就官方接线尚缺。#162/#212 为后续单人表现证据。
<!-- SECTION:NOTES:END -->
