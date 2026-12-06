# 架构

当前千星关卡以 `platform/product-release.json` 为构建范围的唯一来源，两档共用 GUID `1094713345`。默认 `--solo` 容纳 1 人，包含 `arena` 与 `solo_room`；`--with-friend` 在编译期额外启用 `friend_duel`，容纳 1–2 人。公共八人在线匹配已停用。产品、设计与交付版本分别见 [产品范围](PRODUCT.md) · [设计清单](design/manifest.json) · [原生验收](../platform/GAME.md)。

## 职责与依赖边界

| 所有权 | 代码与契约 |
| --- | --- |
| 纯 Lua 领域规则 | `src/autopets/turtle/{engine,shop,bot,queue,state}.lua` 等，以及可选好友图共用的兼容规则。战斗消费独立阵容快照及显式种子，产生结果和可重放事件。商店持有阵容、经济、技能结算与货架，AI 调同一商店命令。核心可依赖领域模块和纯数据，通过快照、回合与事件对外供给信息。 |
| 会话与模式编排 | `autopets.turtle.run` 管理十胜竞技场，`autopets.turtle.multiplayer` 管理本地 1+7 AI 八席配对、淘汰和排名。平台侧 `turtle_session_adapter` 与 `turtle_client_state` 负责模式选择、会话生命周期及客户端视图编排。两个单人入口先建立本地权威会话，联机握手、迟到消息、超时或两个玩家同场均无权抢占。 |
| 表现层 | `autopets.juice` 把领域事件转换为画面和音频提示。`turtle_ui_*`、控制器和渲染器绑定商店、拖拽、图鉴、结算及战斗回放。表现消费快照，暂停、倍速、跳过等控制作用于回放。 |
| 千星平台适配 | `turtle_ui.lua` 安装控件、输入与生命周期。`turtle_online_bridge.lua` 和 `turtle_ui_online.lua` 负责好友身份、动作序号、服务端信号与回执。`turtle_online_graphs.mjs` 生成两档共用的大厅、音频、退出与成就图，并按开关生成好友节点。收到经验证的身份、显式好友选择和双人准备后，原生图才拥有好友战局权威。客户端用定向商店快照、锁定阵容、种子和结算回执复算画面。 |
| 美术与静态数据 | `art_work/` 与列入质量配置的立绘、音频、纯数据模块负责规格和映射。保留 ID、锚点、目录引用和原生资源预算，立绘图层数与生成器行数按资产规模记录。包含可执行技能的 Tier 模块属于领域。 |
| 测试与工具 | `tests/` 验证行为，`scripts/` 与 `platform/` 的构建工具编译、供应数据、读回 GIL 和生成证据。原生运行时使用打包模块，工具与测试从外侧消费领域或平台接口。 |

核心规则禁止反向导入 UI、会话、SDK 与平台生命周期。会话可调用核心和表现协作者，表现可读取领域与静态资源，千星适配处在最外层。新增依赖的允许方向由[规则配置](../scripts/quality/rules.json)定义。已有 `turtle_session_adapter → turtle_online_bridge` 为好友兼容回退。原生入口注入桥接实例，回退仅在好友保护块中尝试加载，并计入好友依赖图。

原生包的真实工厂清单和档位裁剪见 [turtle-native.mjs](../platform/turtle-native.mjs)。质量图把虚拟客户端库展开为实际依赖，把 `autopets.*` 映射到 `src/`、原生模块名映射到 `platform/`。动态加载通过逐表达式列出有限目标，延迟与 `pcall` 边保留在 SCC 中。`FRIEND DUEL` 与 `DIAGNOSTIC DUEL` 块仅进入好友档。同目录历史诊断代码的保留依据见下节。

## 热点和历史诊断

观察基线的 Turtle 引擎 398 行。商店渲染器 `turtle_ui_shop.lua` 760 行，统一负责图层分配、提示和拖拽表现。保留其顺序及共享肖像池。客户端编排 `turtle_client_state.lua` 861 行，好友桥 `turtle_online_bridge.lua` 899 行。客户端跨轮回放 HUD 的固定快照已由 TASK-55 承接，桥接和会话生命周期后续审计见 TASK-58。

`juice.lua` 1,094 行，其中因果提示与播放描述被生产路径和 M1、M3 诊断共同消费。`turtle_ui.lua` 1,147 行，承载挂载、触控联系人和面板生命周期。两者采用增量约束。移出既有长函数会牵涉多档打包或输入时序，留待 TASK-61 按职责验证。

| 原型族 | 冻结时数量 | 引用闭包与处置 |
| --- | ---: | --- |
| G0 | 2 | `verify-g0.mjs` 动态装载，仍由发布或手动 Full 诊断调用。保留。 |
| M1 | 3 | 双人布局及历史 Game 构建使用布局辅助，`juice-runtime.lua` 直接运行练习 Lua。保留。 |
| M2 | 6 | 好友档直接使用双人图及模板，隔离双人验证仍使用探针、按钮和目录。保留。 |
| M3 | 17 | 好友战斗图复用开场、碰撞、退场和转换代码。八席 Room、探针及兼容目录仍用于历史验证。保留。 |
| Versus / standings | 4 / 2 | 好友商店引用编译入口和导出数据。探针由 Full 调用，排名布局由双人、旧 Room 与运行时测试共用。保留。 |

34 个文件共 367,393 B。现役引用可以从 [好友节点图入口](../platform/turtle_online_graphs.mjs)、[历史原生验证](../tests/native/) 和 [Full 工作流](../.github/workflows/project-checks.yml) 复核。G0/M1 诊断工具 SHA 漂移已登记 TASK-59。历史业务知识继续保留在 [M1–M4 记录](../platform/README.md)、[双人候选](../platform/M2.md)、[双人宿主](../platform/M2-host.md)、[八席宿主](../platform/M3-host.md) 及 [八席负载记录](design/ROOM-LOAD.md)。

## 工程质量契约

维护者可按 [AGENTS.md 中的可选质量检查](../AGENTS.md#可选质量检查)手动运行。现有 CI 和游戏交付流程不调用此入口。统一入口从 Git 对象读取最新目标 BASE 与候选 HEAD，解析规则取候选提交中的配置。工作树和固定观察快照均不参与日常容差计算。目标分支推进时重新集成并验证实际候选。`snapshot <REV>` 全量只读盘点；`pr <BASE> [HEAD]` 始终检查零 LFS 和切片，按改动选择 Lua 或 JS。依赖影响可以跨文件，选中的语言检查其相关源码图。

- 生产 Lua 在两版运行时共有的 5.3 语法范围上做 AST 分析。圈复杂度为 1 加条件分支、循环和 `and/or` 判定数，初始化块、命名、匿名及嵌套函数分别计算。新逻辑模块 ≤1,000 物理行，新函数 ≤15。已有超标项以 `max(BASE, 门槛)` 约束，下降后以新 BASE 收紧。函数跨度、文件字节和 Fan-in/Fan-out 用于报告。
- 禁止新增越层边、循环内部边、未解析导入和静态告警。Lua 告警覆盖未知全局、动态模块目标及语法。JS 工具测量物理行并检查静态 ES import/export、字面量动态 import 和 require 的仓库路径。既有模拟器引用测试夹具的收敛归入 TASK-59。由运行时路径加载的固定 MCP 和模拟器用现有工具链检查。
- 预算按 Git 增删合计及生产文件数统计，含平台、构建、生成逻辑及工作流，文件迁移按删加计。美术、文档与测试分别报告。切片例外不豁免复杂度、边界、缺失引用或零 LFS。规则配置、质量实现与解析器锁变更需要正负对照和独立审查。
- 采用 STH 验证过的 AST、SCC 和 Git 增量比对思路。实现由 SAP 维护，固定 MIT 依赖 `luaparse@0.3.1` 与 `acorn@8.15.0`，和原生构建使用的固定 MCP 隔离安装。保留现有双 Lua 行为、设计合同、目录 ID 核对和 GIL 资源预算。测试的有效断言不应用生产阈值。

[首次观察快照](architecture-baseline.json) 绑定 `964686d1eabfd9d239ae192483879b2e30be08dc`、测量脚本摘要及解析器版本。它记录 62 个 Lua、27 个 JS，两个档位均有一组历史 SCC（Turtle catalog/shop/tier1）。首次观察文件只读，后续测量写隔离目录。

原生验证先用固定 MCP 构建和读回，再用 `check-quality.mjs native <候选目录> [HEAD]` 对同一份 BUILD/GIL 校验提交、树、摘要及预算。专项红线为单组 ≤960 控件、容器 ≤48 子节点、单 Lua ≤320,000 B、总 Lua ≤800,000 B、GIL ≤4 MiB。并行合入的 [PR #117](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/117) 将 v3 上游构建器上限调整为 960 控件与 5 MiB。本专项控件数与 v3 对齐，继续单独校验 4 MiB 的 GIL 预算。两档候选的原生读回与预算验收由 TASK-60 跟踪。双档模拟器与官方客户端验收独立记录。

## 资产成本与知识沉淀

禁止 Git LFS。小体积官方主图、结构化数据和锚点留普通 Git。大型不可再生母版存 GitHub Releases 或外部对象存储，仓库保留来源、版本、摘要和再现说明。过程截图、日志与构建物写入忽略的 `build/evidence/` 或外部隔离证据目录。冻结证据与已引用的图像保留。

首次观察时 Git 对象包为 54.26 MiB，提交树零 LFS。`docs/` 共 28,924,994 B，证据 17,891,634 B，设计 5,969,153 B，媒体 4,980,563 B，其余为说明和规格。自 `5cfd2c9` 增长 42,291 B，均为 Markdown、HTML 与 JSON。抽查较大美术和模拟器图像仍有发布及设计引用，本轮无删除项。

Standard / Full 变更把长期契约、设计意图与验收条件写入 [现行设计](design/README.md)、[Living Spec](specs/) 或本架构文档。短期过程证据放隔离目录，PR 记录实际身份和结果，后续工作进入 Backlog。
