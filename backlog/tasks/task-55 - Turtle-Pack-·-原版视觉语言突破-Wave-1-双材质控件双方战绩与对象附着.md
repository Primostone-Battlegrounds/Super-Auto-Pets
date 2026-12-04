---
id: TASK-55
title: Turtle Pack · 原版视觉语言突破 Wave 1（双材质图形控件、双方战斗 HUD 与对象附着）
status: In Progress
assignee: []
created_date: '2026-12-03'
updated_date: '2026-12-04 03:05'
labels:
  - ui-ux
  - polish
  - wave1
  - battle
  - shop
dependencies:
  - TASK-54
ordinal: 46000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

REASONS Canvas · 原版视觉语言与产品质感突破专项 **Wave 1**：
1. **W1.1 图形化按钮与双材质体系**：战斗播控（上步/暂停/下步/倍速/跳过）与顶栏辅助入口（图鉴/设置/大厅/八人实时状态）升级为半透明深色浮动底板 + 浅色原生官方功能图标；实体主操作按钮统一清晰立体轮廓与按压反馈；普通返回大厅取消危险红色。
2. **W1.2 三模式真实双方战斗 HUD**：在 `turtle_client_state.lua` / `turtle_battle_controller.lua` 冻结不可变战前/战后 `hud_snapshot`，杜绝战中提前剧透扣命及回放串台；按 `arena` / `solo_room` / `friend_duel` 各自契约在底部两侧镜像展示沙漏/奖杯/爱心与队名，绝不伪造数据。
3. **W1.3 对象附着宠物状态与轻量战斗反馈**：等级紧凑居上、攻血居下、食品增益改为单控件官方图标附着于动物肩侧（移除绿色文本标签）；移除非必要白色名称条；普通冲锋交由动作/碰撞/飘字表达，精简播报框仅承载关键技能与状态节点。
4. **W1.4 去卡片化商店与近物紧凑浮层**：移除商品厚重卡片底板与食物绿色文案条，以地面石台站位表达商品；详情浮层以选中对象为锚点就近动态定位、智能避边、消除大面积无效留白，保留动态数值预览与完整交互。

[设计总纲](../../DESIGN.md) · [v3.0.0 交互契约](../../docs/design/revisions/v3.0.0/INTERACTIONS.md)
<!-- SECTION:DESCRIPTION:END -->
