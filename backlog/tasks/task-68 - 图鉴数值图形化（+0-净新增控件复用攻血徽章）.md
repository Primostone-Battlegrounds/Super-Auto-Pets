---
id: TASK-68
title: 图鉴数值图形化（+0 净新增控件复用攻血徽章）
status: Done
assignee: []
created_date: '2026-12-04'
updated_date: '2026-12-04 18:12'
labels:
  - ux
  - ui
  - petpedia
  - p1
dependencies:
  - TASK-66
ordinal: 52000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

SPDD · REASONS Canvas Lite（PR-1：动物图鉴数值图形化收尾）：
- **R**：保留“左六宫格 + 右详情”布局，使所有具备基础攻血属性的列表项与右侧详情统一采用全局拳头（`110018`）与爱心（`103102`）徽章；无基础攻血属性的食物与装备不显示虚假数值；技能正文保持自然语言，分页/筛选/入口与交互不变。
- **E**：图鉴仅消费 `turtle_petpedia` 结构化属性与 `IMG` / `ICON_ID` 统一图标资产。
- **A**：`+0` 净新增控件复用严格互斥页面节点（`OfferFront/Offer1..5` + `OfferFront/Reward1` 承接 6 张列表卡，`TeamFront/Team1` 承接右侧详情），严禁借用 `ShopFront/Tooltip/Preview*`；禁用复用的 `Hit` 热区避免抢占 `CardHit1..6`，切回商店/大厅/战斗时完整复位位置、热区与子控件可见性。
- **S**：改动限定于图鉴布局默认文案、图鉴与商店渲染复位、Living Spec 规范沉淀及对应回归测试。
- **O**：实现 → 回归五分类/分页及大厅/商店/战斗切页恢复 → 双分辨率截图与预算账本 → 独立只读复审后合入 `develop`。
- **N**：统一拳头 `110018` + 爱心 `103102`、“攻前血后”、增量写回 `docs/specs/visual-fidelity-and-ux.md`。
- **S**：严守单组控件 `<= 996`（`+0` 净增）、单容器 `<= 48`、单 Lua `<= 320,000 B`、总 Lua `<= 800,000 B`、GIL `<= 5 MiB` 及好友模式静态检查不破损。
<!-- SECTION:DESCRIPTION:END -->
