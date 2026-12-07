# Furinya Studio 跨项目可复用视觉与原生工程能力目录

> **状态**：正式目录（Stage 0 已验证能力已通过 PR 晋升至 SAP 正式工程入口）。
> **基准锚定**：`SAP develop`（Stage 0 基线 `93090354b07d` 与本能力晋升 PR）、`STH develop@14265e68`（Reborn 现行架构）、`STH pre-Reborn@89cf642a`（`release/v2.2.0@0cb4cbe7` 同源美术校验工具链）。
> **动态指标声明**：表内历史实测仅绑定所列快照；SAP 运行时预算（控件数、单容器直属子项、Lua/GIL 字节）以当次隔离构建实时 `BUILD.json` 与 `verify-turtle-native.mjs` 回读为准，模拟器/MockHost 结果不得冒充官方 PC/移动端真机验收。

## 共享能力索引

| 能力名称 | 使用场景 | 权威入口 | 验证状态 | 来源 |
|---|---|---|---|---|
| **V7 锚点配对描边拟合、17 原生图元与 13 项 QA 门禁** | 宠物/食物/图标离线高精度拟合为千星原生图元（<=44L），并拦截缺眼、断肢、越界溢色与非法图元导出 | `scripts/art_fit/{anchors,preprocess,fitter,primitives,qa_gate,batch_fit}.py`、`scripts/emit-v5-lua.py`、`src/autopets/art_palette.lua`、`platform/turtle_portrait_renderer.lua` | **PASS（已合入 SAP develop）**（SAP 生产基线已实装 106 项 `art` 资产；注意 `primitives.py:41` 存在 `106082/106081` 笔误待修） | SAP `develop` |
| **Stage 0 双轴视觉闭环与四路故障注入校验** | 单组件视觉高保真迭代：锁定 1080p 目标规格、同时校验目标区（20 项指标）与保护非目标区零回归（`MAE=0`），并经收缩/误改非目标故障注入与回滚复现自证门禁有效性 | `scripts/visual-gate/{sim-capture.mjs,visual-gate.py,reference-bridge.mjs}`、`docs/specs/visual-targets/btn-battle-1080p.json` | **PASS（`STAGE0_POC_GATE`，已合入 SAP develop）**（`BtnBattle` 实装纯平双描边：`ROI MAE 36.63→14.56`、20/20 目标项 PASS、保护非目标 `0.0` 偏移、回收 `-1` 控件、双故障注入 100% 拦截、回滚 6/6 PNG 字节一致；不替代全量 `TASK-76`） | SAP `develop` |
| **物理控件所有权映射与多视图 Bank 容量仿真** | 单根多视图复用布局改动前，动态读取 `buildTurtleSoloLayout()` 实时 `BANK_CAPACITIES`，精确追溯全部物理控件归属、容器 48 子项热点、互斥组与零视觉回退再平衡可行性 | `scripts/extract-widget-ownership.mjs`、`platform/turtle_solo_layout.mjs` | **PASS（已合入 SAP develop）**（实时读取 `buildTurtleSoloLayout()` 与 `BANK_CAPACITIES`，1:1 对齐单根物理控件与 48 子项上限，0 误报未使用，并支撑 `-1` 控件真实回收） | SAP `develop` |
| **Beyond Simulator 确定性抓帧与真实指针/点击验收** | 隔离构建原生 GIL 后，在 `pc-16-9`/`mobile-16-9` 驱动真实 `injectPlayPointer`（悬停/按下/点击/拖拽），同步审计文本裁切、热区重叠与资产告警 | `scripts/verify-turtle-v4-sim.mjs`、`tests/native/verify-turtle-native.mjs`、`scripts/visual-gate/sim-capture.mjs` | **PASS（模拟器层，已合入 SAP develop）**（跨双模式双分辨率抓帧 + 5/5 命中探针与命名弹窗日志验证通过，0 文本缺陷/0 告警；官方真机仍 `pending`） | SAP `develop` |
| **正式单人跨页与终局输入复验** | 在同一 GIL 重放商店奖励与翻页、图鉴全入口、两模式自然冠军和战斗倒退/重播，保存图像与实际命中的原生角色及物理 ID。碰撞短片逐帧复用正式 PNG，并保留模拟时钟步长。 | `scripts/verify-turtle-v4-sim.mjs`、`scripts/simulator/` | 同包实际输入与截图回读。 | SAP |
| **原版商店与同包截图对照** | 将原版宣传图和已定位的预告片帧，与改前、改后 GIL 的真实货架悬停、触摸、落位及骰面并列。使用控件矩形检查分页和己方占位，按自然冠军路线采集高阶商品。 | `scripts/simulator/shelf-tooltips.mjs`、`scripts/simulator/formation-drag.mjs`、`scripts/simulator/shelf-dice.mjs` | 实际成交和屏幕像素分别核对，素材告警写入同包收据。 | SAP TASK-76 |
| **正式单人 Tooltip 实物复现与原生文本检查** | 驱动第 3 轮、2 阶商店中的己方马与蚂蚁，再检查鸽子关联说明换行、战斗无售价情形与图鉴返回 | `scripts/verify-turtle-v4-sim.mjs`、`tests/turtle/test_shop_drag_and_ux.lua`、`tests/native/turtle-native-flow.lua` | 模拟器与原生回读 PASS；设备上的空白原因须由同包 PC 和手机实测确认。关键字段沿用等级标签的不透明原生底板，并给长说明分配实际行高。 | SAP TASK-76 Stage A |
| **1080p 参考视频提取与确定性 UI 几何/色彩测量** | 从高清水印/弹幕视频中剔除遮挡、提取无字幕关键帧与 30fps 战斗/交互片段，并生成视口归一化坐标、描边厚度、平涂度与 Target-vs-Actual 对比图 | 离线参考包工作流（产出纯 JSON 规格落仓至 `docs/specs/visual-targets/*.json`，视频与截图留忽略目录 `build/evidence/`） | **PASS（离线参考管线）**（基于 1080p 源 `sha256:252ed966…` 建立 R02–R13 量化缺口账本与 `btn-battle-1080p.json`；R01/R14/瓜盾记 N/A） | SAP Stage 0 离线研究 |
| **三底色精确 Alpha 通道反演与防伪存证 (`verify:actor-alpha`)** | 对原生图元拼装角色/道具在同帧黑 `#000000`/白 `#FFFFFF`/绿 `#20F84D` 底色下反演真实 Alpha，零容忍检测内部漏缝与轮廓外溢色并绑定发布摘要 | `scripts/art/{check-actor-alpha.mjs,actor_alpha_measure.py,actor-alpha-release-custody.mjs}`（STH 历史实现，可在 SAP 独立重写） | **STH 已验证 / SAP 待移植**（方法经 STH `release/v2.2.0@0cb4cbe7` / `89cf642a` 实测有效；SAP 尚未接入） | STH `pre-Reborn@89cf642a` |
| **CP1 角色键控三档画质与按需惰性装饰件** | 同一组件按高/中/缩略三档共用几何表与材质角色键换肤（零新增控件），条件徽章/光效/锁定遮罩按需挂载以削减静默控件 | `data/presentation/cp1-frame-geometry.json`、`src/ui/spec.mjs`、`docs/design/characters/PRODUCTION.md` | **STH 已验证 / SAP 可借鉴模式**（STH `develop@14265e68` Reborn 实装，手牌条件件惰性化；SAP 需按 5v5 同屏预算定制） | STH `develop@14265e68` & `89cf642a` |
| **脏检查差分 UI Projector 与激活态动态 VFX 模板** | 缓存控件句柄并按 15 项属性影子比对跳过冗余写入，实现空闲帧零原生调用；战斗 VFX 仅在播放期实例化、结束即销毁（静态 0 控件）且遵守 Tween/Projector 交接 | `src/lua/ui/projector.lua`、`src/ui/spec.mjs`（`buildVfxTemplates`）、`docs/TOOLCHAIN.md` | **STH 离线 MockHost 已验证 / SAP 局部对齐**（STH `develop@14265e68`：`combat-turn` 属性写 `-99.3%`、`idle-300` 0 写入；SAP `turtle_portrait_renderer.lua` 已具基础差分缓存） | STH `develop@14265e68` |
| **原生文本框高度下限与 CJK 避头尾富文本换行** | 规避千星官方端矮透明文本框静默不渲染缺陷（`h >= ceil(1.45*minFontSize+4)`），并在保留 `<color=...>` 标签前提下实现零孤立标点与零裁切换行 | `src/ui/spec.mjs`、`docs/art/PIPELINE.md`、`docs/design/characters/PRODUCTION.md`（SAP 侧对应 `platform/turtle_theme.mjs` `txt()` 护栏） | **双仓已验证（形态不同）**（STH `develop@14265e68` 具完整避头尾换行；SAP 已具 `safeH`/`minFontSize` 护栏，可按需引入避头尾规则） | STH `develop@14265e68` & SAP `develop` |
| **四层独立验收隔离与单源公平对比规范** | 严格隔离“规则/离线栅格 ≠ 模拟器 PNG ≠ MockHost 预算 ≠ 官方 PC/真机验收”，禁止以模拟器截屏冒充真机证据，并规范同源 SHA/同画布 A/B 对比 | `docs/PLATFORM_LOAD.md`、`experiments/art-tech-lab/baseline-audit/audit.py`、`scripts/verify-ui-acceptance.mjs`（STH）；`docs/QA.md`、`scripts/task-reference.mjs`（SAP） | **双仓现行治理规范（PASS）**（STH 与 SAP 均落地为强制验收协议） | STH `develop@14265e68` & `89cf642a`；SAP `develop` |

## 跨仓复用与合规边界（强约束）

1. **严禁 GPL-3.0 代码复制**：STH 中部分历史适配器（如 `art/cards/shared/` 与角色适配脚本）源自 GPL-3.0 生态工具；SAP 侧只可借鉴算法原理与工程方法论，所有落地代码必须在 SAP 仓内独立洁净重写。
2. **严禁 IP 与美术资产混用**：不得向 SAP 引入任何 STH / 原神角色、怪物基准图、杀戮尖塔卡面布局、文案或音频；SAP 1080p 参考视频及提取帧仅作离线研发与验收对照，严禁打包进游戏运行时或 GIL。
3. **零跨仓构建/运行耦合**：SAP 与 STH 各自维持独立构建、测试与固定工具链锁（`platform/toolchain-lock.json`），不得引入跨仓脚本调用、子模块或共享运行期依赖。
4. **安全与真机边界**：所有原生与模拟器流程始终保持 `MILIASTRA_ALLOW_LIVE_WRITE=0`（只写隔离副本），严禁以模拟器结果、MockHost 计数或单组件 `STAGE0_POC_GATE` 冒充全量 `TASK-76` 或官方双端真机验收。
