# Wave 0 根因复盘、控件账本与多控件组可行性审计（W0.1 & W0.2）

> **基线提交**：`9d7bf5b262cc`（`origin/develop`，包含 PR #114 `e220f07` 与 PR #115 `9d7bf5b`）
> **审计范围**：真实源码、原生布局、Beyond Simulator 基线截图（`1600×900` / `1280×720`）及隔离 GIL 多控件组实测。

---

## 1. W0.1 上一轮漏检根因复盘（证据驱动，零推测）

### 1.1 为何生命值图形化未覆盖实时榜单与结算榜单
1. **布局层无行内图标节点**：
   - 实时榜单 `Stage/Overlays/StandingsBody`（`platform/turtle_layout.mjs:429-436`）仅有 2 个多行纯文本框 `ColLeft`、`ColRight`。
   - 结算榜单 `Stage/SettlementFront`（`platform/turtle_layout.mjs:358-364`）仅有 `SelfRowBg` + 2 个多行纯文本框 `RanksLeft`、`RanksRight`。
2. **运行时共享纯文本日志格式化器**：
   - `platform/turtle_ui_overlays.lua:244-255`（`format_standings_pair`）直接拼接 `string.format("%d 命 %d 胜", r.lives or 0, wins)` 与 `"冠军 %d 命"`，同时喂给实时榜单（`:578-581`）与结算榜单（`:305-306`）。
3. **全局仅有一套 5 心池且验收未覆盖**：
   - `Stage/Heart1..5`（`platform/turtle_layout.mjs:481-485`）仅在商店顶栏、战斗左下角与结算顶部条三处互斥复用；`DESIGN.md` 禁系统 Emoji，旧 `920` 预算（已占 `918`）没有空间为 8 行榜单配图标。
   - `scripts/verify-turtle-v4-sim.mjs:725-732` 打开实时榜单后仅正则校验 `/#1/` 与 `/#8/` 便关闭，**从未为实时榜单截屏**；`tests/turtle/test_team_name_display.lua:113` 甚至反向锁定 `"5 命 0 胜"` 字符串。

### 1.2 为何敌方已有部分数据却未完整展示
1. **权威快照中已存在真实敌方字段**：
   - `solo_room`：`src/autopets/turtle/multiplayer.lua:315-347` 下发完整 `seats[i] = {seat, kind, lives, wins, place, active, opponent, ...}`。
   - `friend_duel`：`platform/turtle_online_bridge.lua:582,611-617` 已解包 `opp_lives` 并写入 `seats[opp].lives` 与 `opponent_lives`（服务端未传敌方胜场，`wins` 固定 0）。
   - `arena`：`src/autopets/turtle/run.lua:31-34` 仅有镜像对手单位数组，无对手生命/胜场元数据。
2. **客户端三处丢弃链路**：
   - `platform/turtle_client_state.lua:393-404` 查到 `opp = session_mod.find_seat(snap.seats, me.opponent)` 后，只取 `opp_label` 传给 `battle_ctrl:load()`，直接丢弃 `opp.lives`、`opp.wins`、`opp.place`。
   - `platform/turtle_client_state.lua:787-809`（`battle_frame_view_model`）仅构建己方 `hud`，无任何敌方 HUD 字段。
   - `platform/turtle_ui_battle.lua:530` 将敌方底栏硬编码为单字符串 `"对手 " .. tostring(bvm.opponent_label or "镜像战队")`。
3. **关键生命周期隐患（一并查实）**：
   - `solo_room` 在 `room:request(..., "ready")` 时同步执行 `settle_if_ready()`，立即扣减双方生命与增加胜场；`friend_duel` 收到 `AP_DuelSnapshot(settlement)` 时直接覆盖 `snapshots_by_round[round]`；而 `battle_frame_view_model()` 在战斗播放与回放期间均直读活态 `room_snapshot(ses)` / `ses.run`，导致**第 0 帧提前剧透扣命结果**及**回放/跨轮串台**（已在基线 `sim-battle-1600x900.png` 第 1 轮交战画面亲眼观察到我方血量提前显示 4 颗心！）。

### 1.3 为何上一轮视觉优化未突破原型骨架
1. **预算锁死**：PR #113 将 `PortraitPool` 扩至 `11×44L + 2×24L = 559` 控件，总控件达 `916/920`（`--solo`）与 `918/920`（`--with-friend`），仅剩 2–4 个控件余量。PR #114 只能改色值、微调文字与挪用既有节点（如敌方战位借用商店 `OfferFrame1..5`，`BtnContinue` 借用 `BtnRoomLip`），无法重构背景层次、双材质图标按钮、敌方 HUD 与结构化榜单。
2. **旧设计红线反制质感**：
   - `DESIGN.md` 对深色底板一刀切禁止，迫使所有浮动按钮与底栏退化为米黄/浅白矩形色块（低图底分离）。
   - `Tooltip` 被锁死在顶部天空狭缝 `y = 214`（离下排商品 360px 远且大面积留白）。
   - `tests/native/art-bible-layout.test.mjs` 的防裁切/对比度/不重叠核心测试仅覆盖历史 `gameLayout`，未覆盖当前 `turtleLayout`；`verify-turtle-v4-sim.mjs` 从未断言 `EnemyTag` 且未截屏实时榜单。

---

## 2. W0.2 控件与资源盘点及三波收支账本

### 2.1 基线实测数据（`9d7bf5b262cc`，`--with-friend`）
- **静态控件**：`918 / 920`（`--solo: 916 / 920`），单容器最大直属子节点 `45 / 48`（`PortraitPool/Slot1..11`）。
- **GIL 包体**：`2,569.4 KB`（`2.51 MiB`，对比新预算 `<= 5 MiB` 裕度充裕）。
- **Lua 嵌入总脚本**：`714,687 B / 800,000 B`，其中 `turtle_engine_pkg = 313,103 B / 320,000 B`（仅剩 ~6.9 KB 裕度，须优先把 UI 逻辑放在 `turtle_client_pkg = 185,241 B` 或必要时将 `turtle_petpedia.lua` 移入 `turtle_client_pkg`）。
- **PortraitPool 图元审计（全量 106 项 `art_turtle` 实测）**：
  - 61 宠物 + 7 召唤物：全部 43–44 图层 → **必须保留 11×44L 槽位，零降质**。
  - 27 食物：16–20 图层（最大 **20L**）；11 装备：12–18 图层（最大 **18L**）；离场幽灵：12 图层 → `Slot12..13` 原 24L 中 `Layer21..24` 永不使用，可安全裁剪至 **20L**（回收 **8** 个死控件，零截断）。

### 2.2 隔离 GIL 多客户端 UI 控件组可行性验证（W0.2）
在隔离工作目录（`MILIASTRA_ALLOW_LIVE_WRITE=0`）中向基线 GIL 追加 2 个新 `UIControlGroup`（`AP_ProbeBgGroup` 95 控件 + `AP_ProbeFgGroup` 4 控件，配独立脚本与共享 `require` 模块）：
- **MCP 构建与读回**：成功生成包含 3 个 `UIControlGroup`、合计 **1,018 静态控件**（`919 + 95 + 4`，GIL `2,710,085 B`）的隔离 GIL，`scene_get_client_ui` 无损回读全部三组。
- **MCP 静态校验发现**：`scene_check_client` 严格校验脚本内 `:GetChild()` 必须归属**该脚本自身挂载的 UIControlGroup**，禁止跨组直接 `GetChild`（跨组通信需各自脚本通过信号或共享模块驱动自身节点）。
- **官方客户端验证状态**：`PENDING_OFFICIAL_CLIENT`（Agent 无官方原神客户端实机运行环境）。
- **裁决**：遵循 Owner 规则（“仅模拟器通过或未完成官方客户端验证时，一律视为未完成验证，继续执行单组 `<= 960` 主路径”），**本专项正式交付严格执行单组 `<= 960`（`maxChildren <= 48`）主路径**。

### 2.3 三波单组 `<= 960` 控件收支账本（以 `--with-friend` 为准，`--solo` 恒少 2 个）

| 阶段 | 变更项 | 控件增量 | 累计总数 |
| --- | --- | ---: | ---: |
| **基线** | `origin/develop` (`9d7bf5b`) | — | **918** |
| **Wave 0 回收** | 裁剪 `Slot12..13` 死图层 `21..24` (`-8`)；移除旧双份纯文本排行 (`-6`)；合并重复弹窗遮罩 (`-1`) | **-15** | **903** |
| **Wave 0 新增** | 共享结构化 8 行排行 `Stage/StandingsTable`（1 个扁平 40 子节点容器：每行 `RowText` 含排名+队名与高亮底色 + `Heart` + `Life` + `Trophy` + `Win`；竞技场复用 `Row1Text`） | **+41** | **944** |
| **Wave 1 回收** | 移除商店冗余白色名称条 (`-13`)、食物绿条 (`-2`)、重复阶位底板 (`-2`) | **-17** | **927** |
| **Wave 1 新增** | 播控半透明深色图标按钮 (`+5`)、顶栏圆徽图标按钮 (`+3`)、八人胶囊底板与双图标 (`+3`)、敌方战斗 HUD (`+6`，己方复用 `TopHud` 空闲节点)、宠物食品增益图标（己方 `Team1..5/PerkTag` 替换为 `PerkIcon` 零增量，敌方战斗期复用空闲 `Offer1..5/FreezeIcon` 零增量） | **+17** | **944** |
| **Wave 2 新增** | 双生态战斗背景与牧场小路/远山/树木/灌木/岩石/中缝 (`+10` 净增，复用原 `SceneBg` 12 节点至 22 节点) + 主菜单品牌徽记/庆典彩旗 (`+2`) + 结算「进入下一轮」立体主钮升级 (`+2`) | **+14** | **958**（`--solo: 956`，保留裕度） |

> 最终全量三波落地后单组静态控件严格 `<= 960`（`--with-friend 958` / `--solo 956`），单容器最大直属子节点维持 `45 <= 48`（`Slot1..11`），零动物美术降质。
