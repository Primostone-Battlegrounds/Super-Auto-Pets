---
id: TASK-65
title: Wave 2：原版食物投喂瞄准、战斗去日志与 1x 速度校准及遮罩对齐
status: In Progress
assignee: []
created_date: '2026-12-04'
updated_date: '2026-12-04 11:05'
labels:
  - ui-ux
  - battle
  - polish
  - wave2
dependencies:
  - TASK-64
ordinal: 50000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

Turtle Pack v4 成品化突破 **Wave 2**（零新增控件 `+0`，严守 `<= 996` 单组控件与 `<= 800 KB` Lua 预算）：
1. **R5 原版风格食物投喂瞄准（零新增控件复用空闲 `BattleFront` 图像池）**：
   - 复用 `BattleFront` 15 个非 9-slice 图像节点（5 个 `IMG.reticle = 100203` 圆形十字准星 + 10 个 `IMG.circle = 100002` 抛物线圆点，严禁对 `100002..100006` 写 `.imageType`），新增 `set_battle_front_mode(stage, "shop_aim" | "battle" | "off")`，按脏标记零逐帧开销恢复战斗全部 15 个图标与交互热区。
   - 选中可负担的单体指向食物时，在所有合法己方宠物中心显示白色圆形十字准星；拖曳中食物立绘稳稳留在石台上不随手指漂移，绘制从食物石台到光标的 10 颗白色圆点二次贝塞尔抛物线；悬停在合法目标宠物上时，弧线终点锚定到目标宠物中心，全部 10 颗圆点与目标准星同步转为实心深黑 (`#1E1814`) 并略微放大锁定。
   - 随机/全队自动食物（沙拉/寿司/披萨/罐头）绝不显示单体准星或单体瞄准弧，修复 `Food2` 垂直上拖进入 `board` 的死区，并修复商店拖拽起手 `6px` 纵跳。
2. **R6 战斗去日志与纯图形演出**：
   - 清理 `format_event_banner` 中机械战报文本（属性强化、发动技能、装备效果触发、战斗结束横幅等），交由前冲碰撞、爆裂星芒、浮动数值与视觉结算承接；仅保留新手引导提示与必要系统提示。
   - 扩展 `ensure_shake_overscan` 覆盖 `SceneBg/HillFarL`（`+36px` 宽），杜绝强震屏边缘漏缝。
3. **R7 战斗 1x 正常速度校准**：
   - 对照 Steam/WebGL 原版 1x 节拍校准 `src/autopets/juice.lua` `PACES.comfortable`（攻击 `600 -> 780ms`、退场/召唤/增益/狙击/装备/技能/移位同步校准，裁剪多余收尾等待 `tailMs 560 -> 420ms`，保持 `emptyTailMs = 180ms`），保持单次 `dt * speed` 乘法、实时音效冷却与确定性战果。
4. **R8 半透明遮罩与 ScrimHit 对齐**：
   - 对齐全场景遮罩语义：结算、图鉴、设置、确认弹窗、玩法指引、榜单启用深色半透明遮罩；`TeamNamePicker` 隐藏 `Overlays/Scrim` 直接浮于草坪实景之上；在结算/图鉴之上打开 `Overlays` 时自动隐藏 `Stage/ModalScrim` 杜绝双重叠加。
   - 接通 `Overlays/ScrimHit` 拦截底层点击：点击设置/玩法指引/榜单外侧遮罩优雅关闭并恢复商店交互；确认弹窗/退出弹窗/起名器消费点击不误关；确保每次弹窗切换完整重置 `SettingsBody`/`BtnClose`/`BtnConfirm`/`ModalPaper` 几何状态。

[设计总纲](../../DESIGN.md) · [v3.0.0 验收契约](../../docs/design/revisions/v3.0.0/ACCEPTANCE.md)
<!-- SECTION:DESCRIPTION:END -->
