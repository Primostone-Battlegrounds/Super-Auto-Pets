# Turtle Pack v3 交付索引

索引对应 `feat/turtle-v3-miliastra` 的集成基线 `dbbf6157a196dbba4039d166be01287705729f16`，并收录本次增加的门禁和回放复验入口。正式验收按候选 GIL 的来源提交、SHA-256 和各层证据记录。[QA](../QA.md)

## 设计、规则与素材

| 交付物 | 内容与证据 |
| --- | --- |
| v3 设计 | 范围、模块契约、验证目标与里程碑见 [REASONS-v3](../design/REASONS-v3.md)。106 节点行为、Lv1–3 与经典 Combo 金样见 [Turtle Pack 规格](../design/TURTLE_PACK_SPEC.md)。原生控件、图元、构图和演出预算见 [美术圣经](../design/ART_BIBLE.md)。 |
| 纯 Lua 规则 | [战斗引擎](../../src/autopets/turtle/engine.lua)、[状态快照](../../src/autopets/turtle/state.lua)、[触发队列](../../src/autopets/turtle/queue.lua)、[商店](../../src/autopets/turtle/shop.lua)和 [10 胜／5 命 Arena](../../src/autopets/turtle/run.lua)。[目录聚合](../../src/autopets/turtle/catalog.lua)包含 61 只宠物、7 种召唤物、27 种食物和 11 种装备／状态。[106 节点矩阵](../../tests/turtle/test_matrix_106.lua) · [Lua 套件](../../tests/turtle/) |
| 106 项千星原生图元 | [Lua 图元索引](../../src/autopets/art_turtle.lua) · [实绘图鉴](../media/turtle-v3-atlas.png) · [图鉴生成脚本](../../scripts/render-turtle-atlas.py) · [图元测试](../../tests/turtle/test_art_106.lua) · [CV 脚本](../../scripts/audit-art-silhouettes.py) · [剪影与对比度报告](v3-art-silhouette-audit.md)。报告记录两个尺寸的边界均为 106/106，44px 草地和木槽的整圈轮廓达到 3:1 的分别为 46/106 和 36/106，并列出近似剪影对。 |
| Juice 战斗演出 | [演出模块](../../src/autopets/juice.lua)消费规则事件，编排冲撞回弹、受击、增益、召唤、退场和 16 个音效钩子。[纯 Lua 测试](../../tests/turtle/test_juice.lua) · [原生回放与音效调用测试](../../tests/native/juice-runtime.lua) · [8 帧分镜实绘](../media/v3-battle-storyboard.png) · [分镜生成脚本](../../scripts/render-battle-storyboard.py) |

## 千星原生 UI 与 Beyond Simulator

[原生构建入口](../../platform/game-native.mjs)装配布局和脚本。[练习 UI](../../platform/m1_ui.lua)与[八席 UI](../../platform/m3_room_ui.lua)接入演出播放器。[原生布局测试](../../tests/native/art-bible-layout.test.mjs)覆盖文字高度、控件预算和命中区域。[隔离构建与回读](../../tests/native/verify-game.mjs)使用 `MILIASTRA_ALLOW_LIVE_WRITE=0`，分别支持正式候选和 `--internal` 构建。

归档 PNG 来自 `ae989fc36f7ffc9d349958ee064dba625df237ad` 的 Beyond Simulator 实绘。模拟器读取 GIL 中的布局和 Lua，用夹具提供服务端响应。该 GIL 构建入口使用现有发布目录或内部构建目录。106 节点纯 Lua 引擎和目录的运行覆盖由上面的矩阵及下方压测记录。[原生构建配置](../../platform/m1-bundle.mjs) · [模拟器复验入口](../../scripts/simulator-verify.mjs) · [回读范围](../../scripts/simulator-native.mjs)

| 画布 | 截图 |
| --- | --- |
| 1600×900 | [大厅](../media/v3-sim-lobby.png) · [商店](../media/v3-sim-shop.png) · [战斗](../media/v3-sim-battle.png) · [结算](../media/v3-sim-result.png) |
| 1280×720 | [战斗](../media/v3-sim-battle-mobile.png) · [结算](../media/v3-sim-result-mobile.png) |

## 1v1、八席与 64 种子复验

- [权威房间与 Ghost 池](../../src/autopets/turtle/multiplayer.lua)和[合法行动 Bot](../../src/autopets/turtle/bot.lua)由 Lua 套件验证。1v1 覆盖私有商店、请求排序及重发、同步回放与终局。八席覆盖补位、轮空、重连、退出和最终排名。[1v1 与八席协议测试](../../tests/turtle/test_multiplayer.lua) · [千星 1v1 宿主](../../platform/M2-host.md) · [八席宿主](../../platform/M3-host.md)
- `lua5.4 scripts/play-turtle.lua --audit 64` 复验 64 个 Arena 种子、8 个八席对局及每个种子的 106 节点定向夹具。摘要记录胜率、战斗耗时、熔断、行动数和完整状态的 FNV-1a 摘要。门禁直接比较规范化状态流的字节，覆盖所有带 `board` 的事件、商店状态、行动及房间公开快照。摘要中的耗时单独测量。[CLI 与状态流](../../scripts/play-turtle.lua) · [16 种子双运行时摘要测试](../../tests/turtle/test_stress_audit.lua)
- `sh scripts/check-turtle.sh` 在 Lua 5.4 和 5.3 依次运行所有 Turtle 套件，并用 64 种子比较状态流。`--fast` 用 16 种子，两版均跳过已知失败的两个套件。两种模式都校验原生 Juice、四个 Node 套件、源码依赖和已批准的 v2.0.0 设计树。大厅测试要求 `MILIASTRA_MCP_CHECKOUT` 指向已安装依赖的锁定 MCP checkout。[持续验证门禁](../../scripts/check-turtle.sh) · [工具链](../../platform/TOOLCHAIN.md) · [冻结设计档案](../design/revisions/v2.0.0/)

基线有两项套件缺口。[500 局组合模糊测试](../../tests/turtle/test_combo_fuzz.lua)报告 `peanut_skill_damage`。[规格对照测试](../../tests/turtle/test_parity_edges.lua)只匹配三级标题，规格中的装备与状态使用二级标题，原生 Lua 5.4 在 95/106 节点计数处中止。本机 Lua 5.3 使用 Fengari，该套件在调用缺失的 `io.lines` 时中止。默认门禁会运行并报告这些失败。

本次原生 Lua 5.4 与 5.3 的 16 种子压力测试摘要均为 `66e0dfdf`。64 种子在 Lua 5.4 记录 2,255 场战斗，106/106 节点、零熔断、零非法行动，摘要为 `323833d2`。两版原生 Lua 的 64 种子状态流共 76,438,222 字节，逐字节相同，SHA-256 为 `16b91b841b78da67d1bcce69561a2152b6ce7389d8e16b18b6bb4d3b413b1e23`。

## 待官方客户端验收

- **PC、手机与官方联机**。在授权隔离存档导入同一 GIL，核对实际文字权限、布局、触控、回放、帧时，以及官方好友 1v1、八席真人房的加载、私有状态、同步、断线和结算。候选产生后在 `ACCEPTANCE.json` 记录设备、客户端版本、GIL SHA-256 和实测证据。[正式候选步骤](../../platform/GAME.md#官方客户端验收) · [内部 1v1 步骤](../../platform/INTERNAL-GAME.md#官方客户端验收)
- **音色试听**。原生测试覆盖音效键、播放调用和节流。官方客户端仍需逐项确认静态资源可加载、实际音色和听感，并核对演出触发时机。[音效规范](../design/ART_BIBLE.md) · [音效调用测试](../../tests/native/juice-runtime.lua)
