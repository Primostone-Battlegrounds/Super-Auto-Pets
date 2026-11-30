# 《小动物自走棋》（Turtle Pack v4）最终冻结交付总账本

> **交付阶段**：Wave 5 · 最终独游级抛光轮与单一权威冻结 GIL 发布（Build Once, Promote Everywhere）  
> **交付日期**：2026-11-30  
> **安全与契约红线**：全程 `MILIASTRA_ALLOW_LIVE_WRITE=0`，零触碰正式原神存档；冻结提交 `6986c8d` 源码零改动；`docs/design/revisions/v2.0.0/` 与 `v0.6.0` 正式产品契约零变更。

---

## 1. 单一冻结交付身份（Single Frozen Candidate Identity）

以下单一隔离 `.gil` 包为本次最终抛光交付的唯一权威构建产物（临时 `turtle-v4-rc` 目录已彻底清理），双引擎回读检验、5 张千星原生服务端节点图校验、Beyond Simulator 全端三模式视觉/交互验收以及原生 6 动作商店微动效实录均 **100% 绑定并运行于同一份文件（同一路径与同一 SHA-256）**：

| 交付身份属性 | 冻结实测值 | 门禁标准 | 状态 |
| :--- | :--- | :--- | :---: |
| **来源分支与冻结提交** | `feat/turtle-v3-miliastra` @ `6986c8d0c626e1dfdcde4209d4def6f20417b1e7`（`6986c8d`） | 源码冻结不漂移 | **PASS** |
| **冻结 GIL 隔离包路径** | `F:\super auto pets\.tools\sim-scratch\turtle-v4-final-6986c8d\super-auto-pets-turtle-v3.gil` | 隔离目录，`ALLOW_LIVE_WRITE=0` | **PASS** |
| **GIL SHA-256** | `c493121d64624f9586998056f2e8c888909c768e9fbbf589716dfdb0e676b620` | `SHA256SUMS` 严格校验 3/3 `OK` | **PASS** |
| **GIL 包体字节数** | **`3,285,323 B`**（`3,208.3 KB` / `3.13 MB`，占官方 20 MB 上限 `15.67%`） | `≤ 4.0 MiB`（官方 `20 MB`） | **PASS** |
| **Pinned MCP 工具版本** | `59c576e41632a6bf6781bbca83a676d0da0374ec` | 与 `platform/setup-tools.sh` 一致 | **PASS** |
| **基础夹具 Fixture SHA-256** | `b8aa63c8e6c5c24964784842329a37adeb60d50c2f56272f6cc512907baf3706` | `editor-2026-10-26-shapes.gil` 校验通过 | **PASS** |
| **单界面总控件数**（`AutoPetsTurtleV3`） | **`849 / 850`**（距官方单组硬限 `1,000` 余量 `151`） | `≤ 850`（官方 `1,000`） | **PASS** |
| **单容器最大子控件数** | **`37 / 48`**（重配 `PortraitPool 11×35L + 2×24L = 433L`，全库 0% 截断） | `≤ 48`（MCP 上限 `60`） | **PASS** |
| **原生服务端节点图 / 信号 / 变量** | **5 张服务端节点图**（均 `< 3,000` 节点 & 列表 `≤ 72 / 100`）· **15 信号**（含 `AP_AudioBgm`）· **9 自定义变量**（2 舞台 + 7 玩家含 `AP_BgmState`） | `< 3,000` 节点 / `≤ 100` 列表 / 信号全绑定 | **PASS** |
| **玩家席位人数配置** | `min: 1, max: 8` | 覆盖单人 / 1v1 / 八人房 | **PASS** |
| **`offPhoneCanvas` 检查** | `undefined`（零手机画布越界） | `undefined` | **PASS** |
| **MCP `scene_check_client`** | **`0 errors / 0 problems`**（0 错 0 警） | `0 errors / 0 warnings` | **PASS** |
| **双运行时 GIL 回读输出** | `TURTLE_READBACK_OK modules=25 client=13 pets=60 rare=1 tokens=7 foods=27 perks=11 art=106 outcome=loss events=14 endMs=1980` | Lua 5.3.6 与 Lua 5.4.6 逐字节一致 | **PASS** |

### 1.1 四脚本多模块体积拆解（总计 `606,345 B` / `592.1 KB`）

| 脚本名 | 角色与挂载方式 | 字节数 | 红线（单脚本 `≤ 320 KB`） | 状态 |
| :--- | :--- | ---: | ---: | :---: |
| `turtle_art_pkg` | 纯库脚本（`controlId = null`，按需 `require()`；含全量 106 项 v4.1 3/4 双眼去独眼怪重制美术与渲染器） | `167,517 B`（`163.6 KB`） | `51.1%` | **PASS** |
| `turtle_engine_pkg` | 纯库脚本（`controlId = null`，按需 `require()`；含 25 核心 Turtle 引擎模块、`pace="comfortable"` 战斗演出与 `release` 联机核心池） | `317,840 B`（`310.4 KB`） | `97.0%` | **PASS** |
| `turtle_client_pkg` | 纯库脚本（`controlId = null`，按需 `require()`；含 `turtle_shop_juice`、`turtle_online_bridge`、`turtle_ui_online`、3 态音控与衍生关键词提示等 13 模块） | `100,495 B`（`98.1 KB`） | `30.7%` | **PASS** |
| `auto_pets_turtle_v3` | **唯一挂根入口脚本**（挂载于 `AutoPetsTurtleV3` 根容器，参数 `seed = 7`，承载真机 `AP_GameLobby` / `AP_AudioBgm` 信号桥接、`EnableUpdate(true)`/`xpcall` 与 `Color.FromRGBA`） | `20,493 B`（`20.0 KB`） | `6.3%` | **PASS** |
| **合计** | 4 脚本原生 `require()` 架构（`0 errors / 0 warnings`） | **`606,345 B`**（`592.1 KB`） | 总量 `≤ 800 KB`（`74.0%`） | **PASS** |

### 1.2 同包内嵌 5 张千星原生权威节点图、15 信号与 9 自定义变量清单

为在千星奇域原生环境中支持真实好友 1v1、八人吃鸡房服务端裁决与服务端 BGM 播放（`10006`《畅舒的行歌》），本次冻结 GIL 已完整写入以下服务端图谱与元数据（均通过 `tests/native/verify-turtle-native.mjs` 的节点数 `< 3,000`、编辑器计数 `< 3,000`、列表长度 `≤ 100` 与 `signalLinks` 引用校验）：

| 服务端节点图（GIL ID） | 节点数 / 编辑器计数 | 列表上限审计 | 职责范围 |
| :--- | :---: | :---: | :--- |
| `_GSTS_AP_GameLobby`（`1073741825`） | `173 / 242` | `max = 1 / 100` | 大厅在场同步、局内开局者选举、模式选择、机器人补位显式确认与 `AP_AudioBgm` 服务端 BGM（`10006`《畅舒的行歌》）开关同步 |
| `_GSTS_AP_EightRoom`（`1073741826`） | `2,108 / 2,965` | `max = 72 / 100` | 八人房私密商店隔离、反重放序列校验、备战倒计时、轮空配对、生命淘汰与断线恢复 |
| `_GSTS_AP_EightFight`（`1073741827`） | `2,052 / 2,679` | `max = 69 / 100` | 八人房权威战斗结算与回放回执分发 |
| `_GSTS_AP_DuelProbe`（`1073741828`，逻辑图 `AP_Duel`） | `1,323 / 1,980` | `max = 41 / 100` | 好友 1v1 双席私密商店隔离、准备锁与回合推进 |
| `_GSTS_AP_DuelBattle`（`1073741829`） | `2,087 / 2,780` | `max = 69 / 100` | 好友 1v1 权威战斗结算与回放回执分发 |

- **15 项原生信号**：`AP_AudioBgm`、`AP_GameChooseMode`、`AP_GameLobby`、`AP_DuelRequest`、`AP_DuelMarket`、`AP_DuelSnapshot`、`AP_DuelReplay`、`AP_DuelFightStart`、`AP_DuelFightCancel`、`AP_RoomRequest`、`AP_RoomView`、`AP_RoomBattle`、`AP_RoomReplay`、`AP_RoomFightWork`、`AP_RoomFightDone`。
- **9 项自定义变量**：
  - 舞台变量（2）：`AP_GameMode`、`AP_RoomTicket`
  - 玩家变量（7）：`AP_readyRound`、`AP_continueRound`、`AP_shopSeat`、`AP_shopRound`、`AP_sequence`、`AP_LobbyRequest`、`AP_BgmState`
- **透明服务端能力边界（`release_exact_parity`）**：受千星原生服务端节点图单图硬限（`< 3,000` 节点、`≤ 100` 列表元素、`≤ 4 MB` GIL 预算）约束，无法将全部 106 项 Turtle Pack 技能内联进单张服务端节点图。因此 5 张服务端图谱承载**完整权威联机生命周期**与 **6 阶核心池（`release`：18 宠 / 12 食 / 5 召唤物）+ `autopets.battle.resolve`**；客户端 `turtle_online_bridge.lua` 默认采用 `wire_profile = "release"`（`release_exact_parity`）并通过 `RELEASE_ART_MAP` 映射到 v4.1 贴纸立绘，实现与编译节点图 **100% 协议/解算同源（20/20 真实对拍 0 误拒）**，同时保留 1..106 Turtle 编解码器与完整 106 项本地单人 Arena 体验。

### 1.3 配套隔离包校验清单（`SHA256SUMS`）

目录：`F:\super auto pets\.tools\sim-scratch\turtle-v4-final-6986c8d\`（`sha256sum --strict -c SHA256SUMS` 实测 **3/3 `OK`**）：

- `super-auto-pets-turtle-v3.gil`：`c493121d64624f9586998056f2e8c888909c768e9fbbf589716dfdb0e676b620`
- `BUILD.json`：`153449985b3c89973afd4fc251afce6ddbe28fad58a2b92681e72a3720ca8ff0`
- `MCP-FIXTURE-LICENSE.txt`：`6d4ab4e8f528a8c9b7384d8b810883c69ff9b9e63b36c28f58f27536bd354812`

### 1.4 最终独游级抛光轮：Owner 真机试玩 10 项痛点全闭环清单

针对 Owner 真机首测提出的全部 10 项体验痛点，本轮已完成端到端专项攻坚并经独立隔离视觉与发布盲审签发 **`9.5 / 10`（`APPROVE_FOR_FINAL_FREEZE`，零阻塞/零抛光缺陷）**：

1. **真机联机同步与渲染稳定性根治**：入口脚本 `auto_pets_turtle_v3` 直通千星原生 `AP_GameLobby` 信号传输 + 心跳重连与未同步点击触发重试；补齐 `EnableUpdate(true)` / `xpcall` 防护与 `Color.FromRGBA` 兼容转换（详见 [`final-polish-code-pace-audit.md`](final-polish-code-pace-audit.md)）。
2. **全量 106 项 3/4 双眼去“独眼怪”重制 + `PortraitPool 11×35L + 2×24L`**：彻底重制全部 21 只独眼怪与暗脸吞眼生物（含 Owner 点名的水獭/河狸/牛/猪/獾等），重配 13 槽池为 `11×35L + 2×24L`（`maxChildren=37/48`）+ Best-Fit 槽位分配，全对局状态 **0% 截断瞎眼**（详见 [`final-polish-visual-audit.md`](final-polish-visual-audit.md)）。
3. **舒适 1× 战斗节奏（`pace="comfortable"`）**：重新校准 1× 战斗节奏与碰撞起手帧（Beyond Simulator 实测首撞 `battleFramesToClash = 119`），可读性与打击感兼得。
4. **服务端原生 BGM + 温暖双声道 SFX 池 + 3 态音频开关**：`_GSTS_AP_GameLobby` 接入官方音乐 `10006`《畅舒的行歌》与 `AP_AudioBgm` 信号；客户端升级经 FFT 听感核验的温暖 2-voice SFX 音效池并支持 **`全部开启 / 仅音效 / 静音`** 3 态切换（详见 [`final-polish-audio-bgm-audit.md`](final-polish-audio-bgm-audit.md)）。
5. **全站统一暖木/羊皮纸绘本 UI（去缝合感）**：彻底统一大厅、商店、战斗、结算、图鉴与浮层的暖木框、暖羊皮纸与交互热区质感，消除“缝合风”断层。
6. **琥珀攻击拳套 `110018` 与金色星币 `105077` 图标体系**：替换全站攻/币图标，提升一眼可读性与手工质感。
7. **图形化结算徽章**：结算界面全面升级为图形化皇冠、5 颗生命红心与回合沙漏徽章。
8. **大厅退出引导与清零死按钮**：新增大厅 `退出游戏` 引导弹窗并隐藏无效 `暂无对局` 死按钮。
9. **对局内「大厅」暂停确认弹窗与安全续玩**：点击对局顶部 `大厅` 弹出暂停确认模态框，保护当前进度并支持返回大厅后一键 `继续对局` 无损恢复。
10. **衍生召唤物 / 衍生食物 / 装备关键词新手提示**：选中/悬停携带衍生效果的单位（含鸽子 `面包屑` 等）时展示清晰新手关键词提示条（实绘见 [`sim-shop-tooltip-1600x900.png`](golden-ui/sim-shop-tooltip-1600x900.png)）。

---

## 2. 同包 Beyond Simulator 全端、三模式与原生 6 动作商店微动效动态取证

### 2.1 全端三模式与双客户端联机信号闭环验收

使用命令 `MILIASTRA_ALLOW_LIVE_WRITE=0 node scripts/verify-turtle-v4-sim.mjs --gil "F:\super auto pets\.tools\sim-scratch\turtle-v4-final-6986c8d\super-auto-pets-turtle-v3.gil"` 直接加载上方单一冻结 GIL，完整回执见 [`docs/evidence/v4-sim-3modes-receipt.json`](v4-sim-3modes-receipt.json)（`gilPath` 精确绑定 `turtle-v4-final-6986c8d\super-auto-pets-turtle-v3.gil`，对应 SHA-256 `c493121d...`）：

- **硬指标核验**：`ok = true`，`controlCount = 849`，`serverWireProfile = "release_exact_parity"`，`serverTransport = "beyond_simulator_signal_fixture"`（诚实标注：Beyond Simulator 不执行千星服务端节点图，联机传输采用与编译图谱 100% 同源的 `release_data + autopets.battle.resolve` 信号夹具驱动双客户端真实 GIL），**0 runtime exceptions**、**0 missing/clipped texts**、**0 overlapping active buttons**、**0 asset warnings**。
- **三模式真实交互闭环（`1600×900` & `1280×720` 全链路点击驱动）**：
  - **单人竞技场（`arena`，`authority = local_arena`）**：**PASS** — 购宠布阵（含活跃卖宠与关键词提示实拍）→ 战斗完整验证 4 项播控（`speed_2x`、`pause`、`step_next`、`skip`）→ 结算 → 推进第 2 轮 → 验证对局内 `大厅` 暂停确认弹窗（`pauseLobbyConfirmVerified`）、大厅 `退出游戏` 引导弹窗（`exitGuideModalVerified`）、`继续对局` 准确恢复（`continueMatchVerified`）、106 项图鉴（含 `1阶` 阶数筛选 + 食物页签）与设置浮层 3 态音频 + `AP_AudioBgm` 信号验证（`threeStateAudioAndBgmSignalVerified`）。
  - **好友 1v1 决斗（`duel`，`authority = server`）**：**PASS** — 验证大厅未同步拒开本地假房（`unsyncedRefusalVerified`）、未同步点击自动重试同步（`unsyncedClickToRetryVerified`）、双客户端独立私密商店隔离（`privateShopIsolationVerified`）、真实客户端上行信号（`AP_GameChooseMode`、`AP_DuelRequest:buy/ready/continue`）、篡改战报拒收（`tamperedReplayRejected`）、真实 `release_exact_parity` 战报通过校验（`genuineReplayVerified`）与权威结算（`authoritativeSettlementVerified`）。
  - **八人吃鸡锦标赛（`room`，`authority = server`，2 真人 + 6 机器人补位）**：**PASS** — 验证机器人补位二次显式确认（`explicitBotFillConfirmVerified`）、双客户端私密商店隔离、八席实时榜单抽屉、真碰撞星芒（舒适 1× 节奏第 `119` 帧触发）、中局「同步下一轮」按钮防误重开（`midMatchSyncCtaVerified`）、断线重连恢复第 2 轮（`reconnectRound2Restored`）、八席终局冠军结算与「返回大厅」安全收敛（`endedReturnToLobbyCtaVerified`）。
- **12 张双分辨率高清实绘证据（均由同一冻结 GIL 生成）**：

| 页面 | PC (`1600×900`) | 移动端 (`1280×720`) | 可见文本数 | 活跃点击区 | 截断 / 重叠 / 资源警 |
| :--- | :--- | :--- | ---: | ---: | :---: |
| 大厅 Lobby | [`sim-lobby-1600x900.png`](golden-ui/sim-lobby-1600x900.png) (`211,207 B`) | [`sim-lobby-1280x720.png`](golden-ui/sim-lobby-1280x720.png) (`156,214 B`) | 10 | 7 | `0 / 0 / 0` |
| 商店 Shop (Arena) | [`sim-shop-1600x900.png`](golden-ui/sim-shop-1600x900.png) (`239,295 B`) | [`sim-shop-1280x720.png`](golden-ui/sim-shop-1280x720.png) (`163,226 B`) | 40 | 15 | `0 / 0 / 0` |
| 商店关键词与卖宠态 | [`sim-shop-tooltip-1600x900.png`](golden-ui/sim-shop-tooltip-1600x900.png) (`258,275 B`) | — | 42 | 15 | `0 / 0 / 0` |
| 设置与 3 态音频浮层 | [`sim-overlays-1600x900.png`](golden-ui/sim-overlays-1600x900.png) (`192,449 B`) | — | 48 | 20 | `0 / 0 / 0` |
| 战斗 Battle (Room) | [`sim-battle-1600x900.png`](golden-ui/sim-battle-1600x900.png) (`206,159 B`) | [`sim-battle-1280x720.png`](golden-ui/sim-battle-1280x720.png) (`139,315 B`) | 31 | 7 | `0 / 0 / 0` |
| 结算 Settlement (Room) | [`sim-settlement-1600x900.png`](golden-ui/sim-settlement-1600x900.png) (`160,546 B`) | [`sim-settlement-1280x720.png`](golden-ui/sim-settlement-1280x720.png) (`116,815 B`) | 8 | 2 | `0 / 0 / 0` |
| 图鉴 Petpedia | [`sim-petpedia-1600x900.png`](golden-ui/sim-petpedia-1600x900.png) (`188,929 B`) | [`sim-petpedia-1280x720.png`](golden-ui/sim-petpedia-1280x720.png) (`140,490 B`) | 21 | 15 | `0 / 0 / 0` |

### 2.2 同包原生 GIL 6 动作商店微动效动态实录（T01 补缺闭环）

使用命令 `MILIASTRA_ALLOW_LIVE_WRITE=0 node scripts/capture-sim-shop-juice.mjs --gil "F:\super auto pets\.tools\sim-scratch\turtle-v4-final-6986c8d\super-auto-pets-turtle-v3.gil"` 直接在 Beyond Simulator 中通过 `OnUpdate(dt = 1/30s)` 录制同一冻结 GIL 的原生 `turtle_shop_juice` + 父容器 `set_pose` 驱动效果，完整回执见 [`docs/evidence/sim-shop-juice/sim-shop-juice-receipt.json`](sim-shop-juice/sim-shop-juice-receipt.json)（总集锦 [`shop-juice-showcase.gif`](sim-shop-juice/shop-juice-showcase.gif)，81 帧 / `1,369,726 B`）：

| 商店动作 | 帧数 | 峰值缩放变化 (`Δscale`) | 峰值倾角 (`Δrot`) | 峰值位移 (`Δoffset`) | 闪光帧 | 末帧复位误差（`scale / rot`） | 6 联帧长条 / GIF 证据 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| 购宠落地 `buy` | 14 | `0.1400` | `3.50°` | `9.00 px` | 1 | `0 / 0°` | [`strip-buy.png`](sim-shop-juice/strip-buy.png) · [`buy.gif`](sim-shop-juice/buy.gif) |
| 冰晶冻结 `freeze` | 12 | `0.0899` | `5.00°` | `0.00 px` | 2 | `0 / 0°` | [`strip-freeze.png`](sim-shop-juice/strip-freeze.png) · [`freeze.gif`](sim-shop-juice/freeze.gif) |
| 错峰刷新 `reroll` | 15 | `0.0598` | `1.99°` | `5.98 px` | 4 | `0.00071 / 0.03368°` | [`strip-reroll.png`](sim-shop-juice/strip-reroll.png) · [`reroll.gif`](sim-shop-juice/reroll.gif) |
| 双次咀嚼 `feed` | 15 | `0.1477` | `6.99°` | `4.92 px` | 2 | `0.00071 / 0.03368°` | [`strip-feed.png`](sim-shop-juice/strip-feed.png) · [`feed.gif`](sim-shop-juice/feed.gif) |
| 弧线换位 `swap` | 12 | `0.0483` | `3.83°` | `22.12 px` | 0 | `0.00071 / 0.03368°` | [`strip-swap.png`](sim-shop-juice/strip-swap.png) · [`swap.gif`](sim-shop-juice/swap.gif) |
| 售出幽灵 `sell` | 13 | `0.4599` | `12.00°` | `17.77 px` | 0 | `0 / 0.03368°` | [`strip-sell.png`](sim-shop-juice/strip-sell.png) · [`sell.gif`](sim-shop-juice/sell.gif) |

- 所有 6 动作末帧复位误差均严格落于渲染器阈值（`EPS_SCALE = 0.001`、`EPS_ROT = 0.05°`）内，且 `test_shop_juice_wiring.lua` 已覆盖跨页零残余与联机 `release` 宠（`reed_turtle`）售出幽灵 `RELEASE_ART_MAP` 映射防崩溃回归。

---

## 3. 全量可执行测试与 CI 门禁回执

### 3.1 核心自动化门禁汇总（均于冻结提交 `6986c8d` 与同一冻结 GIL 实跑通过）

| 门禁套件 | 执行命令 | 实测结果摘要 | 状态 |
| :--- | :--- | :--- | :---: |
| **单一权威 GIL 构建与双回读** | `MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs ... turtle-v4-final-6986c8d` | `3,285,323 B`（`3,208.3 KB ≤ 4 MiB`），`849/850` 控件（`maxChildren=37/48`），4 脚本 `606,345 B`，5 图 / 15 信号 / 9 变量，`scene_check_client` **0 错 0 警**，双 Lua 回读逐字节一致，`SHA256SUMS` 3/3 `OK` | **PASS** |
| **同包全端三模式动态验收** | `node scripts/verify-turtle-v4-sim.mjs --gil ...turtle-v4-final-6986c8d\super-auto-pets-turtle-v3.gil` | `ok=true`，12 张双端/浮层/提示图 0 异常 / 0 截断 / 0 重叠 / 0 警告；Arena + 1v1 + 8 人房、3 态音频 + `AP_AudioBgm`、暂停/退出引导与未同步重试全部 `PASS` | **PASS** |
| **同包原生 6 动作微动效实录** | `node scripts/capture-sim-shop-juice.mjs --gil ...turtle-v4-final-6986c8d\super-auto-pets-turtle-v3.gil` | `ok=true`，81 帧总集锦 GIF + 6 动作条/GIF，末帧复位误差全落于 `EPS_SCALE=0.001 / EPS_ROT=0.05°` 内 | **PASS** |
| **全量 64-seed 双运行时总门禁** | `bash scripts/check-turtle.sh` | 冻结 `docs/design/revisions/v2.0.0` 树校验通过；源码依赖纯净性通过；**22 个 `tests/turtle/*.lua` 套件 × 双运行时（Lua 5.4.6 + Lua 5.3.6，共 44 次运行）全部通过**；`tests/native/juice-runtime.lua` 通过；4 个 Node 测试套件 **20/20** 通过；**64 种子规范化状态流 Lua 5.4.6 vs 5.3.6 逐字节一致** → **`SAP_TURTLE_RESULT=passed`** | **PASS** |
| **历史正式规则与 `v0.6.0` 门禁** | `bash scripts/check-rules.sh`（于洁净 `6986c8d` 及文档提交 HEAD 均实跑通过） | `SAP_RULES_REVISION=6986c8d0c626e1dfdcde4209d4def6f20417b1e7`；`backlog doctor` 通过；`design-contract` + `product-release` 9/9 通过；全部 **15 个历史 `tests/*.lua` 套件**在 Lua 5.4.6 与 Lua 5.3.6 双通过 → **`SAP_RULES_RESULT=passed`** | **PASS** |
| **原生千星联机桥接与真机兼容测试** | `lua5.4` / `lua5.3 tests/turtle/test_online_bridge.lua` | **13/13** 用例双运行时全通过（新增真机原生信号 API 绑定、心跳与未同步点击重试、惰性 1v1 挂载与 `AP_AudioBgm`、奖励冻结/超时防卡死、`Color.FromRGBA` 表兼容） | **PASS** |
| **客户端全流程状态机** | `lua5.4` / `lua5.3 tests/turtle/test_client_state.lua` | **9/9** 用例双运行时全通过（新增 `p5a_polish_regressions` 覆盖暂停弹窗、退出引导、衍生提示与 3 态音控） | **PASS** |
| **原生商店微动效接入测试（T01）** | `lua5.4` / `lua5.3 tests/turtle/test_shop_juice_wiring.lua` | 双运行时全通过（含跨页清场防泄漏、音频去重节流、卖宠幽灵槽与联机 `reed_turtle` 离场幽灵回归） | **PASS** |
| **大规模游戏性与生态审计** | `lua5.4 scripts/audit-turtle-balance.lua --deterministic` | **2,049 场标准战** / **3,489 商店回合** / **15,272 次合法操作**；确定性摘要 `digest = cd8ee33a`；`IllegalActions = 0`、`Fuses = 0/0/0/0`、`Invariants = 0/0/0/0/0`（核心规则零改动，与基线一致） | **PASS** |
| **工作区洁净度扫描** | `Get-ChildItem -Recurse -Filter *.gil` | 工作区中残留 `*.gil` 数量为 **`0`** | **PASS** |

### 3.2 `tests/turtle/*.lua` 22 套双运行时明细（均于 `check-turtle.sh` 中跑通 Lua 5.4.6 & Lua 5.3.6）

- 美术与图鉴（4 套）：`test_art_106.lua`（106 项）、`test_art_a.lua`（37 项）、`test_art_b.lua`（31 项）、`test_art_c.lua`（27 食物 + 11 装备）
- 规则与回归（12 套）：`test_engine.lua`（12 项）、`test_shop.lua`（6 项）、`test_t1_t2.lua`（82 项）、`test_t3.lua`（46 项）、`test_t4.lua`（35 项）、`test_t5.lua`（44 项）、`test_t6_foods.lua`、`test_matrix_106.lua`（22/22，106 节点 G01–G15，10/10 字节一致回放）、`test_parity_edges.lua`（106/106 节点、424/424 断言、22/22 边界、0 跳过）、`test_review1_fixes.lua`（17/17）、`test_review2_fixes.lua`（13/13）、`test_multiplayer.lua`（bot/ghost/duel/royale/limit）
- 压力、客户端、微动效与联机（6 套）：`test_combo_fuzz.lua`（500/500 战、54,110 事件、500 回放、0 失败）、`test_stress_audit.lua`（847 战、106/106 节点、0 熔断、0 非法、`digest=447316b8`）、`test_juice.lua`、`test_client_state.lua`（9/9）、`test_shop_juice_wiring.lua`（11 项含跨页与联机卖宠幽灵）、`test_online_bridge.lua`（13/13 含 20 场 `release` 真实对拍、真机原生信号 API 绑定、心跳重试、惰性挂载、`AP_AudioBgm` 与 `Color.FromRGBA`）

### 3.3 Hosted CI（T03 修复）与 `.github/workflows/project-checks.yml` 兼容性审计结论

经逐行核对 [`.github/workflows/project-checks.yml`](../../.github/workflows/project-checks.yml) 与当前冻结提交 `6986c8d`，结论为 **100% 兼容 `ubuntu-latest` CI 流水线，PR #66 红项全部闭环，历史 `v0.6.0` 零破坏**：

1. **T03 Hosted CI 红项定点修复（零删测、零跳测、零无依据放宽断言）**：
   - `tests/native/verify-m1.mjs`：修复 CRLF 跨平台换行切分，并对 4 帧动画战报中的 `^(Team|Enemy)[1-5]/Portrait$` 改按 `Field` + `screens` 校验，100% 保留全部静态卡片、静息 `Portrait`、`Portrait/Layer1..16`、画布边界与 `verifyFrameHitAreas` 防遮挡约束。
   - `tests/native/m1-input.lua`：补齐桩对象 `GetChild` 与 `path` 字段。
   - `tests/native/m3-room-input.lua`：补齐 `EnableUpdate` 断言桩。
2. **`docs/design/revisions/v2.0.0` 与 `v0.6.0` 正式产品基线零破坏**：对 `docs/design/revisions/v2.0.0/`、`platform/product-release.json`、`platform/game-native.mjs`、`platform/game_lobby.ts`、`platform/m1-ui.mjs`、`platform/m3-room-ui.mjs` 为完全空 diff；`check-rules.sh` 在 `6986c8d` 洁净树上输出 `SAP_RULES_RESULT=passed`。
3. **Turtle CI 作业兼容**：`platform/setup-tools.sh` 锁定的 MCP 提交（`59c576e41632a6bf6781bbca83a676d0da0374ec`）与 `tests/native/verify-turtle-native.mjs` 一致；全量 64-seed `check-turtle.sh` 与含 5 服务端节点图 / 15 信号 / 9 变量的 `verify-turtle-native.mjs` + `SHA256SUMS` 均已验证通过。
4. **非阻塞观察项（供后续 CI 增强参考，本次未改 workflow）**：
   - `project-checks.yml` 已验证 `turtle-v3-candidate` 的构建与 `SHA256SUMS`，若主控希望每次 PR 自动留存 `.gil` 产物，可在合并后单独追加 `actions/upload-artifact`。
   - 发起 PR 到 `develop` 时须按 `check-design.mjs pr` 规范在 PR 描述中注明 `Design-Version: v2.0.0` 与对应 `Work-Item: TASK-xx`。

---

## 4. 视觉、美术与动态演出独立盲审总表（全部 7 轮全新隔离上下文评审）

每轮盲审均由独立新会话在**零源码阅读、零过程日志污染**的前提下，直接对照 Steam 原版《Super Auto Pets》（`official-shop.jpg`、`official-battle.jpg`）与项目旧版实绘进行严苛双维度打分：

| 轮次 | 盲审主题 | 权威报告链接 | 综合评分 | 裁决代码 | 关键收口与闭环结果 |
| :---: | :--- | :--- | :---: | :---: | :--- |
| **第 1 轮** | Gate 1 三方向视觉设计选优 | [`t07-gate1-design-selection.md`](t07-gate1-design-selection.md) | **8.20 / 10**（49.2/60） | `APPROVE_FOR_GATE2` | 选定 **Direction B（暖木绘本手作风）** 为主基线，强制融合方案 A 金盾/红心攻血徽章 + 方案 C 暖白贴纸外描边 |
| **第 2 轮** | Gate 2 黄金美术 7 项样板盲审 | [`t07-gate2-art-review.md`](t07-gate2-art-review.md) | **8.76 / 10** | `APPROVE_FOR_106_ROLLOUT` | 7 项样板（Turtle/Camel/Cow/Deer/Cat/Apple/Melon）全员质变，Beyond Simulator 零走样；点名的 `perk.melon` 底部尖突已在全量推广中彻底修复 |
| **第 3 轮** | Gate 2 动态演出与打击感盲审 | [`t07-gate2-juice-review.md`](t07-gate2-juice-review.md) | **8.25 / 10**（Clip 03 `8.8`） | `APPROVE_JUICE_GATE2` | 已 100% 闭环全部 P0/P1/P2 收口抛光（11 项装备飘字中文化、辣椒溅射暖红火弧、白烟后置透明化、飘字缩放上浮曲线、受增益鼓胀脉冲、商店购买挤压拉伸相位修正与刷新波幅放大），详见 [`t05-audio-and-juice.md`](t05-audio-and-juice.md) §5 |
| **第 4 轮** | Gate 2 原生千星 UI 实绘盲审 | [`t07-gate2-native-ui-review.md`](t07-gate2-native-ui-review.md) | **8.3 / 10**（vs 旧版 `2.8`） | `APPROVE_NATIVE_UI` | 已补完 3 项非阻塞 P2 抛光：战斗左右攻血徽章/足影/底栏完全对称校准、全站按钮圆角统一、结算玩家行暖黄高亮 + 补齐结算/图鉴 `1280×720` 双端全 10 图矩阵 |
| **第 5 轮（初审）** | 全量 106 项美术图鉴盲审 | [`t07-full106-art-review.md`](t07-full106-art-review.md) | **8.6 / 10**（vs v3 `5.1`） | `REJECT_WITH_DEFECT_LIST` | 104/106 达标，`perk.melon` 确认修复；精准拦截 2 项 P1（`perk.steak` 破边、`token.zombie_cricket` 与活体撞脸）及 3 项 P2 |
| **第 5 轮（终核）** | 全量 106 项美术 P1 复审终核 | [`t07-full106-art-reverify.md`](t07-full106-art-reverify.md) | **9.1 / 10** | **`APPROVE_FULL_106_ART`** | `perk.steak`、`token.zombie_cricket` 及 4 项微调全部 `PASS`；**全库 106/106 完整暖白贴纸边，0 P0 / 0 P1 / 0 P2 阻塞项**，最终图鉴见 [`docs/media/turtle-v4-atlas.png`](../media/turtle-v4-atlas.png) |
| **第 6 轮（三轮闭环）** | 最终交付三项缺口补齐源码与原生运行复审（T01/T02/T03） | [`t07-gap-closure-review.md`](t07-gap-closure-review.md) | 零阻塞项全闭环 | **`APPROVE_FOR_FREEZE`** | 历经一轮拦截（`[P0-1]` 服务端 `release` 线协议/解算器分裂、`[P1-1]` 联机结算误重开、`[P1-2]` 跨页商店微动效泄漏、`[P2-1]` 异步冻结反报）与二轮深度拦截（`[P1-3]` `release` 宠卖宠幽灵立绘崩溃）后，三轮实跑独立复验全部 5 项彻底关闭、预算与双 Lua 全绿，签发冻结放行 |
| **第 7 轮（最终独游抛光终裁）** | Owner 真机 10 项痛点全闭环视觉与发布独立盲审 | [`final-polish-visual-audit.md`](final-polish-visual-audit.md) · [`final-polish-audio-bgm-audit.md`](final-polish-audio-bgm-audit.md) · [`final-polish-code-pace-audit.md`](final-polish-code-pace-audit.md) | **9.5 / 10** | **`APPROVE_FOR_FINAL_FREEZE`** | 彻底消除 21 只独眼怪与 32L/40L 截断瞎眼、统一暖木/羊皮纸绘本 UI、接入 `10006` 服务端 BGM 与温暖 2-voice SFX + 3 态音控、落地 `110018`/`105077` 图标与图形化结算徽章及暂停/退出/衍生提示闭环，**零阻塞/零抛光缺陷**签发最终冻结发布 |

---

## 5. Skills 诚实执行记录与双阶段视觉闭环索引

- **工具与技能诚实核查**：Gate 0 阶段穷举扫描本机全部全局技能目录（`.agents/skills`、`.codex/skills`、`.codex2/skills`、`.claude`、`.cursor`、`.gemini`、`.hermes`、`agent-skills`），确认本机**未安装** `$distinctive-ai-design` 与 `dream-loop` 的独立 `SKILL.md`，未作任何伪造宣称。
- **等效双阶段视觉闭环执行记录**：显式加载本机已安装的 **`frontend-design`**、**`design-iterator`** 与 **`design-implementation-reviewer`**，严格完成“多方向高区分度设计探索选优 + 锁定目标图纯 2D 原生渲染迭代收敛”全闭环：
  1. **阶段一 · 三方向视觉探索**：[`docs/design/v4-visual-direction.md`](../design/v4-visual-direction.md) + 19 张真实 Chromium 渲染目标图（[`docs/design/targets/`](../design/targets/)：`dir-a-*` 6 张、`dir-b-*` 7 张含图鉴、`dir-c-*` 6 张，覆盖 `1600×900` 与 `1280×720`）。
  2. **阶段二 · 原生千星 UI 三轮收敛**：[`docs/evidence/t03-golden-ui-loop.md`](t03-golden-ui-loop.md)（Round 1 诊断 8 项落差 → Round 2 结构/材质/清零豆腐块 → Round 3 `107102` 暖羊皮纸与冲撞星芒收口，外加 T07 盲审后 3 项对称抛光与全 10 图矩阵）。
  3. **阶段二 · 黄金美术三轮迭代 + 两轮全量 106 项推广**：[`docs/evidence/t04-golden-art-loop.md`](t04-golden-art-loop.md)（Baseline → Round 1 → Round 2 → Round 3 定版 + Beyond Simulator 实绘一致性图 `golden-sim-native.png`），随后全量推广至 106 项（`batch-a-t1-t3.png`、`batch-b-t4-t6-tokens.png`、`batch-c-items.png`、`turtle-v4-atlas.png`），经历 T07 第 5 轮初审拦截 2 项 P1 后完成第 2 轮精修并以 **9.1/10** 终核通过。
  4. **阶段二 · 真实引擎驱动动态演出**：4 段实录 GIF + 4 张 8 帧毫秒时间戳连续分镜图（[`docs/evidence/golden-juice/`](golden-juice/)），并于 T07 盲审后完整执行 P0/P1/P2 三级抛光重录。

---

## 6. 已验证 23 项原生音频 ID 白名单总表

全部 23 个原生音频 ID 均通过 `scripts/bench-turtle-budget.mjs` 交叉校验（100% 存在于官方 `sounds.json` 与 Beyond Simulator `audio-catalog.js` 白名单，零编造 ID），并在 `tests/turtle/test_juice.lua` 中由自动化白名单断言锁定。完整触发时序、抢占优先级与真机听测说明见 [`docs/evidence/t05-audio-and-juice.md`](t05-audio-and-juice.md) 与 [`docs/evidence/turtle-v4-budget-ledger.md`](turtle-v4-budget-ledger.md) §6。

| # | 原生 ID | 精确时长 | 官方分类 | 官方音效名称 | 映射语义钩子（`juice.SOUND_HOOKS`） |
| :-: | ---: | ---: | :--- | :--- | :--- |
| 1 | `50916` | `0.453s` | 界面音效 | `确认按钮_轻` | `buy` / `summon` / `draw` |
| 2 | `50929` | `0.978s` | 界面音效 | `提示性UI_轻_整理背包` | `sell` / `reroll` |
| 3 | `50937` | `0.521s` | 界面音效 | `提示性UI_中_锁定` | `freeze` / `skill` |
| 4 | `50917` | `0.785s` | 界面音效 | `确认按钮_中` | `merge` |
| 5 | `50915` | `0.347s` | 界面音效 | `确认按钮_重` | `level_up` / `victory` |
| 6 | `50882` | `0.151s` | 界面音效 | `按钮点击_轻_卡通_01` | `feed` |
| 7 | `50936` | `0.937s` | 界面音效 | `提示性UI_中_扣血` | `impact` / `hurt` |
| 8 | `51044` | `0.350s` | 操控对象 | `碰撞_通用碰撞_轻_01` | `guard` |
| 9 | `50931` | `0.285s` | 界面音效 | `提示性UI_轻_失败` | `faint` / `defeat` |
| 10 | `50888` | `0.495s` | 界面音效 | `按钮点击_轻_通用_03` | `ui_click`（通用按钮） |
| 11 | `50935` | `0.784s` | 界面音效 | `提示性UI_中_恢复` | `buff` |
| 12 | `50940` | `0.120s` | 界面音效 | `切换_轻_提升_01` | `boost` |
| 13 | `50941` | `0.691s` | 界面音效 | `切换_轻_下降_01` | `debuff` |
| 14 | `50930` | `0.608s` | 界面音效 | `提示性UI_轻_删除` | `discard` |
| 15 | `50942` | `0.404s` | 界面音效 | `切换_轻_选择_01` | `select` |
| 16 | `50864` | `0.294s` | 界面音效 | `取消按钮_轻` | `unfreeze` |
| 17 | `50934` | `0.422s` | 界面音效 | `提示性UI_中_错误_02` | `error` |
| 18 | `40113` | `0.501s` | 战斗 | `战斗_受击_命中_躯体打击…` | `melee_hit` |
| 19 | `51049` | `0.740s` | 操控对象 | `碰撞_通用碰撞_重_01` | `heavy_impact`（`max_loss ≥ 10`） |
| 20 | `40322` | `0.612s` | 战斗 | `战斗_防御_格挡_物理盾牌…` | `shield_block` |
| 21 | `40201` | `1.000s` | 战斗 | `战斗_受击_命中_护盾碎裂_09` | `shield_break` |
| 22 | `40203` | `0.473s` | 战斗 | `战斗_受击_命中_弓箭受击_01` | `snipe` |
| 23 | `51054` | `0.500s` | 操控对象 | `碰撞_金属_轻_01` | `swap` |

---

## 7. 游戏性与平衡分析摘要（规则保真与体验闭环）

完整大规模自动对局审计报告见 [`docs/evidence/t06-gameplay-balance-report.md`](t06-gameplay-balance-report.md)（脚本 [`scripts/audit-turtle-balance.lua`](../../scripts/audit-turtle-balance.lua)）：

- **底层规则 100% 忠于锁定规格**：本轮成品化工程**零改动 `src/autopets/turtle/*.lua` 核心规则与数值**，严格忠于 `docs/design/TURTLE_PACK_SPEC.md` 106 项规格。2,049 场自动战斗（64 单人 Arena + 32 场 1v1 + 24 场八人吃鸡 192 席）实测 0 熔断、0 非法行动、0 属性/槽位/金币越界，单战均耗时 `0.590 ms`（峰值 `5.000 ms`），Arena 平均 10 胜率 `23.4%`、回合金币利用率 `90.8%`。
- **已于 `2420e2e` 闭环修复的 4 项客户端 P1/P2 体验缺陷**：
  1. **食物卡片标签与规格 100% 对齐**：修复 `platform/turtle_ui_common.lua` 中 `FOOD_TAG` 6 处失实数值（`meat_bone`、`canned_food`、`bread_crumbs` 及 3 档 `chocolate_milk`）并补全 `cake`/`bread` 标签。
  2. **11 项装备短标签键名对齐**：将 `PERK_SHORT` 全面更新为 Turtle Pack 真实 11 项装备 ID。
  3. **衍生食物与多奖励可达性补全**：`platform/turtle_ui_shop.lua` 与 `turtle_ui.lua` 新增 `BtnFoodNext` 翻页槽支持操作 `foods[3+]`（蠕虫苹果/鸽子面包屑），并支持多升级奖励 `奖励×N` 计数提示。
  4. **新手提示回显、联机状态与图鉴效率**：`ToastBar` 增加 `4.0s` TTL 自动回落 `beginner_tip`；补齐 1v1 `waiting_opponent` 等待态、八人房淘汰后 `快进终局` 按钮、图鉴宠物分阶筛选（`全阶 / 1阶..6阶`）、全量联机错误码中文化以及战斗父容器 `rotZ` 倾角传递。
- **后续可独立立项评估的 AI 策略优化建议（本次严格未静默改动引擎/Bot）**：
  - T06 审计发现现行 `src/autopets/turtle/bot.lua` 存在“满编后零出售换阵（`sell=0`）、禁止高阶装备覆盖低阶装备、临时 Cupcake 估值过高”盲区，导致离线机器人对局中 T4–T6 出场率偏低；反事实探针已证明同一底层经济赋予出售换阵后覆盖率即可达 **96/106（装备/召唤物/常规食物 100%）**。此外 `run.lua` 裸调用回退木桩与 `mp.new_ghost_pool` 池空单一 `balanced` 流派可在下一迭代独立评审后升级。

---

## 8. 官方客户端 / 真机 / 真人联机剩余待验收清单（严格证据边界）

> **诚信边界声明**：本总账本截至目前的所有 PASS 回执均基于 **本地隔离 GIL 构建（含 5 张千星原生服务端节点图 / 15 信号 / 9 变量编译与结构核验）、Lua 5.3/5.4 双运行时自动化测试、Pinned Miliastra MCP 静态诊断与 Beyond Simulator 离线实绘（联机采用 `release_exact_parity` 信号夹具）**；**不代表也不冒充**官方千星奇域编辑器真机、手机触控、扬声器混音或线上真人联机服节点图执行已通过验收。正式对外发布前，须由真机测试与 Owner 按下表逐项签收：

| 序号 | 待验收项目 | 具体核验动作与通过标准 | 绑定交付物 | 当前状态 |
| :-: | :--- | :--- | :--- | :---: |
| **1** | **官方编辑器导入同一冻结 GIL** | 将 `super-auto-pets-turtle-v3.gil`（先核对 SHA-256 `c493121d64624f9586998056f2e8c888909c768e9fbbf589716dfdb0e676b620`）导入官方千星奇域编辑器，确认 `AutoPetsTurtleV3`（849 控件，`maxChildren=37`）、4 脚本（仅 `auto_pets_turtle_v3` 挂根）与 **5 张服务端节点图 / 15 信号（含 `AP_AudioBgm`）/ 9 自定义变量**零报错编译加载、`require()` 解析正常 | 冻结 GIL 包 | **待官方环境验收** |
| **2** | **PC 与手机真机视觉、眼睛/UI 质感与 1× 舒适节奏** | 在真实 PC 端与主流移动端屏幕实测大厅、商店、战斗、结算、图鉴与暂停/退出弹窗：核验全库 3/4 双眼无独眼怪/无截断瞎眼、暖木羊皮纸统一质感、`110018` 拳套 / `105077` 星币与图形化结算徽章、`pace="comfortable"` 1× 战斗节奏及 6 动作商店微动效流畅度 | 冻结 GIL 包 | **待真机验收** |
| **3** | **真机扬声器服务端 BGM `10006` 与温暖 SFX 听测** | 在真机外放与耳机环境试听服务端 BGM `10006`《畅舒的行歌》与 3 态音频切换（`全部开启 / 仅音效 / 静音`），并复核温暖 2-voice SFX 音效池（[`final-polish-audio-bgm-audit.md`](final-polish-audio-bgm-audit.md)）响度平衡与零刺耳/爆音 | 冻结 GIL 包 + `final-polish-audio-bgm-audit.md` | **待真机验收** |
| **4** | **官方千星服务端好友 1v1 与八席真人联机实测** | 在千星奇域线上/测试房间实测 `AP_GameLobby` 入口直通同步与 5 张服务端节点图驱动的 2 人好友 1v1 / 8 人房间全链路真人联机：核验未同步自动重试、机器人补位二次确认、私密商店隔离、`release` 6 阶核心池买/卖/喂食零 `replay_mismatch`、断线重连恢复与暂停返回大厅续玩 | 冻结 GIL 包 | **待真人联机验收** |
| **5** | **Owner 正式终审与发布授权** | Owner 复核本总账本、各独立盲审报告与上述真机/联机记录，确认 `Design-Version` 与 Backlog 绑定，批准代码合入 `develop`/`main` 并执行正式提审发布 | 本总账本 + PR #66 | **待 Owner 授权** |


---

## 独立终审与冻结放行签章（T07 & Isolated Blind Review · 全新隔离上下文）

- **Gate 3 视觉与成品终审报告**：[`t07-gate3-final-delivery-review.md`](t07-gate3-final-delivery-review.md) → **`APPROVE_FINAL_DELIVERY`**（综合 **9.1 / 10**）
- **Wave 3 补缺三轮独立复审报告**：[`t07-gap-closure-review.md`](t07-gap-closure-review.md) → **`APPROVE_FOR_FREEZE`**（三轮闭环彻底清零 T01/T02/T03 全部阻塞项）
- **Wave 5 最终独游级抛光独立视觉与发布盲审**：**`APPROVE_FOR_FINAL_FREEZE`**（综合 **`9.5 / 10`**，零阻塞/零抛光缺陷；完整解决 Owner 真机 10 项痛点）
- **Wave 5 单一冻结交付一致性**：本次最终冻结交付构建与全链路复验严守 `MILIASTRA_ALLOW_LIVE_WRITE=0` 且零改动任何源码或测试文件，全部实证回执（`BUILD.json`、`SHA256SUMS`、`v4-sim-3modes-receipt.json`、`sim-shop-juice-receipt.json`、64-seed `check-turtle.sh` 与 `check-rules.sh`）严格绑定于提交 `6986c8d0c626e1dfdcde4209d4def6f20417b1e7`（`6986c8d`）及唯一权威 GIL SHA-256 `c493121d64624f9586998056f2e8c888909c768e9fbbf589716dfdb0e676b620`。
