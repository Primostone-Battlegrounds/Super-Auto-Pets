# Turtle Pack v3 交付索引

索引对应 `feat/turtle-v3-miliastra` 在全部多轮独立评审（Review-1 / Review-2 / Review-3）问题清零后的代码复验基线 `06ddf7f`（含双运行时 64 种子校验、隔离版 Turtle Pack v3 `.gil` 回读、正式 v0.6.0 `.gil` Beyond Simulator 全端实绘与 CI 门禁接入）。正式验收仍按候选 GIL 的来源提交、SHA-256 和各层证据记录。[QA](../QA.md)

## 设计、规则与素材

| 交付物 | 内容与证据 |
| --- | --- |
| v3 设计 | 范围、模块契约、验证目标与里程碑见 [REASONS-v3](../design/REASONS-v3.md)。106 节点行为、Lv1–3 与经典 Combo 金样见 [Turtle Pack 规格](../design/TURTLE_PACK_SPEC.md)。原生控件、图元、构图、触控规范和演出预算见 [美术圣经](../design/ART_BIBLE.md)。 |
| 纯 Lua 规则 | [战斗引擎](../../src/autopets/turtle/engine.lua)（398 行）、[状态快照](../../src/autopets/turtle/state.lua)、[触发队列](../../src/autopets/turtle/queue.lua)、[商店](../../src/autopets/turtle/shop.lua)和 [10 胜／5 命 Arena](../../src/autopets/turtle/run.lua)。[目录聚合](../../src/autopets/turtle/catalog.lua)包含 60 只常规宠物、1 只稀有树懒、7 种召唤物、18 种常规食物、9 种生成食物和 11 种装备／状态（合计 106 节点）。[106 节点矩阵](../../tests/turtle/test_matrix_106.lua) · [Lua 套件](../../tests/turtle/) |
| 106 项千星原生图元 | 44px 和 66px 的逐层边界均为 106/106。两个尺寸在草地和木槽上的整圈轮廓对比度均为 106/106 达到 3:1。站场右向特征为 68/68。两个尺寸的站场、宠物内部、食物内部均有 0 对 Jaccard 距离低于 0.18。全库跨类筛查中，宠物与食物配对低于该阈值的分别有 6 对和 7 对，人工辨识仍待验收。[Lua 图元索引](../../src/autopets/art_turtle.lua) · [实绘图鉴](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/turtle-v3-atlas.png) · [图元测试](../../tests/turtle/test_art_106.lua) · [剪影与对比度报告](v3-art-silhouette-audit.md) |
| Juice 战斗演出 | [演出模块](../../src/autopets/juice.lua)（400 行）消费规则事件，编排冲撞回弹、闪白、透明度、受击震动、增益、召唤、退场和 16 个音效钩子。补齐了 Chili 溅射装备消耗配对与互撞双侧伤害真实数值弹窗，并生成 8 帧实绘分镜。[纯 Lua 测试](../../tests/turtle/test_juice.lua) · [原生回放与音效调用测试](../../tests/native/juice-runtime.lua) · [8 帧分镜实绘](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/v3-battle-storyboard.png) · [分镜生成脚本](../../scripts/render-battle-storyboard.py) |

## 千星原生 UI 与 Beyond Simulator

正式 v0.6.0 候选入口装配布局和脚本，练习 UI 与八席 UI 接入演出播放器（完整消费位移、缩放、`flashAlpha` 闪白、`opacity` 淡出、舞台与立绘震动、互撞双侧同步弹窗，并在确认态商店音效执行 130ms `minGapMs`／`occupancyMs`／优先级抢占限流）。[原生布局测试](../../tests/native/art-bible-layout.test.mjs)覆盖文字高度、控件预算（正式 503／内部 995／含指引 999 ≤ 1,000）、主按钮对比度、太阳净空、货架角标与 Freeze 间距和 8px 同级命中框间距。隔离构建与回读使用 `MILIASTRA_ALLOW_LIVE_WRITE=0`，支持正式候选和 `--internal` 构建。[正式候选入口](../../platform/game-native.mjs) · [练习 UI](../../platform/m1_ui.lua) · [八席 UI](../../platform/m3_room_ui.lua) · [候选构建与回读](../../tests/native/verify-game.mjs)

Turtle Pack v3 的构建入口独立生成隔离 `.gil`，在 `OnUpdate` 中接入 `juice.player` 实时回放、立绘闪白/震动与单通道音效清理，回读验证从锁定的 MCP 夹具副本开始。隔离构建产物 SHA-256 为 `cc4ec0b0b2986eb6490230acea4da03e1b6da8c988ff8299cc7b54154a9e0881`，Lua 5.4.6 和 Lua 5.3.6 的回读均输出 `TURTLE_READBACK_OK modules=25 pets=60 rare=1 tokens=7 foods=27 perks=11 art=106 outcome=loss events=14 endMs=1940`。[Turtle v3 构建入口](../../platform/turtle-native.mjs) · [隔离 GIL 构建与回读](../../tests/native/verify-turtle-native.mjs)

下方全部 6 张 Beyond Simulator 实绘截图均在代码基线 `06ddf7f` 由正式 v0.6.0 隔离 `.gil`（SHA-256 `9f49c2f6912e91d46a15d0202f7ed3ab054179c8f6f485413e04443e7a5b6bea`，504 个运行时控件）开启 `SIMULATOR_REQUIRE_TEXT=1` 实跑刷新：全部 13 组画布／模式运行均录得 **0 运行时异常、0 帧错误**；实绘商店截图验证主按钮对比度 **14.45:1**（刷新与出战）、天空净区可见精确 `#FFF1A5` 太阳核心 **803 px**（外圈配圆形 `#FFE89E` 光晕），且货架角标与 Freeze 按钮 **0 行重叠**。模拟器读取 GIL 中的布局和 Lua，用夹具提供服务端响应。[原生构建配置](../../platform/m1-bundle.mjs) · [模拟器复验入口](../../scripts/simulator-verify.mjs) · [回读范围](../../scripts/simulator-native.mjs)

| 画布 | 截图 |
| --- | --- |
| 1600×900 | [大厅](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/v3-sim-lobby.png) · [商店](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/v3-sim-shop.png) · [战斗](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/v3-sim-battle.png) · [结算](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/v3-sim-result.png) |
| 1280×720 | [战斗](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/v3-sim-battle-mobile.png) · [结算](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/v3-sim-result-mobile.png) |

## 1v1、八席与双运行时复验

- [权威房间与 Ghost 池](../../src/autopets/turtle/multiplayer.lua)和[合法行动 Bot](../../src/autopets/turtle/bot.lua)由 Lua 套件验证。1v1 覆盖私有商店、请求排序及重发、同步回放与终局；八席覆盖补位、轮空、`disconnect`／宽限期 `reconnect`／`advance_clock` 超时接管或认输恢复、退出和最终排名。[1v1 与八席协议测试](../../tests/turtle/test_multiplayer.lua) · [千星 1v1 宿主](../../platform/M2-host.md) · [八席宿主](../../platform/M3-host.md)
- `sh scripts/check-turtle.sh` 的两种模式都在原生 Lua 5.4.6 和原生 Lua 5.3.6 运行全部 19 个 Turtle 套件（默认比较 64 种子规范化状态流，`--fast` 比较 16 种子），并校验原生 Juice、四个 Node 套件（20 项测试）、纯 Lua 源码依赖和已批准的 v2.0.0 冻结设计树。CI 工作流 [project-checks.yml](../../.github/workflows/project-checks.yml) 已接入 `--fast` 回归门禁与隔离版 Turtle v3 `.gil` 校验。[持续验证门禁](../../scripts/check-turtle.sh) · [工具链](../../platform/TOOLCHAIN.md) · [冻结设计档案](../design/revisions/v2.0.0/)

本次在原生 **Lua 5.4.6** 和原生 **Lua 5.3.6** 完整执行 `sh scripts/check-turtle.sh`（全量 64 种子），输出 `SAP_TURTLE_RESULT=passed`，全部 **19/19** 个 `tests/turtle/*.lua` 套件双运行时通过。[Lua 套件](../../tests/turtle/)

| 套件 | 实测结果（Lua 5.4.6 / Lua 5.3.6） |
| --- | --- |
| [组合模糊测试](../../tests/turtle/test_combo_fuzz.lua) | 500/500 场战斗，54,110 条事件，500 次回放，0 场失败 |
| [规格对照测试](../../tests/turtle/test_parity_edges.lua) | 106/106 节点，424/424 检查，22/22 边界场景，0 跳过 |
| [Review-1 P1 回归](../../tests/turtle/test_review1_fixes.lua) | 17/17 通过 |
| [Review-2/3 P1 回归](../../tests/turtle/test_review2_fixes.lua) | 13/13 通过（前排 Badger 锁敌、Peanut 实损、Chili 溅射配对、互撞弹窗、Elephant 与 Snake 后置同批结算、Flamingo 锁目标、房间断线超时恢复、Ghost 池直传与 50/50 增量） |
| [106 节点矩阵](../../tests/turtle/test_matrix_106.lua) | 22/22 通过，覆盖 G01–G15，10/10 回放逐字节一致 |
| [原生 Juice 与音频限流](../../tests/native/juice-runtime.lua) | 通过（覆盖双侧互撞弹窗、闪白、淡出、震动、130ms 限流、8 席倍速与 `OnDisable` 清理） |
| Node 合同／发布／大厅／布局套件 | 20/20 通过 |

双运行时 16 种子压力审计（`test_stress_audit.lua`）在原生 Lua 5.4.6 与 Lua 5.3.6 均输出一致的 FNV-1a 摘要 `447316b8`（16 场 Arena 16 胜，847 场总战斗，8 个八席对局，106/106 节点，5,216 次行动，0 熔断，0 非法行动）；全量 **64 种子** `--audit 64 --canonical` 规范化状态流在两版原生 Lua 之间逐字节一致（各 **113,253,156** 字节，SHA-256 `bd2a1bd1e52b927f1851bf46c4b9dd0d844bde4fe15d28f9d0994b4b7514b01d`）。[CLI 与状态流](../../scripts/play-turtle.lua) · [双运行时摘要测试](../../tests/turtle/test_stress_audit.lua)

## 待官方客户端验收

- **PC、手机与官方联机**。在授权隔离存档导入同一 GIL，核对实际文字权限、布局、触控（含紧凑八席副控件在真机的手感）、回放、帧时，以及官方好友 1v1、八席真人房的加载、私有状态、同步、断线和结算。候选产生后在 `ACCEPTANCE.json` 记录设备、客户端版本、GIL SHA-256 和实测证据。[正式候选步骤](../../platform/GAME.md#官方客户端验收) · [内部 1v1 步骤](../../platform/INTERNAL-GAME.md#官方客户端验收)
- **音色试听**。原生测试覆盖音效键、播放调用和节流。官方客户端仍需逐项确认静态资源可加载、实际音色和听感，并核对演出触发时机。[音效规范](../design/ART_BIBLE.md) · [音效调用测试](../../tests/native/juice-runtime.lua)
