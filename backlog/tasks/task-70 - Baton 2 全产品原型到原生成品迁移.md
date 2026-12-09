---
id: TASK-70
title: Baton 2 全产品原型到原生成品迁移
status: In Progress
assignee: []
created_date: '2026-12-05'
updated_date: '2026-12-09 05:43'
labels:
  - baton2
  - migration
  - ui-ux
  - battle
  - art
  - p0
  - delivery-verify
  - epic-visual-quality
milestone: m-5
dependencies:
  - TASK-69
references:
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/147'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/150'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/159'
ordinal: 54000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v4.0.0

SPDD · REASONS Canvas Full（SAP Baton 2 — 全产品冻结原型到原生 Lua/GIL 成品迁移）：
- **冻结原型**：`FurinyaWorks/SAP-prototype @ 53bdf106a471e174cbdb09182d6d2f2c651b9d41`（Native 约束预览 · Group B · 1x · 1280×720）
- **生产对照基线**：`Primostone-Battlegrounds/Super-Auto-Pets / origin/develop @ 83402347b55d51ebaca644f782b6801e1ad3fd07`（静态计数：`solo=994`、`with-friend=996`、`maxChildren=45`）
- **设计绑定**：[`docs/design/revisions/v4.0.0/SPECIFICATION.md`](../../docs/design/revisions/v4.0.0/SPECIFICATION.md) · [`INTERACTIONS.md`](../../docs/design/revisions/v4.0.0/INTERACTIONS.md) · [`ACCEPTANCE.md`](../../docs/design/revisions/v4.0.0/ACCEPTANCE.md)

### REASONS 七维摘要

- **R（Requirements）**：完成首页、商店、首战命名、战斗、回合结算、整局终局、图鉴、八席排行、设置、返回大厅、继续/弃局、真实退出与新手入口的统一视觉、交互与演出迁移，交付可连续游玩至终局并再开一局的原生 `--solo` 候选 GIL（`friendDuel` 编译开关保留为历史诊断入口）。明确 R2 施工边界：固定右上商店详情卡允许遮挡装饰“战斗”路牌；战斗双方 HUD 固定底部左右两侧且仅显示真实可得字段；总物理控件预算放宽至 `<= 1200`（单原生控件组仍严格 `<= 1000`）；明确五键 `AUTOPLAY` 语义与 Group B 动效时序。
- **E（Entities）**：以生产 106 项正式目录（60 常规宠 + 1 树懒 + 7 召唤物 + 27 食物 + 11 装备）、13 槽共享动物池（`11×44L + 2×20L`）、独立 44 层 `PreviewPortrait`、15 个商店/战斗跨页复用节点及真实业务身份为唯一数据底座，严格区分 `PRODUCT_TARGET` / `UI_MOCK_ONLY` / `PROTOTYPE_ONLY`。
- **A（Approach）**：一套 1280×720 → Stage 中心 `Y↑` 几何定义贯穿静态布局、Lua runtime `COORDS`、热区、拖拽落点、特效锚点与恢复表；优先复用并保持单组合法，仅在计数确超单组 1000 限制时拆第二组并同步更新构建/回读/绑定/模拟器入口；全部规则、经济、AI、音频仲裁与近期修复原样保留。
- **S（Structure）**：在现有 `platform/turtle_theme.mjs`、`platform/turtle_layout.mjs`、`platform/turtle_ui_*.lua`、`platform/turtle_ui.lua`、`platform/turtle_client_state.lua`、`platform/turtle_petpedia.lua`、`platform/turtle_battle_controller.lua`、`src/autopets/juice.lua`、`src/autopets/audio_catalog.lua` 及配套测试与校验脚本上实施，拆除旧视觉节点时同步清理整条引用链。
- **O（Operations）**：按 CP1（基线/画风/统一几何与旧引用清理）→ CP2（商店与全页面旅程、输入与跨页恢复）→ CP3（Group B 演出、五键/底部 HUD、音频与同包终验）连续推进，并执行独立只读复审与问题闭环。
- **N（Norms）**：沿用仓库 REASONS、Backlog、`docs/design/revisions/v4.0.0/`（`Proposed`）与 `manifest.implementation = "v4.0.0"`，构建显式使用 `SAP_DESIGN_VERSION=v4.0.0`；全部静态/动态/回读证据绑定同一份最终候选 GIL SHA-256。
- **S（Safeguards）**：隔离分支与隔离构建目录，`MILIASTRA_ALLOW_LIVE_WRITE=0` 绝不写正式存档；严禁以原型或模拟器冒充官方客户端真机验收；不删正式功能、不削弱 106 项资产质量、不伪造审批或测试结果。

### E1 全产品逐项对照差异表（11 项全覆盖）

| 范围 | 原型目标 | 当前生产实现 | 本轮改动 | 验收证据 |
| --- | --- | --- | --- | --- |
| 1. 全局画风与尺寸 | 明亮蓝天渐变、柔和远山/三层森林、条纹绿草、自然赭黄土路（商店双路/战斗单路）、亮橙按钮 `#FF7C18` + 深棕 `#632708` 无重描边粗体字、奶油面板 `#FFF8E8`、浅色 HUD 胶囊、原生离散 alpha（无 Design 白贴纸描边与大黄横幅） | `turtle_theme.mjs` / `turtle_layout.mjs` / `turtle_ui_common.lua` 沿用 v3.0.0 柔和牧场配色、棕木操作底座 `WoodShelfBg`、战斗右半三生态分屏 `BattleRightBg`、深色半透明顶栏胶囊与偏重中文描边 | 同步迁移静态布局主题与 Lua 运行时配色/字级/边框，拆除 `WoodShelfBg` 与 `BattleRightBg` 并清理全部 `GetChild`/地形轮换/九宫格引用链，建立统一 1280×720 → Stage 中心坐标共享表 | `buildTurtleLayout/countLayoutMetrics` 静态与 GIL 回读预算报告 + 16:9 / 19.5:9 跨页截图对照（绑定最终 GIL SHA-256） |
| 2. 首页与续玩 | 居中明亮标题徽章（无多余“千星奇域”后缀）、纵向“单人竞技场 / 本地八席吃鸡”主入口、图鉴/设置并排、次级退出钮与底部 3 只闲置动物展示（turtle / otter / penguin）；保留续玩与指引 | `turtle_ui_overlays.lua` / `turtle_ui.lua` / `turtle_client_state.lua` 使用 v3 牧场横排主按钮、在途续玩卡片与真实退出确认协议（含成绩资格、去重与重试） | 迁至原型明亮首页版式并去多余后缀；保留在途“继续对局”主入口、“放弃本局”次入口、新开另一模式弃局确认、玩法指引可达入口及真实退出协议（不迁入原型退出 mock）；`--with-friend` 仅为历史好友诊断配置 | 首页常规/在途/弃局确认/退出确认（含失败重试状态）模拟器实拍与端到端输入回归 |
| 3. 商店与输入 | 上排 5 槽（步距 121.6）+ 下排 5 宠（步距 108.8）+ 2 食物 + 奖励位、浅色顶栏 HUD、右上 4 图标（含直达大厅）、唯一固定右上详情卡 `(864,196,400,212)`（可遮挡战斗路牌、hover 不改选中、拖拽即隐）、底中上下文栏（无选中为空草地）、非矩形椭圆选态与 5 准星 + 10 点抛物线投喂 | `turtle_ui_shop.lua` / `turtle_ui.lua` / `shop-input.lua` 采用 v3 近物动态浮动 Tooltip + `sync_front_sign_for_tooltip` 路牌避让、旧坐标槽位/132 宽热区、旧卖出/冻结拖拽落区 `(-332,-314)` 与矩形选框 | 统一迁移 13 槽坐标与不重叠热区（保持 `slot1=前排` 业务身份）、中央卖出/冻结落区、删除路牌避让、落实固定右上详情卡与 `hoveredTarget`/`selection` 分离、保留 44L `PreviewPortrait`、单体/自动食物分类投喂与全部输入保护（touchId/尾随 Click 抑制/消耗清选） | 13 来源详情卡固定几何校验 + 买卖/合并/换位/奖励/刷新/冻结/缺钱满员非法目标回归 + `capture-sim-shop-juice.mjs --gil <GIL>` 动态投喂证据 |
| 4. 命名 | 首战专属 2×3 模态窗（3 前缀 × 3 后缀 = 6 选项 / 9 组合）、实时队名预览、底部“换个组合 / 再想想 / 确认出战” | `turtle_ui_overlays.lua` / `turtle_client_state.lua` / `turtle_team_name.lua` 具备确定性抽取与稳定整数 ID，但复用的 `BtnClose/BtnConfirm` 承担词条且缺取消重开与 9 组合循环切换 | 按原型重排 2×3 网格与三钮，理顺独立按钮绑定；实现“换个组合”仅在当前 9 组合循环不重抽词池、“再想想”返回商店不提交回合/不锁名/不消耗首战命名机会，修复过期触点与重复确认 | 取消命名 → 再出战 → 换组合循环 → 确认出战回归测试 + 命名弹窗截图 |
| 5. 战斗与回放 | 单一连续草原土路 5v5（步距 102.4，接触点 `∓56.32`）、顶部居中 5 键（`80×78` 间距 `36`：`REWIND/PAUSE/AUTOPLAY/SPEED/SKIP`）、右上极简菜单（仅重播+返回大厅且确认自动暂停/取消复原）、底部左右固定双侧真实 HUD、Group B 曲线与 290ms `unified_back` / 420ms 连续击飞 / 220ms 空场尾停 | `turtle_ui_battle.lua` / `turtle_battle_controller.lua` / `src/autopets/juice.lua` 为双生态分屏背景、旧 5 键（`BtnNext` 为单步）、旧六段回弹与 50ms dt 钳位、整 Stage 震屏 | 迁至单土路 5v5 几何并同步 `juice.lua` 坐标倍率/接触点/跳字/击飞；震屏限定战场容器；`BtnNext` 改作 `AUTOPLAY` 并实现明确自动/手动事件边界语义；落地底部左右固定 HUD（独立数字对齐 + `pre/post` 真实快照）；落实全部 Group B 时序与曲线、去 50ms 钳位、倍速单次倍乘 | 真实时间戳 1x/2x/3x + 30/60fps/掉帧回放断言 + 普通/重击/开场技能/远程护盾/召唤补位/同归于尽动态证据 + 顶部五键与底部 HUD 截图 |
| 6. 图鉴 | Steam 式 1–6 阶骰子行标 + 横向紧凑 `56×56` 图标带 + 右侧固定详情区，覆盖 5 分类与全部 106 项 | `turtle_petpedia.lua` / `turtle_ui_overlays.lua` 当前为左 6 张大卡分页 + 右详情，复用 `Offer1..5/Reward1` 与 `Team1` 攻血徽章及 `ShopFront/Tooltip` 预览 | 迁为 1–6 阶骰子行标与紧凑图标区 + 右侧固定详情，接入全部 106 项真实目录（60 宠 + 1 树懒 + 7 召唤 + 27 食物 + 11 装备），`tier=0` 设独立非阶位分组不丢失；保留 Lv1/2/3 技能与 44L 预览池，以有限可视槽/行内分页承载并在回商店时完整重置 Tooltip/预览池 | 106 项全可达与 `tier=0` 归属回归 + 图鉴 6 分类截图 + 图鉴 ↔ 商店往返复位验证 |
| 7. 八席排行 | 8 行单列结构化排行，突出玩家“我方”高亮、存活数、皇冠排名、爱心生命、奖杯胜场与淘汰灰显样式 | `turtle_ui_overlays.lua` / `turtle_session_adapter.lua` 当前为双列 `StandingsTable`（与结算共享平移复用） | 改为原型 8 行单列图形化版式，接入真实 1+7 AI 房间状态，正确呈现开局 8 人、途中淘汰、玩家淘汰与终局名次；未知字段保持未知语义，竞技场隐藏八席入口与榜单 | 八席开局/途中淘汰/玩家淘汰/终局排行截图 + 真实房间数据一致性回归 |
| 8. 设置与新手 | 主层极简设置（仅默认战斗倍速 `1x/2x/3x` + 关闭），无网页开发工具/调参抽屉；保留生产设置与引导 | `turtle_ui_overlays.lua` / `turtle_client_state.lua` 含默认倍速、音频三态、震屏、弱闪与三步常驻引导条 | 主层收敛为原型简洁倍速与返回，将音频三态/震屏/弱闪/新手控制收入同风格“更多设置”次层并即时生效；取消旧常驻引导条，改为不挡交易/战斗的轻量引导并保留跳过与重开 | 设置主层/更多设置次层截图 + 各项开关生效与三步引导跳过/重开回归 |
| 9. 回合与整局结算 | 回合结算胜/负/平轻量卡片（回看/下一轮/大厅）；整局四态（竞技场胜/负、八席冠/淘汰）含真实指标、五槽主力纪念阵容与“再来一局”主钮 | `turtle_ui_overlays.lua` / `turtle_session_adapter.lua` 已有小局/终局结算、轮空 bye、快进查看八席终局及去重记账，但视觉仍为旧骨架且终局阵容纪念不完整 | 按原型重构小局与四态终局层次；接入真实前后指标（不固定扣 1 血）与轮空无假回放入口；五槽阵容绑定真实经营队伍稳定快照（含空槽/等级/经验/攻血/装备）；淘汰玩家不显示“下一轮”；保留“快进查看房间最终排行”为次级动作，维持防重复结算与防回放污染 | 小局胜/负/平/轮空 + 终局四态截图 + 经营快照保真与重播/跳过防重复记账测试 |
| 10. 导航及退出 | 首页、商店、战斗、结算间清晰返回大厅/确认/退出路径 | `turtle_ui.lua` / `turtle_client_state.lua` / `turtle_session_adapter.lua` 已区分挂起会话、放弃对局与真实退出关卡协议 | 严格保持“返回大厅（保会话） / 放弃本局（清会话） / 退出关卡（真实协议）”三流程独立；续玩恢复真实商店/战斗/结算阶段；商店右上直达大厅确认保选中、战斗菜单返回确认自动暂停并取消复原 | 商店/战斗/结算返回大厅 → 继续对局 + 新开模式弃局取消 + 首页退出取消/确认/重试回归 |
| 11. 音效、成就与资源复用 | 2 路语义音频仲裁、800ms 结算保护、下层柔和 `SkillGlow1/2`（≤2 并发）、13 槽动物池 + 44L 预览池 + 15 个跨页复用节点零泄漏 | `audio_catalog.lua` / `turtle_ui_common.lua` / `turtle_achievements.lua` 已具备 2 路仲裁、TASK-69 近战叠音/长尾修复、成就信号及 `BF_AIM_DEFAULTS` 15 节点恢复 | 保持真实音频目录与 TASK-69 修复（不迁入网页合成音或禁用旧 ID），暂停/重播/跳过/切页清理残留声；更新 `BF_AIM_DEFAULTS` 适配新几何并验证全部 15 节点、13 槽池与 44L 预览池跨页往返零漂移；保证回放/预览不误发真实成绩与成就 | 音频仲裁/无禁用 ID/切页静音测试 + 投喂→战斗→商店→图鉴→商店→再战全链路节点状态断言 + 成就/成绩去重回归 |
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#147 09f873d 11 项原型迁移，同包双画幅与独审修复复查；#150 保真、#159 正式单根更新。同包官方双模式/音频/成就/设备证据待验。
<!-- SECTION:NOTES:END -->
