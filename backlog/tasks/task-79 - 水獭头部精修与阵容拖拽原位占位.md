---
id: TASK-79
title: 水獭头部精修与阵容拖拽原位占位
status: In Progress
assignee: []
created_date: '2026-12-08 09:40'
updated_date: '2026-12-09 05:40'
labels:
  - art
  - turtle
  - qa
  - delivery-verify
  - epic-visual-quality
milestone: m-5
dependencies:
  - TASK-67
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/205'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/207'
type: bug
ordinal: 62000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.1.0

REASONS Canvas · Lite

- **R** 圆顺水獭的头顶和耳根。阵容动物正式拖起后，原槽仅显示空底座。商店动物继续显示剪影、星级骰子和攻血。
- **E** 水獭以生产 Lua 为准。拖拽来源沿用当前会话，阵容、库存及结算沿用真实业务状态。
- **A** 对照 TASK-67 及双向渲染，在头部做局部图元校准。按拖拽来源控制原位显隐，结束时从实际槽位恢复。
- **S** 沿用现有肖像池、阵容与商店渲染、原生 GIL 验证及模拟器取证。
- **O** 以 `6eb7988` 为基线，分两次提交。完成同候选实绘和独立复审后合入，按正式单人配置构建。
- **N** 视觉资料按候选日期和版本归档至 Google Drive，并在 PR 引用。官方客户端验收由 Owner 完成。
- **S** 水獭最多 44 层，其余动物定义逐字节校验，原生控件净增 0。阵容、商店及战斗规则保持现行契约。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 同尺寸、同背景、双朝向及放大实绘证明水獭轮廓与耳根过渡达到要求。
- [x] #2 实际拖拽证明阵容空底座、跟手肖像、目标高亮、取消恢复、交易结果及商店原位显示符合要求。
- [x] #3 双 Lua 回归、原生包回读、预算和其他动物逐字节验证通过。
- [x] #4 独立复审、归档及合并完成，正式单人候选可下载。
- [ ] #5 Owner 在官方客户端完成同包复验。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#205 b111f786 开发完拖拽并归档工程包，Owner 打回其水獭。#207 2610b52 修订头冠、耳根与五官，同 GIL 独审双画幅实绘和真实拖拽、两版 Lua/64 种子、原生预算和他宠逐字节、正式包下载回读通过。最终 buildId 2610b52a93d8-c28f3b4e39bc6ecdbc864936050cb4eb，GIL SHA-256 974e96fdb7b55aefa7912d6e081843b9f830e09c4981bee4f75e914ff623fa45；官方 Owner 同包复验 AC5 保持未勾。
<!-- SECTION:NOTES:END -->

## 水獭头部返工

Owner 对 #205 的实机美术验收打回。以 `d6b4a2fb` 的 44 层生产肖像为基线，按 Owner 图 2 重做连续冠线、前后耳遮挡、眼鼻比例、面颊和微笑。V7 原稿、锚点、拟合及清单随生产 Lua 同步。锁定尾巴、身体、足、手臂和贝壳，阵容拖拽继续沿用 #205。

以候选 GIL 的商店、编队、战斗双向、图鉴及详情实绘作独立评审。合入后的正式单人包及证据以本次返工 PR 和 Game delivery 为索引。最终美术验收由 Owner 在官方客户端完成。
