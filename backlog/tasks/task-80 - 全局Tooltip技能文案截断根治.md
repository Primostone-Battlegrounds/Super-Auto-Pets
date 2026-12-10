---
id: TASK-80
title: 全局Tooltip技能文案截断根治
status: In Progress
assignee: []
created_date: '2026-12-10 04:50'
updated_date: '2026-12-10 05:00'
labels:
  - ui
  - turtle
  - qa
  - epic-visual-quality
milestone: m-5
dependencies:
  - TASK-76
references: []
type: bug
ordinal: 63000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.1.0

REASONS Canvas · Standard

- **R** 根治全局共享 Tooltip（`Body` 与 `PreviewDesc`）在官服 Unity 文本组件下的截断与空间浪费问题，覆盖商店宠物/食物/奖励、己方队伍、选中/拖拽停靠、战斗检视/施法卡与图鉴关联预览，同时保证极端高卡片绝不越界或遮挡 Coach Toast。
- **E** 以实机证据与全量 106 项龟包目录（含等级、装备、实时预计、剩余触发与鹦鹉复制组合）为真源，不改冻结设计，不增原生控件。
- **A** 在共享 [`platform/turtle_ui_shop_tooltip.lua`](../../platform/turtle_ui_shop_tooltip.lua) 实装确定性 CJK 安全换行（保守字宽与行高安全余量、数字/数值原子不拆、中文避头尾标点）、按需变更缓存与极端高卡片右侧安全停靠钳制；由 [`platform/turtle_ui_shop.lua`](../../platform/turtle_ui_shop.lua) 与 [`platform/turtle_ui_overlays.lua`](../../platform/turtle_ui_overlays.lua) 统一消费。
- **S** 沿用单人双模式原生构建、`check-turtle.sh`、全量 `--tooltip-corpus`、Beyond Simulator 文本度量与 `check-quality.mjs` 门禁。
- **O** 从 `origin/develop` 切 `fix/tooltip-text-truncation` 短分支完成施工、全量回归、原生 GIL 复验、独立评审后合入。
- **N** 模拟器对比取证归档至 Google Drive，官方客户端最终验收由 Owner 确认。
- **S** 原生控件净增 `<= 0`（`<= 996`、单容器 `<= 48`），常规卡片保持 `300px` 固定宽不横向跳动，禁止每帧重复测量或刷新。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 共享确定性 CJK 安全换行覆盖 `Body`（`<= 15.8` 全角列、`23px/行 + 10px`）与 `PreviewDesc`（`<= 12.5` 全角列、`21px/行 + 10px`），蜗牛及全量 106 项无空格二次折行与截断。
- [ ] #2 极端高组合卡片（如公鸡/公牛/苍蝇/奶牛 + 蘑菇 + 实时预计/触发上限）在 `1280×720` 下全部合法安放，零 `no room`、零屏外溢出、零遮挡 Coach Toast。
- [ ] #3 按需变更缓存生效，静止或同态拖拽期间零重复测量与 UI 刷新；单人图鉴关联预览对 3–4 行长文案无裁切。
- [ ] #4 `check-turtle.sh`、`--tooltip-corpus`、`check-quality.mjs`、原生 GIL 回读与 Beyond Simulator 验证全部通过，零净新增控件。
- [ ] #5 Owner 在官方客户端完成同包复验。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-10 Step 2 锁定方案 A：在 `platform/turtle_ui_shop_tooltip.lua` 实现共享确定性 CJK 换行、保守字宽/行高安全余量、按需渲染缓存与极端高卡片侧边安全停靠，接入商店、战斗与图鉴预览，零新增原生控件。
<!-- SECTION:NOTES:END -->
