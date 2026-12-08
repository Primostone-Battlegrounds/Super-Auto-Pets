---
id: TASK-79
title: 水獭头部精修与阵容拖拽原位占位
status: In Progress
assignee: []
created_date: '2026-12-08 09:40'
labels:
  - art
  - turtle
  - qa
dependencies:
  - TASK-67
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
- [ ] #1 同尺寸、同背景、双朝向及放大实绘证明水獭轮廓与耳根过渡达到要求。
- [ ] #2 实际拖拽证明阵容空底座、跟手肖像、目标高亮、取消恢复、交易结果及商店原位显示符合要求。
- [ ] #3 双 Lua 回归、原生包回读、预算和其他动物逐字节验证通过。
- [ ] #4 独立复审、归档及合并完成，正式单人候选可下载。
- [ ] #5 Owner 在官方客户端完成同包复验。
<!-- AC:END -->
