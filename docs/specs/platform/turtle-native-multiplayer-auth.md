# Turtle Pack 原生多人可信身份认证与节奏优化技术规范

## R · 需求与平台根因

官方千星奇域客户端实测 GIA 与官方文档共同证实：客户端 2D Lua UI 脚本不绑定服务端实体，`game.ServerSignal:SendSignal()` 发往服务端节点图时，`signalSourceEntity` 与 `eventSourceEntity` 均指向关卡实体（`stage`）且为全局广播。

- **单人直接游玩（`GameplayMode.Play` 且 `present === 1 && playerCount === 1`）**：可安全回退到唯一在场玩家（已覆盖 `AP_GameChooseMode`、`AP_RoomRequest`、`AP_AudioBgm`、`AP_StageExit`）。
- **多人房间 / 匹配（`present >= 2` 或 `RoomPlay` / `MatchPlay`）**：禁止使用 `present === 1` 回退，且禁止信任客户端自报玩家 ID 或把信号监听直接挂在 `player` 预制体上（广播信号会导致所有玩家图同时触发）。

本规范定义不依赖 `present === 1` 的**服务端签发定向能力令牌 + 无状态私有票据跨图转发**机制，以及同步沉淀的 Phase 1b 原生调度与演出解耦护栏。

## E · 核心机制与状态归属（SSOT）

### 1. 服务端私有变量与定向发证（Path 1 主方案）

| 实体 | 变量名 | `sync` | 作用与安全边界 |
| --- | --- | --- | --- |
| `stage` | `AP_SessionEpoch` | `false` | 单局 31-bit 随机会话纪元，重启/新开关卡自动失效旧令牌 |
| `stage` | `AP_AuthTicket` | `false` | 服务端私有跨图校验票据（`1000..8000000`），**永不下发给客户端，永不写入日志** |
| `player` | `AP_AuthSlot` | `false` | 服务端为每个玩家实体分配的永久槽位编号（`1..15`），断线重连与列表重排不漂移 |
| `player` | `AP_TokA` / `AP_TokB` | `false` | 每位玩家独立的 62-bit 随机能力令牌（两段 `1..2147483646`） |
| `player` | `AP_TokExp` | `false` | 令牌过期时间戳（`now + 3600` 秒），过期后由 `AP_AUTH_PULSE` 自动轮换 |

**定向下发链路**：`_GSTS_AP_GameLobby` 在 `AP_BGM_BOOT`（2s/5s/10s）与 `AP_AUTH_PULSE`（每 3s）定时器中，对每个在场 `player` 通过官方【发送客户端脚本信号】节点（`client:AP_SessionToken`，第 0 引脚 `目标玩家` 绑定唯一 `player` 实体）单独下发 `(tokA, tokB, epoch)`。其他客户端无法窃听他人定向下行信号。

### 2. 全入口统一认证与无状态跨图转发

客户端 Lua 桥接层（`platform/turtle_online_bridge.lua` + `platform/turtle_ui_online.lua`）收到 `AP_SessionToken` 后，将全部 5 个业务入口统一封装为 `AP_AuthAction(tokA, tokB, epoch, kind, p1..p7)` 上行（收到令牌前保留原信号直发，单人直接游玩仍可立即完成首帧握手）：

| `kind` | 业务入口 | 执行方式与防串号编码 | 权限边界 |
| --- | --- | --- | --- |
| `1` | `AP_GameChooseMode` | 打包 `mode = authTicket * 256 + slot * 16 + modeCode` 转发 | `modeCode ∈ {0, 2, 8, 15}`；未授权或非法请求按原规则拒绝 |
| `2` | `AP_DuelRequest` | 校验 `p1 >= 0 && 0 <= p7 <= 3`，打包 `flag = authTicket * 64 + slot * 4 + p7` 转发 | 拦截所有负值内部指令（`-1` 时钟 / `-2` 战报），且 `m2_probe.ts` / `m2_duel_battle.ts` 内部 `-1/-2` 信号同样校验 `flag === -AP_AuthTicket`，防止直发伪造战报 |
| `3` | `AP_RoomRequest` | 校验 `p1 >= 0 && 0 <= p6 <= 3`，打包 `flag = authTicket * 64 + slot * 4 + p6` 转发 | 拦截所有负值机器人票据（`flag < 0`） |
| `4` | `AP_AudioBgm` | 在 `_GSTS_AP_GameLobby` 直接对已认证 `actor` 执行 | 严格限定到发起者本人 BGM，不影响其他玩家 |
| `5` | `AP_StageExit` | 在 `_GSTS_AP_GameLobby` 直接校验并执行 | **多人硬拦截**：`present > 1 || playerCount > 1` 时即使持有效令牌也直接返回 `AUTO_PETS_EXIT blocked_multiplayer` |

**为何采用无状态票据内联打包，而非共享 `stage` 标量**：千星节点图跨图 `sendSignal` 属于异步/队列投递；若采用共享标量（如 `AP_AuthActorGuid`），在发送后立即清零会在接收端运行前被擦除，而在同帧多名玩家并发上报时会相互覆盖导致串号。将 `(authTicket, authSlot, origParam)` 无状态内联编码进单条转发信号的参数中，可保证在任意同步、异步队列、同帧并发与乱序投递下实现零竞态、零串号。

### 3. 备选内核级原生 UI 触发通道（Path 2）

官方文档（`mhn7ko01v3yw.md`）确认 `whenUiControlGroupIsTriggered` 挂在 `player` 预制体上时，仅触发交互的该玩家节点图会收到事件，随后由玩家图转发至关卡图即可获得内核态 `signalSourceEntity === player`。该通道适合作为热键/原生控件级补充验证；完整 2D Lua 棋盘与拖拽交互仍以 Path 1 为主通道。

## A · 平台上限与 Phase 1b 调度/演出资产

### 1. 已核实平台硬限制

- 静态节点图预算：`nodeCount < 3000` 且 `editorCount < 3000`（`get/set` 图变量 = 4w，`for..of` = 20w，有限 `for` = 15w，其余节点 = 1w）；列表元素 `<= 100`。
- 运行时预算：单次事件静默截断约 `900` 节点；每秒执行上限约 `1400/s`。
- 当前 5 张图编译实测（含 TASK-50 完整鉴权）：`_GSTS_AP_GameLobby = 708n/859w`，`_GSTS_AP_EightRoom = 2252n/2989w`，`_GSTS_AP_EightFight = 2114n/2795w`，`_GSTS_AP_DuelProbe = 1360n/2017w`，`_GSTS_AP_DuelBattle = 2087n/2780w`（全量 `< 3000w`）。

### 2. Phase 1b 节奏优化四项护栏与实测收益

1. **后台预热与安全批量步进**：`m3_room.ts` 开店每 tick 推进 4 席位，准备期每 tick 最多推进 5 步机器人操作，单真人开房等待 `0s`、结算等待 `1s`（全真人淘汰 `0s`）。
2. **先锁后算与真人优先**：进战斗前一次性锁定配对、阵容快照与各组随机种子；调度优先推进真人对局并保持多真人公平轮询，战斗规则、随机性与席位名次零变化。
3. **服务端计算与客户端演出解耦**：`turtle_online_bridge.lua` 按回合保存 `snapshots_by_round` 并允许接收迟到回放；`turtle_client_state.lua` 在战斗/结算播放期间不因提前到达的下一轮快照强制切页；`turtle_ui_battle.lua` 改用 UID 级复用池消除每帧 `pool.clear_all()`。
4. **独立单调工作序号**：`m3_room.ts` 将战斗工作序号 `roomWorkSeqAt` 与 `queryGameTimeElapsed()` 解耦，与 `roomSchedAt` 分离存储，保障续帧、超时重试与乱序/重复回执安全。
5. **离线基准对比（`verify-m3-room.mjs` 1–8 真人全矩阵）**：1 真人 16 轮整局时钟 `1,831s -> 643s`（2.85x–3.26x 提速），战斗派发次数 `710 -> 405`，1–8 人所有组合终局名次 100% 比特级一致。

## S · 安全不变式与回归验证

- `tests/native/multiplayer-session-auth.test.mjs`：在统一异步队列多图 VM 中，模拟全部客户端上行信号均以 `signalSourceEntity === stage && eventSourceEntity === stage` 到达，验证：
  - 多人定向发证、过期轮换、旧令牌作废、`AP_AuthTicket` 零日志泄露；
  - 伪造/互换/错纪元/零值令牌、负值内部指令、机器人票据注入、越界 `flag`、伪造跨图票据全部拒收；
  - 2 人好友 1v1 与 3 真人 + 5 AI 八人房在同帧并发交错请求及玩家列表顺序重排（重连模拟）下，席位、商店、冻结标记、序号、回执、战斗回放与个人 BGM 100% 隔离，多人 `AP_StageExit` 持续硬拦截；
  - 真实 Lua 5.3 & 5.4 `turtle_online_bridge.lua` 在收到 `AP_SessionToken` 后全部 5 入口经 `AP_AuthAction` 发送。
- `tests/native/verify-turtle-native.mjs`：GIL 二进制回读校验 `AP_SessionToken` 的 `目标玩家` 实体引脚（2 处发证/刷新节点全接线）、`AP_AuthAction` 的 11 个参数引脚全接线，以及 `scene_check_client` 0 errors / 0 warnings。

## O · 官方客户端与双真人验收清单

本规范严格区分三类状态，禁止以离线或模拟器通过替代官方原生结论：

1. **离线多玩家并发与 GIL 结构验证（已完成）**：`verify-turtle-native.mjs`、`multiplayer-session-auth.test.mjs`、`turtle-lobby.test.mjs`、`verify-m3-room.mjs`、`verify-turtle-v4-sim.mjs` 与 CI 全绿。
2. **单账号官方原生机制验证（状态 1 前置，待在官方千星客户端执行）**：
   - 空白对照探针 `phase2-auth-probe.gil`（同时验证 Path 2 玩家实体 `whenUiControlGroupIsTriggered` 与 Path 1 `client:AP_P2_TokenIssue` 62-bit 令牌正负向用例，无任何 `present==1` 回退）；
   - 正式包 `super-auto-pets-turtle-v3.gil` 在官方客户端开启 `clientScriptLog: true`，核对 `AUTO_PETS_AUTH CLIENT_TOKEN_READY`、`AUTO_PETS_LOBBY SERVER_AUTH token_stage`、BGM 开关、退出关卡以及优化后八人完整对局（明确区分玩家提前淘汰与房间全员终局结算），留存原始 `.gia` 与 `SHA256SUMS`。
3. **真实双真人联机验收（状态 3，待双账号实测）**：
   - 两台/双账号进入同一多人房间，核对各自仅收到本人 `AP_SessionToken` 与定向 `AP_GameLobby` / `AP_DuelMarket` / `AP_RoomView`；
   - 同步并发买卖、冻结、就绪、BGM 切换无串号；任一玩家触发 `AP_StageExit` 被 `blocked_multiplayer` 拦截。
