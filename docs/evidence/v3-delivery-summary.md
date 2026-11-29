# Turtle Pack v3 交付索引

索引记录 `feat/v3-pre-review-polish` 的 P1 修复后复验。正式验收按候选 GIL 的来源提交、SHA-256 和各层证据记录。[QA](../QA.md)

## 设计、规则与素材

| 交付物 | 内容与证据 |
| --- | --- |
| v3 设计 | 范围、模块契约、验证目标与里程碑见 [REASONS-v3](../design/REASONS-v3.md)。106 节点行为、Lv1–3 与经典 Combo 金样见 [Turtle Pack 规格](../design/TURTLE_PACK_SPEC.md)。原生控件、图元、构图和演出预算见 [美术圣经](../design/ART_BIBLE.md)。 |
| 纯 Lua 规则 | [战斗引擎](../../src/autopets/turtle/engine.lua)、[状态快照](../../src/autopets/turtle/state.lua)、[触发队列](../../src/autopets/turtle/queue.lua)、[商店](../../src/autopets/turtle/shop.lua)和 [10 胜／5 命 Arena](../../src/autopets/turtle/run.lua)。[目录聚合](../../src/autopets/turtle/catalog.lua)包含 61 只宠物、7 种召唤物、27 种食物和 11 种装备／状态。[106 节点矩阵](../../tests/turtle/test_matrix_106.lua) · [Lua 套件](../../tests/turtle/) |
| 106 项千星原生图元 | 44px 和 66px 的逐层边界均为 106/106。两个尺寸在草地和木槽上的整圈轮廓对比度均为 106/106 达到 3:1。站场右向特征为 68/68。两个尺寸的站场、宠物内部、食物内部均有 0 对 Jaccard 距离低于 0.18。全库跨类筛查中，宠物与食物配对低于该阈值的分别有 6 对和 7 对，人工辨识仍待验收。[Lua 图元索引](../../src/autopets/art_turtle.lua) · [实绘图鉴](../media/turtle-v3-atlas.png) · [图元测试](../../tests/turtle/test_art_106.lua) · [剪影与对比度报告](v3-art-silhouette-audit.md) |
| Juice 战斗演出 | 演出模块消费规则事件，编排冲撞回弹、受击、增益、召唤、退场和 16 个音效钩子。修正碰撞耗用装备的演出时序后重新生成了 8 帧战斗分镜。[演出模块](../../src/autopets/juice.lua) · [纯 Lua 测试](../../tests/turtle/test_juice.lua) · [原生回放与音效调用测试](../../tests/native/juice-runtime.lua) · [8 帧分镜实绘](../media/v3-battle-storyboard.png) · [分镜生成脚本](../../scripts/render-battle-storyboard.py) |

## 千星原生 UI 与 Beyond Simulator

正式 v0.6.0 候选入口装配布局和脚本，练习 UI 与八席 UI 接入演出播放器。原生布局测试覆盖文字高度、控件预算和命中区域。隔离构建与回读使用 `MILIASTRA_ALLOW_LIVE_WRITE=0`，支持正式候选和 `--internal` 构建。[正式候选入口](../../platform/game-native.mjs) · [练习 UI](../../platform/m1_ui.lua) · [八席 UI](../../platform/m3_room_ui.lua) · [原生布局测试](../../tests/native/art-bible-layout.test.mjs) · [候选构建与回读](../../tests/native/verify-game.mjs)

Turtle Pack v3 的构建入口独立生成隔离 `.gil`，回读验证从锁定的 MCP 夹具副本开始。本次 Lua 5.4 和 5.3 的回读输出一致，成功载入 25 个 Lua 模块，并验证 60 只常规宠物、1 只稀有树懒、7 种召唤物、27 种食物、11 种装备和 106 项美术图元。回读脚本还完成了购买、战斗、Juice 回放与结算的冒烟测试。[Turtle v3 构建入口](../../platform/turtle-native.mjs) · [隔离 GIL 构建与回读](../../tests/native/verify-turtle-native.mjs)

Beyond Simulator 实绘的大厅和商店截图在平台 P1 修复后刷新于 `fae3a088687688d4f44fdee6d269d56da33f6ef0`。两种画布的战斗和结算截图来自 `ae989fc36f7ffc9d349958ee064dba625df237ad`。模拟器读取 GIL 中的布局和 Lua，用夹具提供服务端响应。[原生构建配置](../../platform/m1-bundle.mjs) · [模拟器复验入口](../../scripts/simulator-verify.mjs) · [回读范围](../../scripts/simulator-native.mjs)

| 画布 | 截图 |
| --- | --- |
| 1600×900 | [大厅](../media/v3-sim-lobby.png) · [商店](../media/v3-sim-shop.png) · [战斗](../media/v3-sim-battle.png) · [结算](../media/v3-sim-result.png) |
| 1280×720 | [战斗](../media/v3-sim-battle-mobile.png) · [结算](../media/v3-sim-result-mobile.png) |

## 1v1、八席与双运行时复验

- [权威房间与 Ghost 池](../../src/autopets/turtle/multiplayer.lua)和[合法行动 Bot](../../src/autopets/turtle/bot.lua)由 Lua 套件验证。1v1 覆盖私有商店、请求排序及重发、同步回放与终局。八席覆盖补位、轮空、重连、退出和最终排名。[1v1 与八席协议测试](../../tests/turtle/test_multiplayer.lua) · [千星 1v1 宿主](../../platform/M2-host.md) · [八席宿主](../../platform/M3-host.md)
- `sh scripts/check-turtle.sh` 的两种模式都在 Lua 5.4 和 5.3 运行全部 Turtle 套件。默认用 64 种子比较规范化状态流，`--fast` 用 16 种子。状态流覆盖带 `board` 的事件、商店状态、行动及房间公开快照。两种模式都校验原生 Juice、四个 Node 套件、源码依赖和已批准的 v2.0.0 设计树。大厅测试要求 `MILIASTRA_MCP_CHECKOUT` 指向已安装依赖的锁定 MCP checkout。[持续验证门禁](../../scripts/check-turtle.sh) · [工具链](../../platform/TOOLCHAIN.md) · [冻结设计档案](../design/revisions/v2.0.0/)

本次 Lua 5.4 和 Lua 5.3 各通过 18/18 个 `tests/turtle/*.lua` 套件。以下计数在两边一致。[Lua 套件](../../tests/turtle/)

| 套件 | 实测结果 |
| --- | --- |
| [组合模糊测试](../../tests/turtle/test_combo_fuzz.lua) | 500/500 场战斗，500 次回放，0 场失败 |
| [规格对照测试](../../tests/turtle/test_parity_edges.lua) | 106/106 节点，424/424 检查，22/22 边界场景，0 跳过 |
| [P1 回归测试](../../tests/turtle/test_review1_fixes.lua) | 17/17 通过 |
| [106 节点矩阵](../../tests/turtle/test_matrix_106.lua) | 22/22 通过，覆盖 G01–G15，10/10 回放逐字节一致 |

本次在 Lua 5.4.6 和 Lua 5.3（Fengari 0.1.5，基于 Lua 5.3.4）实跑 `scripts/play-turtle.lua --audit 16`。两边的 FNV-1a 摘要均为 `fc1c28a8`。16 个 Arena 种子取得 16 胜，记录 183 场 Arena 战斗和合计 847 场战斗，覆盖 8 个八席对局和 106/106 节点。共 5,216 次行动，0 次熔断，0 次非法行动。[CLI 与状态流](../../scripts/play-turtle.lua) · [双运行时摘要测试](../../tests/turtle/test_stress_audit.lua)

## 待官方客户端验收

- **PC、手机与官方联机**。在授权隔离存档导入同一 GIL，核对实际文字权限、布局、触控、回放、帧时，以及官方好友 1v1、八席真人房的加载、私有状态、同步、断线和结算。候选产生后在 `ACCEPTANCE.json` 记录设备、客户端版本、GIL SHA-256 和实测证据。[正式候选步骤](../../platform/GAME.md#官方客户端验收) · [内部 1v1 步骤](../../platform/INTERNAL-GAME.md#官方客户端验收)
- **音色试听**。原生测试覆盖音效键、播放调用和节流。官方客户端仍需逐项确认静态资源可加载、实际音色和听感，并核对演出触发时机。[音效规范](../design/ART_BIBLE.md) · [音效调用测试](../../tests/native/juice-runtime.lua)
