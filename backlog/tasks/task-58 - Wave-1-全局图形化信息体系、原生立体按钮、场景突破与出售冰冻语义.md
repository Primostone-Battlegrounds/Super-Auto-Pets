---
id: TASK-58
title: Wave 1：全局图形化信息体系、原生立体按钮、场景突破与出售冰冻语义
status: In Progress
assignee: []
created_date: '2026-12-04'
updated_date: '2026-12-04 09:00'
labels:
  - ui-ux
  - art
  - polish
  - wave1
dependencies:
  - TASK-56
  - TASK-57
ordinal: 49000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v3.0.0

Turtle Pack v4 成品化突破 **Wave 1**：
1. **Lua 入口压缩与单组预算回收**：对 `platform/turtle_ui.lua` 应用 `stripLuaCommentsAndIndent` 释放 ~10 KB 脚本体积余量；将 `WIDGET_BUDGET_CAP` 从 `960` 提升至 `996`（严守官方单组 1,000 控件上限与 48 直接子控件上限），执行 6 项零损控件回收（`-22` 控件），预留 `Overlays/ScrimHit`。
2. **R1 全局图形化信息体系与 44 层实体预览**：统一攻击拳头 (`110018`)、描边卡通红心 (`103102`) / 可着色灰心 (`100186`)、金币 (`105077`)、星标 (`100188`)、冰块 (`105020`) 与雪花 (`105274`/`102004`)；消除 `normalize_stat_text` 重复并清理 `Tier 1` 与重复触发前缀；在 `turtle_petpedia.lua` 为全部 106 项构建结构化 `tip.preview`（7 召唤宠精确等级/实时公式、3 衍生食物宠、4 装备宠、9 装备食物、动态鹦鹉/装备宠与图鉴关联），在 `ShopFront/Tooltip` 新增专用 44 层 `PreviewPortrait`（独立于 13 槽 `PortraitPool`，满编 13/13 商店零截断零丢图），并由动物图鉴零额外控件复用。
3. **R2 商业级原生单贴图 3D 立体按钮**：以千星原生 3-slice / 9-slice 立体按钮素材替代双板 `Lip + Bg` 与扁平色块，统一主绿/金琥珀/青蓝/冰蓝/深红/暖象牙色阶与明确禁用态，并将 `ShopFront/ToastBar` 升级为暖羊皮纸圆角胶囊；补齐轻量化按压缩放反馈并修复 `turtle_ui.lua` 全局 `press` 泄漏。
4. **R3 草坪大厅与商店场景突破**：引入天空渐变 (`106096`)、蓬松云朵 (`105101`)、柔和远山 (`105137`)、草地—沙地锯齿草边 (`ShopGrassFringeL/R`)、原木操作底座 (`107089`)、双侧前景野花 (`105174`/`105175`)、战斗右半天空渐变与柔化中缝 (`106091`) 及稳重落地石台。
5. **R4 出售与冰冻语义保真**：选中己方队伍宠物时隐藏 `Tooltip` 右上角重复出售金币图标/数值，以底部统一上下文按钮 `BtnCtxAction`（出售/冻结/解冻）作为唯一显式操作入口；冻结商店宠物与食物以 3D 半透明冰块 (`105020`) 包裹，与战斗敌方装备图标复用完全对称隔离。

[设计总纲](../../DESIGN.md) · [v3.0.0 验收契约](../../docs/design/revisions/v3.0.0/ACCEPTANCE.md)
<!-- SECTION:DESCRIPTION:END -->
