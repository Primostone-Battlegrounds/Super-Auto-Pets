# Turtle Pack 原生大厅握手与诊断

## R · 需求

从千星大厅进入好友 1v1 或八人房前，客户端先查询当前权威大厅状态。查询发送 `AP_GameChooseMode` 的 `mode=0`。初次同步要求 `AP_GameLobby` 回执能关联到仍在有效期内的查询。等待期间保留重试和拒绝提示，维持模式、席位和机器人补位规则。

## E · 链路与状态归属

`客户端 Lua → AP_GameChooseMode → _GSTS_AP_GameLobby → AP_GameLobby → 客户端 Lua`。

服务端用在场实体列表认证原生玩家来源。官方试玩 GIA 显示，Lua `ServerSignal` 的来源和事件接收实体均为关卡。直接游玩时，只有平台报告的参与人数与在场名单均为一人，且两个实体均为当前关卡，服务端才将该来源解析为名单中的唯一玩家。房间、匹配和人数不明确的会话继续要求可认证的玩家来源。关卡图保存权威模式和开局者，玩家变量保存本人最近的开局请求序号。开局资格、房间人数及显式补位由服务端判定。查询、拒绝和开局状态使用定向回包。

八人房对关卡来源的人类指令使用相同的单人会话限制，并核对其已分配席位。人类指令的 `flag` 非负。服务器机器人保留关卡来源、私有票据、机器人席位及操作序号校验，内部指令使用负值票据区分。多人 Lua 来源需要能绑定真实交互玩家的原生传输。[Lua ServerSignal](https://haminpants.github.io/miliastra-lua-api/class/ServerSignal.html#SendSignal) · [官方对局人数查询](https://act.mihoyo.com/ys/ugc/tutorial/detail/mhwbqlrw655q)

八人战斗图先在新回合清空图变量中的棋盘与开场字典，再读取当前回合的图变量引用。官方 GIA 曾记录首次工作回执成功，续算因编译后的字典读取和保存引脚未接线而丢失棋盘。GIL 回读检查字典查询、更新和保存的实线连接。官方回归核对首轮续算与结果回执。

## A · 故障处理

无有效回执时继续按客户端的同步节奏重试。丢弃过期、未知、业务字段冲突或已被更新回执取代的查询结果。重试期间仍可接受有效期内的慢回包。原生联机入口缺少传输时保留在大厅并显示原因。无合法在场来源时服务端拒绝操作，并使用节点图日志留下认证结果。引脚、Lua 参数包装及节点图签名须使用同一传输类型。验证 GIL 时按各角色的原生类型编码读取引脚，客户端与服务端的枚举值各自独立。

## S · 诊断合同

| 阶段 | 记录 |
| --- | --- |
| `CLIENT_SEND` | `mode`、`requestId`、发送结果 |
| `SERVER_RECEIVE` | 校验前进入 `_GSTS_AP_GameLobby` 的参数 |
| `SERVER_AUTH` | 事件源、信号来源、在场玩家匹配和拒绝原因 |
| `SERVER_REPLY` | 目标玩家、回包参数和 `requestId` |
| `CLIENT_RECEIVE` | 原始回执、过滤结果和最终 `synced` |

以客户端同一轮查询的非零 `requestId` 关联五段。各端日志通过 Lua `print` 和服务端图的 `f.printString` 独立输出。服务端标签后的数值由相邻节点分别打印。`CLIENT_SEND_RESULT status=invoked` 指 Lua 发送调用顺利返回，平台收包由 `SERVER_RECEIVE` 确认。`CLIENT_RECEIVE_RESULT` 记录处理结果和最终 `synced`。采样覆盖启动前三个请求、每 16 个请求中的一次及正式开局请求。

## O · 官方验证

1. 从当前验收 PR 对应提交的 Project checks 下载候选，核对 `BUILD.json` 中的 `sourceRevision` 和 `SHA256SUMS`，再把 GIL 导入千星编辑器的隔离副本。
2. 沙箱打开【窗口】→【日志】。选择 `_GSTS_AP_GameLobby` 和 `_GSTS_AP_EightRoom`，清空搜索后滚至列表底部，勾选【客户端脚本】，点击【确认选择】。MCP 可订阅相同的日志。新导入后核对图挂载、信号引脚及 `external_lua_file` 中的每份脚本。[编辑器日志订阅](https://act.mihoyo.com/ys/ugc/tutorial/course/detail/mhxmm9r879a6) · [客户端脚本日志](https://act.mihoyo.com/ys/ugc/tutorial/detail/mhbgxf0nynww) · [节点图日志](https://act.mihoyo.com/ys/ugc/tutorial/detail/mhu951iz7wz8)
3. 同一次试玩中等大厅加载，从日志回看最初的 `mode=0` 查询，以同一个 `requestId` 追到 `CLIENT_RECEIVE_RESULT status=accepted synced=true`。若漏订阅启动日志，重新开始试玩或等第 16 个请求。记录好友 1v1 的人数不足提示，再进入八人模式，核对 `mode=8` 回执、七个机器人席位、服务端确认的商店操作和就绪，以及首轮战斗结果。
4. 若停在某一段，保存候选 SHA-256、客户端版本及同次原始日志。`CLIENT_SEND` 后缺入口时核对信号注册与参数绑定。`SERVER_AUTH` 拒绝时核对两个实体引脚及在场匹配。`SERVER_REPLY` 后缺接收时核对目标和客户端监听。接收后仍未同步时检查过滤结果及查询序号。Windows 中国服 7.1 的日志原件在 `%USERPROFILE%\AppData\LocalLow\miHoYo\原神\BeyondLocal\<UID>\Beyond_Debug_Log` 下，取试玩结束后新生成的 `.gia`。[上游 7.1 取证路径](https://github.com/FurinyaWorks/genshin-miliastra-mcp/blob/59c576e41632a6bf6781bbca83a676d0da0374ec/src/playtest_runner.py#L448-L463)

## N · 边界

官方验证使用隔离副本。多人试玩的上传属于后续官方验证。工程构建使用锁定工具链与 `MILIASTRA_ALLOW_LIVE_WRITE=0`。诊断限于大厅请求与回包，遵守原有包体、节点图和列表预算。[官方多人试玩](https://act.mihoyo.com/ys/ugc/tutorial/detail/mh9fj3rudd9q)

## S · 离线验收

分别检查真实大厅图源码执行、客户端 Lua、GIL 的二进制结构与嵌入脚本。Simulator 中注入的回执覆盖客户端行为。官方试玩与多人运行状态须单独记录。[项目 QA](../../QA.md)
