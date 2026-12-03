# Turtle 对局生命周期与编译期开关规格

> **决议声明**：公共 8 人在线匹配（原 `AP_EightRoom` / `AP_EightBot` / `AP_EightFight` 节点图与 `AP_Room*` 信号）已**正式取代并停用**，在所有构建中均关闭并裁剪。当前仅保留三条显式业务路径：`arena`、`solo_room`（本地 1 人 + 7 AI，完整 106 项 Turtle 图鉴）以及受单一编译期开关控制的可选 `friend_duel`。

## 编译期配置（单一开关）

由 [`platform/product-release.json`](../../../platform/product-release.json) 与 `scripts/product-release.mjs` 统一驱动功能裁剪与平台人数（同一关卡 GUID）：

| 配置 | CLI 标志 | 平台人数 | 启用模式 | 挂载服务端节点图 |
| --- | --- | --- | --- | --- |
| `friendDuel: false`（默认） | `--solo` / `--formal` | `1..1` | `arena`、`solo_room` | 仅 `AP_GameLobby`（最小基础生命周期：启动标识、BGM、单人退出结算；无联机业务桥/协议） |
| `friendDuel: true` | `--with-friend` / `--delivery` | `1..2` | `arena`、`solo_room`、`friend_duel` | `AP_GameLobby`、`AP_Duel`（`_GSTS_AP_DuelProbe`）、`AP_DuelBattle` |

## 单人模式完全解耦与强隔离（`arena` / `solo_room`）

- `arena`（10 胜异步镜像竞技场）与 `solo_room`（本地 1 人 + 7 AI 八席吃鸡）均在本地完整 Turtle Pack 目录（60 常规宠物 + 1 树懒 + 7 召唤物 + 27 食物 + 11 装备 = 106 项）运行，绝不降级至 18 宠子集。
- 单人模式选择在本地**先于**任何联机桥连接或查询完成；`solo_room` 的 7 名 AI 在玩家商店阶段即完成真实经营，点击「出战!」零倒计时直接进入玩家自身战斗，不播放无关的 AI 互战。
- 一旦进入 `arena` 或 `solo_room`，加载抖动、2 号玩家进出/重连、`present == 2`、待处理好友请求、`STARTING`/`ENDING`、鉴权失败、超时或迟到联机包均**不得**切换、阻塞、覆写或污染当前单人会话；千星基础生命周期（BGM 与退出关卡）保持可用。

## 可选好友 1v1 生命周期（仅 `friendDuel: true`）

大厅节点图（`AP_GameLobby`）持有 `friend_duel` 对局代际与生命周期，玩家可信身份凭证（`AP_SessionToken` / `AP_AuthAction`）在对局之间复用。进入 `friend_duel` 须同时满足：`present == 2 && waiting == 0`、双方显式选择好友 1v1、两名真实参与者身份确认且**双方均确认准备**（首方点击仅标记 `AP_FriendReady=1` 并返回 `reason=10` 等待好友准备，绝不强拉另一方）。

| 阶段 | 进入条件 | 离开条件 |
| --- | --- | --- |
| IDLE | 空闲，或上一局决斗节点图清理完成 | 双方均显式确认准备并通过资格与身份核验，分配下一代编号 |
| STARTING | 双方准备完成并分配代际 | `AP_Duel` 完成席位与首轮商店初始化，或取消，或到达 15 秒期限 |
| RUNNING | 大厅收到本代初始化成功通知 | 自然结束、参与者放弃或断线窗口耗尽 |
| ENDING | 本代不再接受业务操作，清理在途战斗与私有状态 | 战斗节点图确认清理后，大厅释放模式锁并清空双方 `AP_FriendReady` |

决斗命令与客户端快照的回合字段使用 `matchId * 65536 + round` 携带代际（上限 32,767）。客户端挂载与服务端关卡启动打印同一个 `AUTO_PETS_BUILD` 标识，节点图编辑器权重严格低于 3,000。
