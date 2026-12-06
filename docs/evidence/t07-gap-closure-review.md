# 《小动物自走棋》v4 最终交付补缺工程 — 独立源码与原生运行复审报告（T07）

- **复审分支**：`feat/turtle-v3-miliastra`（基准 commit `5882137` + 未提交补缺工作区）
- **复审角色**：独立 Principal Reviewer（完全隔离上下文，未参与任何实现，未修改任何源码/测试文件）
- **最终裁决**：**`REJECT_WITH_FINDINGS`**

> **裁决摘要**：
> - **T01（原生商店微动效）**：核心实现扎实、6 张 Beyond Simulator 实机录制长条图真实可信且复位干净，但发现 **1 项 P1 跨页残留漏洞**（`turtle_ui.lua:64-86` 在 `reset_juice` 之后无条件调用 `ingest_feedback`）。
> - **T02（原生千星真人联机）**：5 图 / 14 信号 / 8 变量写入链路、大厅未同步拒开与显式机器人补位确认、双客户端私密商店隔离与篡改回执拒收设计到位，但实证检出 **1 项 P0 级致命阻塞缺陷**（GIL 内编译的 5 张服务端节点图采用 `release_data` + `autopets.battle`，而同包内 Lua 客户端 `turtle_online_bridge.lua` 采用 `turtle.catalog` + `turtle.engine`，导致真实千星联机时商店物种/食物语义全面错位且 **35%+ 真机首轮战报触发 `replay_mismatch` 被客户端拒收**）及 **1 项 P1 联机结算按钮卡死缺陷**（服务端模式下结算页主按钮仍显示「再来一局」并调用 `app.restart()`，点击后把玩家困在不可操作的 `shop` 界面）。
> - **T03（PR #66 CI 红项与历史兼容）**：**通过**（零删测试、零跳测、零无依据放宽断言，所有静态控件/静息 `Portrait`/`Layer1..16`/命中框防遮挡约束完好保留）。

---

## 一、阻塞缺陷清单（P0 / P1 — 修复前禁止冻结源码与构建最终 GIL）

### [P0-1] 服务端编译节点图与客户端 `turtle_online_bridge.lua` 线协议物种表与战斗解算器严重分裂（真实千星联机必现商店错乱 + 战报拒收）

- **涉及文件与精确行号**：
  - `platform/turtle_online_graphs.mjs:141-178`（`nativeShop(lua53, lua54, 'release')`、`nativeRoom(..., 'release')`、`nativeBattle(lua53, lua54, parse, 'release')`）
  - `platform/versus_shop_data.lua:6, 16-45`（`profile == "release"` 读取 `src/autopets/release_data.lua` 导出 1..18 宠物码与 1..12 食物码）
  - `platform/m3-battle-opening.mjs:27-45, 73-92`（服务端战斗节点图降级自 `src/autopets/battle.lua` + `release_data`）
  - `platform/turtle_online_bridge.lua:3-4, 20-29, 70-106, 138-141, 204-217`（默认加载 `autopets.turtle.catalog` 构建 1..106 线编码，并使用 `autopets.turtle.engine.resolve` 校验 `AP_DuelReplay` / `AP_RoomReplay`）
  - `scripts/verify-turtle-v4-sim.mjs:60-135`（`queryWireOracle()` 用 `turtle.catalog` + `turtle.engine` 伪造服务端信号夹具，掩盖了 GIL 内真实节点图使用 `release_data` + `autopets.battle` 的不兼容）

- **实证复现与代码事实**：
  1. **线协议 ID 全面错位**：独立运行 Lua 5.3 比对服务端节点图（`release_data`）与客户端桥接（`turtle_online_bridge.build_wire_codec(turtle.catalog)`）：
     - 宠物码 `1`：服务端为 `reed_turtle`（芦纹龟 `1/4`，开战护盾）→ 客户端解码为 `ant`（蚂蚁 `2/2`，亡语加攻血）。
     - 宠物码 `2`：服务端为 `ember_swift`（烟尾雨燕 `2/2`，开战狙击）→ 客户端解码为 `beaver`（河狸 `3/2`，售出技能）。
     - 宠物码 `3`：服务端为 `cottontail_rabbit`（棉尾兔 `2/1`，亡语召唤）→ 客户端解码为 `cricket`（蟋蟀 `1/3`，亡语召唤）。
     - 食物码 `2`：服务端为 `sun_seed`（向阳籽 `+2/+0`）→ 客户端解码为 `honey`（蜂蜜，亡语召唤蜜蜂）。
     - 食物码 `5`：服务端为 `wind_rice`（风露饭 `+2/+2`）→ 客户端解码为 `sleeping_pill`（安眠药，触发阵亡）！
     - 结果：真实千星服开局时，商店展示的是 Turtle 物种/基础攻血与食物说明，而服务端按 `release_data` 结算购买与喂食属性，商店与队伍数值/技能完全牛头不对马嘴。
  2. **真实战报系统性触发 `replay_mismatch`**：独立在 Lua 5.3 上使用服务端真实引擎 `autopets.battle.resolve(..., release_data)` 运行 20 场 1 阶对局（wire codes `1..3`），再送入 `turtle_online_bridge.decode_formation` + `autopets.turtle.engine.resolve(..., turtle.catalog)` 校验：
     ```text
     MISMATCH seed=1:  server(ember_swift vs cottontail_rabbit)=win(1) vs client(beaver vs cricket)=loss(2)
     MISMATCH seed=4:  server(ember_swift vs cottontail_rabbit)=win(1) vs client(beaver vs cricket)=loss(2)
     MISMATCH seed=7:  server(ember_swift vs cottontail_rabbit)=win(1) vs client(beaver vs cricket)=loss(2)
     MISMATCH seed=10: server(ember_swift vs cottontail_rabbit)=win(1) vs client(beaver vs cricket)=loss(2)
     MISMATCH seed=13: server(ember_swift vs cottontail_rabbit)=win(1) vs client(beaver vs cricket)=loss(2)
     TOTAL: 7/20 battles REJECTED with replay_mismatch on real server graphs!
     ```
     仅 1 阶 1v1 就有 **35%（7/20）的真实服务端战报被客户端判定篡改并拒收**，中高阶多单位对局失配率更高，真实联机下玩家会反复看到「战斗回放校验不一致，已拒收异常结果」且无法播放战报。

- **修复建议（二选一，推荐方案 A）**：
  - **方案 A（最小改动、零破坏现有 5 张已验证节点图，强烈推荐）**：
    1. 将 `autopets.data`、`autopets.release_data`、`autopets.battle` 打包进 `turtle_engine_pkg`，为 `authority == "server"` 建立专用的 **`release` 线协议编解码器 + `autopets.battle.resolve` 校验器**，并在商店 ViewModel / 图鉴展示层将 18 宠 / 12 食 / 5 召唤物映射到对应的 Turtle Pack 贴纸立绘资源，确保商店名称/基础攻血/技能文案、食物效果与 `AP_RoomReplay` / `AP_DuelReplay` 战斗回放与 GIL 内编译的 5 张服务端节点图 **100% 字节级一致、0% 误拒**（同时保留 1..106 编码器供纯 Turtle 协议/扩展使用，并明确标注联机服使用 6 阶 18 宠 12 食核心池的原因）。
  - **方案 B**：为 `turtle_online_graphs.mjs` 编写基于 Turtle Pack 18 宠 / 12 食子集的服务端节点图导出器，并通过自动化双引擎对照测试证明编译后节点图与 `autopets.turtle.engine` 在全部种子上 100% 胜负一致。
  - **同步要求**：更新 `tests/turtle/test_online_bridge.lua` 与 `scripts/verify-turtle-v4-sim.mjs` 的 `queryWireOracle()`，直接针对 GIL 实际内嵌服务端图谱的同一套规则表与解算器执行端到端一致性断言，严禁再使用与编译节点图脱节的夹具。

---

### [P1-1] 服务端联机模式（`authority == "server"`）下结算页主按钮误显「再来一局」且点击触发 `app.restart()` 卡死在无效商店页

- **涉及文件与精确行号**：
  - `platform/turtle_session_adapter.lua:313-330`（`can_next = not player_ended and (not is_server or (ses.mode == "duel" and not snap.continued))`，`can_fast_forward = (not is_server) and ...`，`can_restart = not is_server`）
  - `platform/turtle_ui_overlays.lua:160-161`（未判断 `s.can_restart`，当 `can_next_round` 与 `can_fast_forward` 均为 `false` 时一律渲染为 `"再来一局"`）
  - `platform/turtle_ui.lua:217-226`（点击 `SettlementFront/BtnNextRoundHit` 在 `else` 分支无条件调用 `app.restart()`）
  - `platform/turtle_client_state.lua:66-89`（`restart()` 复用带 `online_bridge` 的 `opts` 调用 `start_mode()`，强制切回 `self.screen = "shop"`）
  - 实拍佐证：`docs/evidence/golden-ui/sim-settlement-1600x900.png`（八人吃鸡终局结算页中间绿色主按钮即显示为「再来一局」，此时 `s.can_restart` 实为 `false`）。

- **复现路径**：
  1. 在 `authority == "server"` 的八人吃鸡模式中，第 1 轮战斗结束进入结算页（`phase == "settlement"`, `player_ended == false`）。由于服务端自动推进轮次，`can_next_round = false`, `can_fast_forward = false`, `can_restart = false`。
  2. 结算页绿色主按钮仍显示「再来一局」；在终局结算页（`phase == "ended"`）同样显示「再来一局」。
  3. 玩家点击该按钮 → 触发 `app.restart()` → `start_mode("room", {online_bridge = bridge, require_online = true})` → 清空 `last_settlement` 并强行跳转 `screen = "shop"`，但服务端此时仍处于 `settlement` 或 `ended` 阶段，玩家被困在所有操作均报 `wrong_phase` 的死商店页。

- **修复建议**：
  - 在 `platform/turtle_ui_overlays.lua:160-162` 区分 `s.can_restart` 与 `s.authority == "server"`：
    - `s.can_next_round` → `"进入下一轮"`（绿）
    - `s.can_fast_forward` → `"快进终局"`（绿）
    - `s.can_restart` → `"再来一局"`（绿）
    - `s.authority == "server" and not s.ended` → `"同步下一轮"`（同步等待服务端推进，点击调用 `app.next_round()` / `bridge.sync(false)` 而非 `restart()`）
    - `s.authority == "server" and s.ended` → `"返回大厅"`（或置灰禁用并引导使用千星房间重开），点击调用 `app.return_to_lobby()` 而非 `app.restart()`。
  - 在 `platform/turtle_ui.lua:217-226` 同步守护 `can_restart`，禁止 `authority == "server"` 走 `app.restart()`。

---

### [P1-2] `turtle_ui.lua` 切页清场顺序错误：非商店页反馈事件在 `reset_juice` 之后注入 `turtle_shop_juice`，导致切回商店时播放陈旧错误动效

- **涉及文件与精确行号**：
  - `platform/turtle_ui.lua:26-38`（`play_feedback_sounds()`）
  - `platform/turtle_ui.lua:64-66`（`if scr ~= "shop" then ui_shop.reset_juice(pool, stage) end`）
  - `platform/turtle_ui.lua:86`（`play_feedback_sounds()` 在 `reset_juice` 之后无条件执行 `ui_shop.ingest_feedback(...)`）
  - `platform/turtle_ui_shop.lua:393`（切回商店 `render()` 时检测到 `M.has_active_juice()` 即刻执行 `tick_juice(..., 0)`）

- **复现路径**：
  1. 玩家位于 `battle` / `settlement` / `lobby`（即 `scr ~= "shop"`），触发任意反馈事件（例如 `turtle_ui_online.lua:109` 触发 `app.report_online_error`、`sync_server_state("disconnected")`、大厅点击无效「继续对局」、或设置页错误）。
  2. `refresh_all()` 先在第 65 行调用 `ui_shop.reset_juice(pool, stage)`，随后在第 86 行调用 `play_feedback_sounds()` → `ui_shop.ingest_feedback(evs, ...)` 将一条 `error` 轨道写入 `sj`（`clock = 0`）。
  3. 非 `shop` 页期间 `OnUpdate` 不会推进 `sj`，该轨道长期滞留；一旦玩家之后回到 `shop` 页，`ui_shop.render` 第 393 行会立刻引爆此前页面遗留的 `ToastBar` 红底抖动与旧错误动效。

- **修复建议**：
  - 将 `scr` 传入 `play_feedback_sounds(scr)`：仅当 `scr == "shop"` 时调用 `ui_shop.ingest_feedback(...)`；当 `scr ~= "shop"` 时仅从 `evs` 中通过 `shop_juice.sound_for_event` 选取最高优先级音效播放（或消费后不入队视觉轨道），彻底杜绝跨页动效泄漏。

---

### 非阻塞 P2 观察项（建议随上述修复一并完善）

- **[P2-1] `platform/turtle_shop_controller.lua:120-128, 171-175`**：在 `authority == "server"` 异步发送操作时，`after_snap` 在服务端回包前仍等于 `before_snap`；冻结操作 `emit_action_feedback` 读取 `after_snap` 的旧 `frozen` 状态，导致对未冻结货位点「冻结」时乐观提示误报「已解冻 …」。建议异步模式下按 `cmd.frozen` 或对 `before_snap` 取反计算乐观冻结文案。

---

## 二、逐项复审核对证据

### 1. T01 · 原生 GIL 商店微动效复审

| 核对项 | 查证位置与证据 | 结论 |
|---|---|---|
| `turtle_shop_juice` 打包进 `uiModules` | `platform/turtle-native.mjs:55-62`（第 57 行 `'turtle_shop_juice'` 打入 `turtle_client_pkg`） | 通过 |
| 消费 `ui_feedback_events`、推进 `dt`、驱动父容器 `set_pose`、视觉高亮与去重音频 | `turtle_ui.lua:29-37, 368-371`；`turtle_ui_shop.lua:40-48, 65-119, 121-194`；`turtle_shop_juice.lua:38-129, 325-346`（按 `ev.seq` 去重 + `SOUND_PRIORITY` 选单音）；`turtle_ui_common.lua:279-283, 313`（80ms 音频节流） | 通过 |
| 切页 / `OnDisable` / `OnDestroy` / 快速连击 | `OnDisable`（`turtle_ui.lua:342-347`）与 `OnDestroy`（`385-396`）均调用 `ui_shop.reset_juice`；快速连击与卖宠幽灵槽（13 槽池至多 12 占 + 1 幽灵）处理正确；**但 `turtle_ui.lua:64-86` 存在跨页后置入队漏洞（见 [P1-2]）** | **不通过（P1-2）** |
| Lua 模块行数 `<= 400` & 控件数 `<= 850` | 全部 T01/T02 修改与新增 Lua 均 `<= 400` 行：`turtle_shop_juice.lua` 381、`turtle_ui_shop.lua` 396、`turtle_ui.lua` 396、`turtle_ui_overlays.lua` 303、`turtle_client_state.lua` 392、`turtle_online_bridge.lua` 377、`turtle_session_adapter.lua` 364、`turtle_ui_online.lua` 177（注：既有未修改的 `turtle_portrait_renderer.lua` 为 624 行）；控件数 `849 / 850`（`sim-shop-juice-receipt.json:5`、`v4-sim-3modes-receipt.json:3`） | 通过 |
| Beyond Simulator 实机长条图亲眼审阅 | 已使用 `read_file` 逐一查验 `strip-buy.png`、`strip-freeze.png`、`strip-reroll.png`、`strip-feed.png`、`strip-swap.png`、`strip-sell.png` 与 `sim-shop-juice-receipt.json`：100% 为 Beyond Simulator 原生 `renderPaintPng` 渲染（绝非 Pillow 假绘），6 组动作（落地压扁回弹、冰蓝冻结微倾、冻结保稳+未冻结错峰波浪刷新、双次咀嚼、双槽弧线换位、售出幽灵上浮淡出）视觉清晰可见，末帧复位误差 `scale <= 0.00071`、`rot <= 0.03368°`（严格落于 `turtle_portrait_renderer.lua:16-18` 的 `EPS_SCALE=0.001 / EPS_ROT=0.05` 阈值内） | 通过 |

### 2. T02 · 原生千星真人联机复审

| 核对项 | 查证位置与证据 | 结论 |
|---|---|---|
| 5 张节点图 / 14 信号 / 8 自定义变量写入 GIL 且满足 `<3000` 节点与 `<=100` 列表上限 | `platform/turtle_online_graphs.mjs:10-53, 128-199`（5 图：`AP_GameLobby`/`AP_EightRoom`/`AP_EightFight`/`AP_Duel`/`AP_DuelBattle`；14 信号；2 舞台变量 + 6 玩家变量 = 8）；`tests/native/verify-turtle-native.mjs:95-155` 严格执行 `nodeCount < 3000`、`editorCount < 3000`、`gilListAudit <= 100`、`signalLinks` 与 `scene_check_client` 0 错 0 警 | 通过 |
| 大厅 `BtnDuelHit` / `BtnRoomHit` 走 `AP_GameChooseMode`、未同步拒开、显式确认机器人补位 | `turtle_ui.lua:138-150` → `turtle_ui_online.lua:129-162` → `turtle_online_bridge.lua:309-326`；原生环境有 `game.ServerSignal` 时未同步直接返回 `lobby_unsynced` 不静默开本地假房；`room_reason == 3` 首击设 `confirm_fill = true` 不发信号，二击才发 `AP_GameChooseMode(8, true, reqId)` | 通过 |
| `authority` 严格区分、`replay_mismatch` 拒收、私密商店隔离、断线重连 | `turtle_session_adapter.lua:27-31, 47-54, 100-136` 严格区分 `server` / `local_arena` / `local_offline`；`turtle_online_bridge.lua:198-217` 拒收篡改与非法阵型；双客户端私密商店与断线重连在单测及 Simulator 夹具中通过；**但存在 [P0-1] 服务端图谱与客户端协议/解算器分裂 + [P1-1] 结算页主按钮误调 `restart()`** | **不通过（P0-1, P1-1）** |
| 3,000 节点能力边界与 Simulator 信号夹具透明诚实 | `turtle_online_graphs.mjs:55-102` 与 `v4-sim-3modes-receipt.json:5` 明确标注 `release` 子图（18 宠/12 食）及 `beyond_simulator_signal_fixture`，未冒充官方真机联机；但正因客户端未对齐该 18 宠/12 食子图协议而引发 [P0-1] | **需同步修复（P0-1）** |
| 刷新后的 `golden-ui` 截屏视觉抽检 | 已用 `read_file` 亲眼审阅 `sim-lobby-1600x900.png`、`sim-battle-1600x900.png`、`sim-settlement-1600x900.png`：大厅/战斗撞击与 `-1` 跳字/八人冠军结算排版锐利、零截断零重叠，且 `#1 ★ 我 · 冠军 · 2命` 正确高亮无「已淘汰」误显（唯一问题为结算页绿色按钮文案「再来一局」对应 [P1-1]） | 视觉通过（按钮逻辑见 P1-1） |

### 3. T03 · PR #66 CI 红项与历史兼容复审

| 核对项 | 查证位置与证据 | 结论 |
|---|---|---|
| `git diff 5882137 -- tests/native/verify-m1.mjs tests/native/m1-input.lua tests/native/m3-room-input.lua` | `m1-input.lua` 仅补 `GetChild` 与 `path` 字段；`m3-room-input.lua` 仅补 `EnableUpdate` 断言桩；`verify-m1.mjs` 仅修 CRLF 分行（L169）并对 4 帧动画战报中的 `^(Team\|Enemy)[1-5]/Portrait$` 改按 `Field` + `screens` 校验（L190, L208-222），所有静态卡片、静息 `Portrait`、全部 `Portrait/Layer1..16`、画布/舞台边界与 `verifyFrameHitAreas` 防遮挡断言（L150-165, L230）100% 完整保留，无删测/跳测/无依据放宽 | **通过** |
| 历史正式 `v0.6.0` 产品与 `v2.0.0` 冻结设计零破坏 | `git diff 5882137 -- docs/design/revisions/v2.0.0/ platform/product-release.json platform/game-native.mjs platform/m1-ui.mjs platform/m3-room-ui.mjs` 为 **空 diff**；`git diff develop..HEAD -- docs/design/revisions/v2.0.0/ platform/product-release.json` 亦为 **空 diff**（注：`develop..HEAD` 在 `game-native.mjs`/`m1-ui.mjs`/`m3-room-ui.mjs` 上的改动均来自 `5882137` 之前的历史提交 `0cc86bd`~`46723a1`，本次补缺工程未触及） | **通过** |

### 4. 独立 Lua 5.3 / 5.4 双版本测试与工作区洁净度复验

使用 `F:\super auto pets\.tools\bin\lua5.3.exe`（Lua 5.3.6）与 `lua5.4.exe`（Lua 5.4.6）独立实跑全部 4 组测试，均退出码 `0`：

- `tests/turtle/test_shop_juice_wiring.lua`：Lua 5.3 PASS / Lua 5.4 PASS
- `tests/turtle/test_online_bridge.lua`：Lua 5.3 PASS (7/7) / Lua 5.4 PASS (7/7)
- `tests/turtle/test_client_state.lua`：Lua 5.3 PASS (8/8) / Lua 5.4 PASS (8/8)
- `tests/native/juice-runtime.lua`：Lua 5.3 PASS / Lua 5.4 PASS
- 工作区 `.gil` 残留扫描：`Get-ChildItem -Recurse -Filter *.gil` 结果为 **0 个文件**，无临时垃圾文件。

---

## 三、复审结论与准入条件

当前裁决为 **`REJECT_WITH_FINDINGS`**，不准予冻结源码或构建最终交付 GIL。请在修复以下 3 项阻塞缺陷并补充对应回归测试后重新提交复审：

1. **[P0-1]** 消除 GIL 内 5 张服务端编译节点图（`release_data` + `autopets.battle`）与客户端 `turtle_online_bridge.lua`（`turtle.catalog` + `turtle.engine`）之间的线协议物种表与战斗解算器分裂，并在 `test_online_bridge.lua` 与 `verify-turtle-v4-sim.mjs` 中直接以编译节点图同源规则表实测 `0% replay_mismatch`。
2. **[P1-1]** 修复服务端联机模式结算页 `BtnNextRoundHit` 文案与点击逻辑（遵循 `can_restart` / `authority == "server"`，严禁在服务端模式调用 `app.restart()` 把玩家切入死商店页），并刷新 `sim-settlement-*.png`。
3. **[P1-2]** 修复 `turtle_ui.lua:64-86` 中非 `shop` 页面执行 `play_feedback_sounds()` 误向 `turtle_shop_juice` 写入滞留轨道的时序缺陷，并在 `test_shop_juice_wiring.lua` 中补充跨页误差事件回归断言。

---

## 复审二轮终核结论

- **复审轮次**：二轮终核复审（全新隔离上下文，独立查源码、双 Lua 5.3 / 5.4 实跑、实证复现与截屏亲眼查验，未修改任何源码或测试文件）
- **最终裁决**：**`REJECT_STILL_OPEN`**

> **二轮裁决摘要**：
> - 一轮指出的 4 项原缺陷中：**[P1-1]（联机结算主按钮文案与点击不卡死）**、**[P1-2]（切页清场顺序漏洞）** 与 **[P2-1]（服务端异步冻结反报）** 均已**彻底关闭**；**[P0-1]（服务端 `release` 线协议与战斗解算器同源）** 的核心协议/解算/图鉴/战斗渲染链路已对齐，**但二轮深度审计在联机商店卖宠幽灵路径中实证检出 1 项与 P0-1 直接关联的 P1 阻塞级运行时崩溃缺陷 `[P1-3]`**：联机模式（`authority == "server"`，`wire_profile == "release"`）下出售任意一只 `release` 宠物（如 `reed_turtle`）后，下一帧 `OnUpdate` 驱动商店卖宠幽灵动效时必然抛出未捕获 Lua 异常 `missing portrait art: pet:reed_turtle`，导致联机卖宠必崩！
> - 因此本次终核必须驳回（`REJECT_STILL_OPEN`），待补齐 `[P1-3]` 映射与回归用例后即可冻结交付。

### 一、一轮 4 项缺陷逐项闭环核验

| 编号 | 核验项与源码/实证检查 | 二轮状态 |
|---|---|---|
| **[P0-1]**（主体） | `platform/turtle-native.mjs:19-23` 已将 `autopets.data`/`animal_ability`/`release_data`/`battle_receipt`/`battle` 打入 `turtle_engine_pkg`（`306,539 B = 299.4 KB <= 320 KB`）；`platform/turtle_online_bridge.lua:157-161` 默认 `wire_profile = "release"`；独立 Lua 5.3 校验确认 18 宠（`1..18`）/ 5 召唤（`19..23`）/ 12 食（`1..12`）与 `versus_shop_data.lua` / `release_data` 100% 同源，全部 35 项在 `turtle_petpedia.lua:9-25, 135-170` 映射至有效 v4 `art_turtle` 贴纸立绘（`>= 10` 图层且 `counts.all` 保持 `106`），12 食均已补齐 `turtle_ui_common.lua:100-111` `FOOD_TAG`，`scripts/verify-turtle-v4-sim.mjs:60-137` 已改用 `release_data + autopets.battle.resolve` 真值源；独立播放 6 轮覆盖全部 18 宠的 `autopets.battle.resolve` → `turtle_battle_controller` 全部通过；亲眼 `read_file` 核查 `docs/evidence/golden-ui/sim-battle-1600x900.png` 确认 6 只宠物立绘、橙色撞击星芒、`-1`/`-2` 飘字及战报横幅清晰完整无空图。**唯遗留下方 [P1-3] 卖宠幽灵立绘映射断点** | **主体通过，遗留关联缺陷 [P1-3]** |
| **[P1-1]** | `platform/turtle_ui_overlays.lua:160-166`、`platform/turtle_ui.lua:215-225`、`platform/turtle_ui_online.lua:164-169` 完整覆盖三态：`authority == "server"` 终局显「返回大厅」调 `app.return_to_lobby()`；1v1 中局显「确认下一轮」调 `app.next_round()`（发 `AP_DuelRequest(2)`）；八人房中局（或 1v1 已确认后）显「同步下一轮」调 `online_ctl.sync()`（发 `AP_RoomRequest(0)`/`AP_DuelRequest(0)`），绝不调用 `app.restart()`；亲眼 `read_file` 核查 `docs/evidence/golden-ui/sim-settlement-1600x900.png` 确认绿色主按钮已更新为「返回大厅」，玩家行 `#1 ★ 我 · 冠军 · 2命` 高亮与幸存立绘正确无误（非阻塞 P2 体验备注：终局时右侧橙色 `BtnToLobby` 与中间绿色按钮均显示「返回大厅」，文案重复但功能均安全回大厅） | **已彻底关闭** |
| **[P1-2]** | `platform/turtle_ui.lua:26-36, 62-64, 84` 将 `scr` 传入 `play_feedback_sounds(scr)`，仅 `scr == "shop"` 时调用 `ui_shop.ingest_feedback` 写入动效轨道，非商店页仅调只读 `ui_shop.pick_sound(evs)`（`turtle_shop_juice.lua:239-247` / `turtle_ui_shop.lua:136`）播放音效且不向 `sj` 入队；`tests/turtle/test_shop_juice_wiring.lua:367-377` 已补充跨页回归断言并通过双 Lua 验证 | **已彻底关闭** |
| **[P2-1]** | `platform/turtle_client_state.lua:62` 向 `backend` 暴露 `is_server_authoritative()`，`platform/turtle_shop_controller.lua:126-132, 185` 在服务端异步冻结快照未变时按 `cmd.frozen` 或 `not b_item.frozen` 发射「已发送冻结/解冻 … 请求。」且 `kind` 正确，不再反报；`tests/turtle/test_online_bridge.lua:698-702` 已验证 | **已彻底关闭** |

### 二、二轮新检出阻塞缺陷（修复后即可通过终核）

#### [P1-3] 联机服务端模式（`wire_profile == "release"`）下出售任意宠物触发 `OnUpdate` 未捕获 Lua 异常崩溃（卖宠幽灵未走 `RELEASE_ART_MAP` 映射）

- **涉及文件与精确行号**：
  - `platform/turtle_shop_controller.lua:103-108`（`sell` 反馈发射原始物种 ID `item_id = id`，在服务端模式下为 `reed_turtle` / `ember_swift` 等 18 个 `release` ID）
  - `platform/turtle_shop_juice.lua:277-280`（将 `ev.item_id` 原样存入 `state.ghosts[sk] = {item_id = ev.item_id, kind = k}`）
  - `platform/turtle_ui_shop.lua:164`（`pool.place(tag, ghost.item_id, "pet", x, common.COORDS.shop_team_y + 10, ...)` 直接将原始 `release` ID 传入 `PortraitPool`）
  - `platform/turtle_ui_common.lua:163-171`（`make_sticker_lookup(art)` 直接调用 `art.get(id, kind)`，未兜底映射 `petpedia.RELEASE_ART_MAP`）
  - `platform/turtle_portrait_renderer.lua:483-486`（`assert(resolve_layers(...), "missing portrait art: " .. tostring(kind or "default") .. ":" .. tostring(id))` 对 `nil` 立绘直接抛错）

- **实证复现（Lua 5.3 独立实跑）**：
  在 `authority == "server"` 模式下，队内 1 号位持有 1 阶 `reed_turtle`（线码 `1`），执行 `app:sell_pet(1)` → `ui_shop.render` → `ui_shop.ingest_feedback` → `ui_shop.tick_juice(stage, pool, vm1, 0.05)`（即 `OnUpdate` 下一帧）：
  ```text
  SELL_RELEASE_PET_TICK:	false	./platform/turtle_portrait_renderer.lua:483: missing portrait art: pet:reed_turtle
  ```
  由于卖宠是联机备战期高频常规操作，18 种 `release` 宠均不在 `art_turtle.pet` 键空间内，因此**联机模式出售任意一只宠物均会在接下来的 280ms 内每帧炸毁 `OnUpdate`**；此前 `verify-turtle-v4-sim.mjs` 未在联机环节执行卖宠点击而未能暴露此问题。

- **最小修复建议（3~5 行，零超预算）**：
  1. 在 `platform/turtle_ui_common.lua:163-171` 的 `make_sticker_lookup(art)` 中引入 `turtle_petpedia`（`turtle_ui_common.lua` 仅 346 行，属于 `turtle_client_pkg`，可合法 `require("turtle_petpedia")`），当 `art.get(id, kind)` 为 `nil` 时查询 `petpedia.RELEASE_ART_MAP[id]`（取映射后的 `art_id, art_kind` 再调 `art.get`），一次性兜底 `turtle_ui_shop.lua:164` 卖宠/昏厥幽灵以及所有经过 `PortraitPool` 的潜在调用点（同时保持 `turtle_ui_shop.lua` 397 行不超 400 行上限）。
  2. 在 `tests/turtle/test_shop_juice_wiring.lua` 或 `tests/turtle/test_online_bridge.lua` 补充 1 条联机 `release` 宠（如 `reed_turtle`）执行 `sell_pet` + `tick_juice` 完整播完且零报错的回归断言（建议同步在 `verify-turtle-v4-sim.mjs` 联机商店流程补充一次卖宠校验）。

### 三、预算、双 Lua 测试与工作区洁净度终核结果

- **双 Lua 实跑（`lua5.3.exe` & `lua5.4.exe`）**：全部 4 组测试退出码 `0`：
  - `tests/turtle/test_online_bridge.lua`：Lua 5.3 PASS (9/9，含 20 场 `release` 真实对拍) / Lua 5.4 PASS (9/9)
  - `tests/turtle/test_shop_juice_wiring.lua`：Lua 5.3 PASS / Lua 5.4 PASS
  - `tests/turtle/test_client_state.lua`：Lua 5.3 PASS (8/8) / Lua 5.4 PASS (8/8)
  - `tests/native/juice-runtime.lua`：Lua 5.3 PASS / Lua 5.4 PASS
- **硬预算约束**：
  - 全部被修改的 `platform/turtle_*.lua` 均 `<= 400` 行（最大 `turtle_online_bridge.lua` 398 行、`turtle_ui_shop.lua` 397 行、`turtle_ui.lua` 395 行、`turtle_client_state.lua` 393 行、`turtle_shop_juice.lua` 391 行、`turtle_session_adapter.lua` 367 行、`turtle_ui_common.lua` 346 行、`turtle_petpedia.lua` 320 行、`turtle_ui_overlays.lua` 308 行、`turtle_shop_controller.lua` 277 行、`turtle_ui_online.lua` 184 行）。
  - 单脚本体积均 `<= 320 KB`：`turtle_art_pkg` `164.5 KB`、`turtle_engine_pkg` `299.4 KB`、`turtle_client_pkg` `85.8 KB`、`auto_pets_turtle_v3` `15.9 KB`。
  - 总控件数 `849 / 850`，单容器最大子控件 `41 / 48`。
- **仓库洁净度与受保护文件**：
  - `git status -sb` 与全仓 `*.gil` 扫描确认 **0 个遗留 `.gil` 文件**。
  - `docs/design/revisions/v2.0.0/`、`platform/product-release.json`、`platform/game-native.mjs` 相对 `5882137` 与 `HEAD` 均为 **空 diff**。

### 四、最终裁决

- **二轮裁决**：**`REJECT_STILL_OPEN`**
- **准入放行条件**：仅需修复上述 **[P1-3]**（`make_sticker_lookup` 兜底 `RELEASE_ART_MAP` 映射并补 1 条联机卖宠幽灵 `tick_juice` 回归测试，确保不超 400 行 / 320 KB / 850 控件），即可直接进入终态冻结与最终 GIL 构建。

---

## 复审三轮最终放行签章

- **复审轮次**：三轮快速闭环复核（独立查码、精确复现脚本重跑、双 Lua 5.3 / 5.4 验证与打包体积复验，未修改任何源码或测试文件）
- **最终裁决**：**`APPROVE_FOR_FREEZE`**

### `[P1-3]` 闭环核验记录
1. **源码审查**：`platform/turtle_ui_common.lua:4, 171-183`（`355 <= 400` 行）已在 `make_sticker_lookup(art)` 中引入 `turtle_petpedia` 并使用 `petpedia.RELEASE_ART_MAP[id]` 兜底映射 `art_id` 与 `resolved_kind`（同时保持食物/装备 `24L` 与宠物/召唤 `32L` 贴纸预算判定准确）。
2. **回归测试审查**：`tests/turtle/test_shop_juice_wiring.lua:379-394` 已补齐第 11 项 `reed_turtle` 联机卖宠离场幽灵回归断言，覆盖入队、上浮动画、播完隐藏与全槽位零残差复位。
3. **独立实跑验证**：
   - 独立 Lua 5.3 复现脚本（全量 35 项 `release` ID 直查 `make_sticker_lookup` + 真实 `authority == "server"` 联机房 `sell_pet(1)` `reed_turtle` → `ui_shop.tick_juice` 完整播完）：**`SELL_RELEASE_PET_REPRO_FIXED_OK`**（0 异常，完整复位）。
   - `tests/turtle/test_shop_juice_wiring.lua`：Lua 5.3 PASS / Lua 5.4 PASS。
   - `tests/turtle/test_online_bridge.lua`：Lua 5.3 PASS (9/9) / Lua 5.4 PASS (9/9)。
   - 打包体积与控件预算复验：`turtle_art_pkg` `164.5 KB`、`turtle_engine_pkg` `299.4 KB`、`turtle_client_pkg` `86.2 KB`、`auto_pets_turtle_v3` `15.9 KB`（全员 `<= 320 KB`）；控件 `849 / 850`（单容器最大 `41 / 48`）。

> **最终签章结论**：一轮与二轮检出的全部 P0 / P1 / P2 缺陷（`[P0-1]`、`[P1-1]`、`[P1-2]`、`[P1-3]`、`[P2-1]`）均已彻底闭环且无任何新引入缺陷，双 Lua 测试全绿、硬预算全达标、受保护基线零破坏。现正式签发 **`APPROVE_FOR_FREEZE`**，准予冻结源码并构建最终交付 GIL。
