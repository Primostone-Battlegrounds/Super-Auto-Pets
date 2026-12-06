---
id: TASK-54
title: Turtle Pack · 原版视觉语言突破 Wave 0B（v3.0.0 激活、预算门禁与统一结构化排行）
status: Done
assignee: []
created_date: '2026-12-03'
updated_date: '2026-12-04 03:05'
labels:
  - ui-ux
  - polish
  - wave0
  - standings
dependencies:
  - TASK-53
ordinal: 45000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

REASONS Canvas · 原版视觉语言与产品质感突破专项 **Wave 0B**：
1. **W0.3 正式激活 `v3.0.0` 并同步门禁**：基于独立只读评审证据（`docs/evidence/v3-design-review.md`）在 `docs/design/manifest.json` 激活 `v3.0.0`（`v2.0.0 → Superseded`），同步升级 `WIDGET_BUDGET_CAP = 960`、`GIL <= 5 MiB` 工程预算并消除脚本中的硬编码 `920`。
2. **W0.2 清理已确证冗余节点**：裁剪 `Slot12..13` 永不使用的 `21..24` 死图层（全量食物 `<= 20L`、装备 `<= 18L`、离场幽灵 `12L`，零画质损失，回收 8 控件），合并重复弹窗遮罩（回收 1 控件），拆除旧双份纯文本排行榜节点（回收 6 控件）。
3. **W0.4 全局视觉语义与统一结构化 8 行排行**：构建共享互斥 `Stage/StandingsTable`（8 行对齐结构：排名 + 队名 + 心形图标与生命数 + 奖杯图标与胜场数，区分自身高亮/存活/淘汰），实时榜单抽屉与结算榜单复用同一组节点，彻底消除 `X命X胜` 日志式文本；在 Beyond Simulator 实拍实时榜单与结算榜单复验。

[设计总纲](../../DESIGN.md) · [v3.0.0 规范](../../docs/design/revisions/v3.0.0/SPECIFICATION.md)
<!-- SECTION:DESCRIPTION:END -->
