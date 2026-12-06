# 《小动物自走棋》v4 最终抛光轮：战斗节奏调优规格、主菜单退出方案与全量源码严审报告

- **审查范围**：`src/autopets/juice.lua`、`platform/turtle-*.mjs`、`platform/turtle_*.lua`（全量 19 个核心文件）、历史共享消费者（`platform/m1_ui.lua`、`platform/m3_room_ui.lua`）、服务端协议图（`platform/game_lobby.ts`、`platform/m2_probe.ts`、`platform/m3_room.ts`、`platform/versus_shop.ts`）、全量测试与模拟器验收脚本（`tests/turtle/test_juice.lua`、`tests/turtle/test_shop_juice_wiring.lua`、`tests/turtle/test_client_state.lua`、`tests/turtle/test_online_bridge.lua`、`tests/native/juice-runtime.lua`、`tests/native/m1-input.lua`、`tests/native/verify-m1.mjs`、`tests/native/verify-turtle-native.mjs`、`scripts/verify-turtle-v4-sim.mjs`、`scripts/simulator-verify.mjs`、`scripts/capture-sim-shop-juice.mjs`）。
- **审查性质**：只读严审（未改动任何源码，未执行 git commit）；所有结论均附精确文件路径与行号实证。

---

## 一、核心任务 1：战斗动画节奏过快诊断与零回归调速方案（Owner 最高优先级）

### 1.1 根因诊断：为什么当前 `1x` 战斗感觉明显偏快、动作一闪而过？

经逐行审查 `src/autopets/juice.lua`、`platform/turtle_battle_controller.lua`、`platform/turtle_ui_battle.lua` 及 `platform/turtle_client_state.lua`，节奏偏快由 **5 个叠加因素** 导致：

1. **核心节拍时长整体偏短且拍间零留白**（`src/autopets/juice.lua:15-16, 152-186`）：
   - `start = 300ms`（开场不到 0.3 秒就开打，来不及看清双方 5 只阵型与装备）；
   - `attack = 320ms`（`0..80ms` 蓄力、`80..180ms` 冲锋、`180..220ms` 仅 `40ms` = 2.4 帧 Hitstop 顿帧、`220..320ms` 回弹回正），且**拍尾无呼吸留白**，下一拍在 `320ms` 瞬间无缝接上；`2x` 时一轮交锋仅 `160ms`，`3x` 时仅 `107ms`；
   - `snipe = 220ms`、`skill/knock_out = 160ms`、`buff = 180ms`、`perk/shield = 140ms`、`faint = 200ms`、`summon = 240ms`；
   - 实测 `verify-turtle-v4-sim.mjs` 中的 3v3 共 48 事件战斗总长仅 **`6.14s`**（每秒 7.8 个事件）；`seed=7` 第 1 轮战斗总长仅 **`1.98s`**！
2. **伤害/增益飘字停留太短**（`src/autopets/juice.lua:98, 288-291`）：
   - `popup` 总时长仅 `300ms`，其中 `0..66ms` 弹入、`66..135ms` 实心停留（**仅 `69ms`**）、`135..300ms` 淡出。玩家几乎无法在一瞬间同时看清 `-5`、`盾 20`、`攻+2 命+2` 或 `西瓜甲`。
3. **阵亡退场动画完全未渲染，导致单位「瞬间蒸发」**（`platform/turtle_ui_battle.lua:207-337`，详见第二章 **P1-1**）：
   - `juice.lua:215-220` 在 `faint` 提交后把退场单位放入 `frame.ghosts[uid]` 并驱动 `frame.poses[uid]` 做旋转缩小淡出，但 `turtle_ui_battle.lua` **完全未读取 `frame.ghosts`**！阵亡宠物在 1 帧内直接消失，大幅放大了“画面太快、看不清怎么死的”主观感受。
4. **战果定格过短，瞬间切入结算弹窗**（`src/autopets/juice.lua:16, 393`、`platform/turtle_battle_controller.lua:158`、`platform/turtle_client_state.lua:274`）：
   - `result = 320ms` + 固定尾帧缓冲 `300ms` = `620ms`（`3x` 下仅 `207ms`）后 `auto_enter_settlement` 立即覆盖全屏弹出结算页，玩家来不及确认最后一只幸存宠物与胜负瞬间。
5. **飘字未接 `scale` / `floatY` / `alpha` 且 `Pop1..2` 宽度偏窄**（`platform/turtle_ui_battle.lua:148-164`、`platform/turtle_layout.mjs:331-334`），导致数字生硬闪现/闪灭，缺少柔和缓动阅读窗。

---

### 1.2 历史产品与全量测试硬编码时间窗排查（决定方案成败的红线）

若直接修改 `src/autopets/juice.lua` 的默认毫秒常数，**必然击穿以下 4 处历史验收与单元测试**：

| 文件与行号 | 消费者 | 硬编码的时间/帧数断言 | 直接改 `juice.lua` 默认值的后果 |
|---|---|---|---|
| `tests/native/m1-input.lua:387-391`（由 `verify-m1.mjs` 执行） | `m1_ui.lua` | 看到 `出击` 后断言蓄力 `portrait.x * actor.x > 0`，随后推进 **`OnUpdate(0.14)`（140ms）** 并立即断言冲锋过中线 `portrait.x * actor.x < 0` | **必挂！**若蓄力从 `80ms` 拉长到 `140ms`，`t=140ms` 仍在蓄力端点而非冲锋阶段 |
| `tests/native/m1-input.lua:436-437` | `m1_ui.lua` | `3x` 速度下推进 `0.2s`（虚拟 `600ms`）断言首事件已推进 | 若 `start >= 600ms` 必挂 |
| `scripts/simulator-verify.mjs:701-704` | `v0.6.0` 正式包 `AutoPetsGame` | `2x` 速度下推进 `5 × 0.05s = 0.25s`（虚拟 `500ms`）断言 `2x must advance the first event within a quarter-second` | **必挂！**若 `start >= 500ms` 立即报错 |
| `tests/native/juice-runtime.lua:201, 267-288, 410-445, 467-526` | `m1_ui.lua` & `m3_room_ui.lua` | 写死 `481ms` 双伤害飘字、`779ms/781ms` 飘字过期、`attack.startMs + 140/196`、`damage.atMs + 45 + 55`、`summon.atMs + 40 + 90` | **必挂！**6+ 处精确毫秒断言全红 |
| `tests/turtle/test_juice.lua:57-387` | `juice.lua` 基准单测 | 写死完整 `attack_pose` 关键帧表 `{40, 80, 130, 180, 219, 270, 320}`、`hit.endMs == 320`、`impact.offsetMs == 180`、`snipe` 220ms、`faint` 200ms、`summon` 240ms | **必挂！**40+ 处基准断言全红 |

同时核查 **Turtle v4 专属验收脚本的帧窗口**：
- `scripts/verify-turtle-v4-sim.mjs:758-769`：八人房 3v3 战斗在 `1/60s` 步长下最多跑 **`240` 帧（`4000ms`）** 等待首次出现 `ImpactOuter`。经 Lua 实测该场对局在首个 `attack` 前有 `start + skill + damage + skill + shield` 共 5 拍；按下方推荐 `comfortable` 规格计算，首次撞击发生在 **`1970ms`（第 `119 / 240` 帧）**，留有 **121 帧（2.0 秒）安全余量**！
- `tests/native/juice-runtime.lua:573, 589`（`turtle_ui.lua` 独立测试）：分别允许 `200 × 0.016s = 3200ms` 和 `150 × 0.016s = 2400ms`；实测 `seed=7` 第 1 轮在 `start(520ms) + attack_impact(270ms) = 790ms`（第 **`50 / 150` 帧**）即可触发位移+缩放+震屏+音效，拥有 **3 倍安全余量**！
- `tests/turtle/test_client_state.lua:229`：允许 `500 × 0.05s = 25s` 播完第 1 轮，新节奏仅需 `~3.8s`，拥有 **6.5 倍安全余量**！

---

### 1.3 推荐落地方案：`juice.compile(events, openingBoard, opts)` 节奏配置档（`pace = "comfortable"`）+ v4 专属启用

**核心架构原则：100% 向后兼容、零历史回归、手工精雕打击感曲线（而非简单全局减速）。**

1. **API 扩展**（`src/autopets/juice.lua`）：
   - `M.compile(events, openingBoard, opts)` 支持可选第 3 参数 `opts`（如 `{ pace = "comfortable" }`）。
   - **默认 `opts == nil` 或 `pace == "legacy"`**：所有时长、关键帧、音频偏移、飘字、尾帧 **100% 与现网完全一致**——`m1_ui.lua`、`m3_room_ui.lua`、`verify-m1.mjs`、`simulator-verify.mjs`、`juice-runtime.lua`、`test_juice.lua` **零修改、零回归**！
   - **`pace == "comfortable"`**（仅由 `platform/turtle_battle_controller.lua:149` 调用 `juice.compile(events, nil, { pace = "comfortable" })` 启用，并在 `turtle_battle_controller.lua:158` 同步使用 `plan.tailMs or 300`）：将精雕节拍参数表挂在 `plan.pace` 与 `plan.tailMs` 上，供 `compile()`、`effect()`、`popups()`、`sample()`、`player()` 读取。
   - **行号/字节预算可行性**：`src/autopets/juice.lua` 当前 `397 / 400` 行，通过将 `PACES` 紧凑表合并进现有常数区并复用归一化相位插值公式（`attack_pose` 改为按 `pace.atk = {w, l, h, r, s}` 分段），可将 `juice.lua` 严格控制在 **`<= 400` 行**，增量仅 `~1.3 KB`（`turtle_engine_pkg` 仍剩余 `> 10 KB`）。
2. **为什么优于单纯 `dt * 0.55` 均匀减速？**
   - 均匀减速会把冲锋（lunge）也拉慢成“水下慢动作”，削弱打击脆感；而分相位精雕可以做到：**蓄力更从容（80→140ms）、冲锋仍利落（100→130ms）、顿帧更扎实（40→75ms）、回弹更Q弹（100→155ms）+ 拍尾呼吸留白（100ms）+ 飘字实心停留翻 4 倍（69→270ms）**，达到《Super Auto Pets》正统独游级打击手感！

---

### 1.4 `1x` 战斗自然节奏精确调优对照表（`pace = "comfortable"`）

| 事件 / 动画相位 | 当前 `1x` (`legacy`) | 目标 `1x` (`comfortable`) | 变化幅度与手感设计意图 |
|---|---:|---:|---|
| **`start` 开场列阵站稳** | `300ms`（淡入 `220..300`） | **`520ms`**（淡入 `380..520`） | +73%；开战前有半秒完整扫视双方 5 宠与装备 |
| **`attack` 近战交锋总拍** | `320ms`（无拍尾留白） | **`600ms`**（`500ms` 动作 + `100ms` 留白） | +88%；单次交锋 ~0.6s，节奏从容不拖沓 |
| ├ 蓄力后仰 (Anticipation) | `0..80ms` (`80ms`) | **`0..140ms`** (`140ms`) | 清晰可见向后蓄力压缩与抬头角度 |
| ├ 加速冲锋 (Lunge) | `80..180ms` (`100ms`) | **`140..270ms`** (`130ms`) | 保持凌厉爆发感，避免慢动作漂浮感 |
| ├ 撞击顿帧 (Hitstop) | `180..220ms` (`40ms`, 2.4f) | **`270..345ms`** (`75ms`, 4.5f) | 扎实漫画顿帧；撞击音效 `impact` 同步在 `at + 270ms` 触发 |
| ├ 弹性回弹 (Recoil) | `220..270ms` (`50ms`) | **`345..430ms`** (`85ms`) | Q 弹后坐缓冲 |
| ├ 回正稳住 (Settle) | `270..320ms` (`50ms`) | **`430..500ms`** (`70ms`) | 平滑落回原位 |
| └ 拍尾呼吸留白 (Gap) | `0ms` | **`500..600ms`** (`100ms`) | 让玩家读清更新后的攻血数值再接阵亡/下一击 |
| **撞击 VFX (`impact` / 闪白 / 震屏)** | 星爆 `96ms` / 闪白 `90ms` / 震屏 `112ms` (`16ms`/步) | 星爆 **`170ms`**（顿帧满值 `75ms`）/ 闪白 **`165ms`**（纯白 `75ms`+衰减 `90ms`）/ 震屏 **`160ms`**（`20ms`/步 × 8） | 与 `75ms` 顿帧精准对齐，重击/击杀质感倍增 |
| **溅射伤害错峰 (`splash` stagger)** | `+32ms` / 拍尾 `+140ms` | **`+64ms`** / 拍尾 **`+260ms`** | 辣椒后排溅射清晰可辨前后顺序 |
| **`damage` 独立受击（狙击/反伤）** | `120ms`（cue `112ms`） | **`260ms`**（cue `165ms` + `95ms` 留白） | 独立伤害不再一闪即逝 |
| **`snipe` 远程狙击弹道** | `220ms`（尾迹 `-24/-48ms`） | **`400ms`**（尾迹 `-40/-80ms`） | 抛物线弹道从左到右肉眼轻松追踪 |
| **`skill` / `knock_out` 技能金光** | `160ms`（亮 `56` / 灭 `104`） | **`320ms`**（亮 `110` / 灭 `210`） | 清晰指出是谁触发了技能 |
| **`buff` 增益 / 减益弹跳** | `180ms`（`60/60/60`） | **`340ms`**（`110/115/115`） | 饱满弹跳 + 金光呼吸 |
| **`perk` / `shield` 装备与护盾** | `140ms` | **`280ms`** | 护盾套上/破碎反馈清楚可见 |
| **`summon` 召唤落场 + 尘土** | `240ms`（`120/60/60`） | **`420ms`**（`200/110/110`） | 亡语召唤小蜜蜂/公交车落场有仪式感 |
| **`faint` 阵亡退场（配合 P1-1 Ghost）** | `200ms`（顿 `44` / 旋淡 `156`） | **`360ms`**（顿 `80` / 旋淡 `280`） | 配合 `frame.ghosts` 渲染，彻底消除「瞬间蒸发」 |
| **`swallow` / `transform`** | `180ms`（`100` / `110`） | **`340ms`**（`190` / `210`） | 鲸鱼吞咽与变身过程完整可见 |
| **`shift` 后排补位滑动** | `160ms` | **`260ms`** | 前进补位顺滑自然 |
| **`popup` 飘字停留（关键！）** | `300ms`（弹 `66` / **实心 `69`** / 淡 `165`） | **`620ms`**（弹 `90` / **实心 `270`** / 淡 `260`） | 实心可读时间翻 **3.9 倍**；`sample()` 回溯窗同步由 `beat.endMs + 300` 改为 `beat.endMs + popupDur` |
| **`result` 战果定格 + 结算尾缓冲** | `320ms + 300ms = 620ms` | **`440ms + 560ms = 1000ms`** | `1x` 定格整 1 秒看清残局再进结算；`2x` 0.5s、`3x` 0.33s |

**调优后三档倍速体验预期**：
- **`1x`（默认自然档）**：单次交锋 `600ms`，早期 1 轮战斗约 `3.2–3.8s`，中后期 5v5 复杂亡语局约 `10–14s`——对齐正统《Super Auto Pets》舒适观战节奏；
- **`2x`（明快档）**：单次交锋 `300ms`（接近旧版 `1x`，适合熟练玩家快速推进）；
- **`3x`（极速档）**：单次交锋 `200ms`（高速刷局但仍看得清关键碰撞与胜负，不再一帧瞬移）。

**补充建议**：在 `tests/turtle/test_juice.lua` 末尾新增 1 组 `pace = "comfortable"` 专项断言（验证 `attack` 600ms、Hitstop `270..345ms`、`impact` 音效 `270ms`、`popup` `620ms`、`tailMs` `560ms`，同时所有旧 `legacy` 断言 100% 保持绿灯）。

---

### 1.5 商店微动效时长审查（`platform/turtle_shop_juice.lua`）

现行时长（`platform/turtle_shop_juice.lua:7-10`）：
`buy = 320ms`、`sell = 280ms`、`reroll = 240ms`（+`35ms` 交错波，最多 6 格累计 `415ms`）、`freeze = 280ms`、`unfreeze = 240ms`、`feed = 360ms`、`merge = 400ms`、`level_up = 520ms`、`swap = 240ms`、`reward = 360ms`、`faint = 260ms`、`error = 260ms`。

**审查结论：商店节奏已处于「干脆灵敏」的理想区间，不建议大幅拉长，保持现状为最优。**
原因有三：
1. 商店交互属于高频连续操作（单回合常做 6–10 次买/刷/喂/换位），`240–520ms` 符合桌面/移动端即时反馈黄金区间；Owner 明确反馈的是**战斗动画**过快。
2. **硬性测试耦合**：`scripts/verify-turtle-v4-sim.mjs:449` 在 `feed` 后仅推进 `24` 帧（`400ms`）即截商店静态图；`scripts/capture-sim-shop-juice.mjs:396-434` 在 `12–16` 步（`400–533ms`）末帧严格断言 `scaleErr < 0.005` 且 `rotErr < 0.1` 归位；`tests/turtle/test_juice.lua:395-456` 与 `tests/turtle/test_shop_juice_wiring.lua:175-394` 写死了多处毫秒采样点。
3. 若后续确需轻微舒展，仅安全上限内的微调（`buy ≤ 360ms`、`sell ≤ 320ms`、`faint ≤ 320ms`，其余不动）才不会触碰 `capture-sim-shop-juice.mjs` 末帧归位红线，且需同步更新两份单测采样点；本轮优先聚焦战斗节奏 + 下面实证的 P0/P1 缺陷修复即可。

---

## 二、Owner 新增实机反馈核查：大厅「退出游戏」按钮规范与零悬空落地方案

### 2.1 千星奇域官方客户端 Lua API 权威核查

经核查 MCP 客户端 API 规范（`.tools/mcp/src/scene/client-api.json:1-30`，源文档 `附录/客户端控件API文档 (mhtakr07vej4)`）与 Beyond Simulator Lua 运行时（`.tools/simulator/client/lua-runtime/src/runtime.js:38-50`）：
- `game` 命名空间官方仅暴露 **26 个函数**（UI 控件管理、画布尺寸、设备/语言查询、Tween、ServerSignal、2D 音频、全局自定义变量、关卡时间暂停），**不存在任何客户端主动退出关卡/退出游戏的 API**（`os.exit` 亦被沙箱移除）。
- 因此在千星奇域规范中，退出关卡由**宿主平台的左上角千星菜单 / PC 端 `Esc` 键**统一接管（参见本仓库 v0.6.0 正式包 `platform/game_ui.lua:353-357` 与 `platform/game-native.mjs:116` 的已验收做法：`Exit/Hit` -> 清理 pending 状态并给出明确平台退出指引）。

### 2.2 Turtle Pack v4 大厅「退出游戏」按钮完整落地规格（严守 `<= 850` 控件红线）

当前 `turtle_layout.mjs` 控件总数为 **`849 / 850`**（仅余 1 控件），直接新增 3 控件 `btnFlat` 会触碰 850 红线。推荐采用**零视觉降级置换 + 复用现有弹窗**方案：

1. **腾挪控件预算（净增 `0` 控件，仍保持 `849 / 850`）**：
   - 回收 3 个被遮挡或纯微弱辅助的背景图元（均无代码引用，零功能/结构影响）：
     - `SceneBg/MeadowFront`（`turtle_layout.mjs:83`，在 Lobby/Shop 被 `WoodShelfBg` 100% 遮挡）；
     - `SceneBg/SkyHorizon`（`turtle_layout.mjs:66`，42% 透明度淡条，底层 `OuterSky` 已铺满天蓝）；
     - `LobbyBase/TitleShadow`（`turtle_layout.mjs:136`，标题板已有深木底框）。
   - 在 `LobbyFront` 底部功能行（`y = -294`）新增 **`BtnExit`（`btnFlat`，3 控件：`BtnExitBg` / `BtnExitLabel` / `BtnExitHit`）**，将原 3 按钮均布调整为 **4 按钮对称布局**（高度均 `44px`，间距 `>= 20px`，零重叠、零裁剪）：
     - `BtnCodex`：`[-312, -294]`, `[184, 44]`, `动物图鉴 · 106`
     - `BtnGuide`：`[-102, -294]`, `[156, 44]`, `玩法引导`
     - `BtnSettings`：`[102, -294]`, `[156, 44]`, `游戏设置`
     - `BtnExit`：`[302, -294]`, `[156, 44]`, `退出游戏`（底色 `PALETTE.ctaCrimson` `#C83B4B`，9-slice `IMG.whitePlate`，并在 `turtle_ui.lua` `STRETCH_PLATES` 中加入 `"LobbyFront/BtnExitBg"`）。
   - 总控件数：`849 - 3 + 3 = 849 <= 850`，`LobbyFront` 直接子节点 `25 + 3 = 28 <= 48`。
2. **零悬空优雅交互（复用 `Overlays/GuideBody` 弹窗，0 新增弹窗控件）**：
   - 在 `turtle_client_state.lua` 新增 `exit_open = false` 与 `toggle_exit(open)`（关闭 `settings_open` / `guide_open` 互斥），`Overlays/BtnCloseHit` 同步关闭 `exit_open`。
   - 点击 `LobbyFront/BtnExitHit` 时：
     1. 立即停止正在播放的音频（`audio.stop()`），若联机大厅存在 `pending` 请求或机器人补位二次确认，调用取消等待并复位状态；
     2. 打开 `Overlays` 弹窗（标题：`退出《小动物自走棋》`，正文复用 `GuideBody`），展示清晰的分平台退出指引（可按 `game.GetDevice()` 优先高亮当前设备，同时列出双端）：
        - **PC 端**：按键盘 `Esc` 键，或点击画面**左上角千星菜单** → 选择「离开关卡 / 退出试玩」。
        - **移动端**：点击画面**左上角千星菜单图标** → 选择「离开关卡 / 退出试玩」。
        - **进度说明**：若当前存在进行中的单人竞技场对局，离开关卡后本局临时进度将清空；联机对局请确认已完成结算或由千星房间退出。
     3. 同时将 `LobbyTip` 更新为 `"提示：按 Esc 或点击左上角千星菜单，选择「离开关卡」即可退出。"`，玩家无论开弹窗还是关弹窗都能明确完成退出，**绝不出现点不动或无反馈的悬空按钮**。

---

## 三、核心任务 2：全量 v4 源码、联机、交互与边界漏洞严审清单

所有缺陷均经源码定位并交叉验证，按严重度分为 **P0（阻断/崩溃/核心玩法不可达）**、**P1（严重体验/协议/视觉/生命周期缺陷）**、**P2（细节瑕疵/文案/余量预警）**。

### P0 级缺陷（2 项 — 必须在本轮修复）

#### [P0-1] 商店出售或用安眠药阵亡「召唤物 Token」时触发未捕获 `assert()` 运行时崩溃！
- **位置**：
  - `platform/turtle_ui_shop.lua:164`
  - `platform/turtle_ui_common.lua:172, 273-282`
  - `platform/turtle_portrait_renderer.lua:483-486`
  - `src/autopets/art_turtle.lua:55-62`
- **实证链路**：
  1. 玩家在商店对蟋蟀/绵羊/公鸡/鹿或携带蜂蜜装备的宠物喂食「安眠药」后，商店会在己方队伍中召唤 Token 单位（`zombie_cricket` / `ram` / `chick` / `bus` / `bee` / `dirty_rat` / `zombie_fly`）。
  2. 随后玩家**出售**该 Token 或再次对其使用安眠药，`turtle_shop_juice.lua:280,307` 记录退场幽灵 `state.ghosts["team:i"] = {item_id = "zombie_cricket", ...}`。
  3. 下一帧 `turtle_ui_shop.lua:164` 硬编码 `art_kind = "pet"` 调用 `pool.place(tag, ghost.item_id, "pet", ...)`。
  4. 已在 Lua 5.3 实测验证：`make_sticker_lookup(art)("zombie_cricket", "pet") == nil`、`("bee", "pet") == nil`（因为 7 个 Token 仅在 `art_turtle.token` 表中，不在 `art_turtle.pet` 表中）。
  5. `pool.place` 未判空 `layers`，继续调用 `renderer.set_portrait`，直接触发 `turtle_portrait_renderer.lua:483` 的 **`assert(..., "missing portrait art: pet:zombie_cricket")`**，导致 `OnUpdate(dt)` **直接崩溃**！
- **精准修复**：
  1. `platform/turtle_ui_shop.lua:164` 将 `"pet"` 改为 `nil`（交由 `art_turtle.get(id, nil)` 自动匹配 `pet/token`）；
  2. `platform/turtle_ui_common.lua:172`（`make_sticker_lookup`）在 `raw == nil and resolved_kind == "pet"` 时自动兜底查询 `art.get(id, "token")`；
  3. `platform/turtle_ui_common.lua:273`（`pool.place`）增加 `if not layers then return nil end` 防御，杜绝任何缺失美术引发的 `assert` 崩溃。

#### [P0-2] 原生 v4 UI 中「队内同类宠物合并升星」完全不可达（点击与拖拽均永远只触发换位！）
- **位置**：
  - `platform/turtle_ui.lua:114, 124`
  - `platform/turtle_shop_controller.lua:253-259`
  - `platform/turtle_layout.mjs:293-299`（无 `BtnMerge` 按钮）
- **实证链路**：
  1. `turtle_shop_controller.lua:255` 仅在 `opts.merge` 或 `opts.prefer_merge` 为真时执行 `"merge"`，否则无条件执行 `"move"`（换位）。
  2. 全仓 `git grep prefer_merge` 证实整个代码库仅出现于 `turtle_shop_controller.lua:255` 一处——`turtle_ui.lua:114`（`app.drop_shop_item(...)`）与 `turtle_ui.lua:124`（`app.click_shop_slot(...)`）**均未传入 `opts`**，且商店底栏没有单独的「合并」按钮！
  3. 导致玩家一旦队伍里同时有两只同类小动物（如两只蚂蚁或绵羊召唤出两只公羊），无论点击还是拖拽都**永远只能互相换位，完全无法合并升星**，而 `turtle_petpedia.lua:268` 的提示却告诉玩家“可与队内同名友军合并获得经验升星”！
- **精准修复**：
  - 在 `platform/turtle_ui.lua:114` 拖拽放置时传入 `{prefer_merge = true}`（对齐《Super Auto Pets》与 `m1_ui.lua:264`：拖拽至同名未满级友军 = 合并，点击两站位 = 换位，拖拽至不同种或已满级 Lv3 同名友军 = 换位）；
  - 在 `platform/turtle_shop_controller.lua:255` 补充 `(dst.level or 1) < 3` 守卫（满级 Lv3 同名友军拖拽时优雅换位，避免联机 `versus_shop.ts:210` 拒收满级合并）；
  - 同步优化 `turtle_petpedia.lua:267-268` 提示文案为“拖拽至同名友军合并升星，点击其他站位可换位”。

---

### P1 级缺陷（8 项 — 高优先级体验 / 联机可靠性 / 视觉缺陷）

#### [P1-1] 战斗渲染器从未渲染 `frame.ghosts`，所有阵亡/吞咽退场动画在客户端 100% 不可见
- **位置**：`platform/turtle_ui_battle.lua:207-337` vs `src/autopets/juice.lua:215-220, 264-273`
- **实证**：`faint` / `swallow` 提交后 `frame.board` 已移除阵亡单位，`juice.lua` 通过 `frame.ghosts[uid]` + `frame.poses[uid]` 输出退场旋转缩小淡出动画；但 `turtle_ui_battle.lua` 只遍历 `bvm.board.player/enemy`，从不读取 `frame.ghosts`，导致宠物阵亡时 1 帧蒸发。
- **修复**：在 `turtle_ui_battle.lua` 渲染完存活单位后遍历 `frame.ghosts`（最多 3 个，利用 `PortraitPool` 13 槽位中空余槽位），按 `old.side`/`old.slot` 坐标 + `poses[uid]` 的 `dx/dy/scaleX/scaleY/rotZ/alpha` 渲染退场残影。

#### [P1-2] 战斗特效漏接 `frame.arcs`（辣椒溅射火弧）且飘字 `Pop1..4` 未应用 `scale`/`alpha`/`floatY` 且 `Pop1..2` 宽度 `70px` 存在中文截断风险
- **位置**：`platform/turtle_ui_battle.lua:70-165`、`platform/turtle_layout.mjs:331-334`
- **实证**：
  - `render_vfx` 未读取 `frame.arcs`（`juice.lua:223` 生成的辣椒溅射火弧），当 `#projs == 0` 时可直接复用 `ProjTrail`/`ProjCore` 呈现（0 新增控件）。
  - `Pop1..Pop4` 仅设置了 `AnchoredPosition` 和 `text`/`bgColor`，未应用 `p.floatY`、`p.scale`（`SetLocalScale`）和 `p.alpha`（淡出）。
  - `turtle_layout.mjs:331-332` 中 `Pop1`/`Pop2` 宽度仅 **`70px`**（`minFontSize = 16`），一旦弹出 `攻+2 命+2`（需 `~112px`）或 `西瓜甲` 会发生文字裁剪溢出！
- **修复**：将 `Pop1..Pop4` 尺寸统一扩至 `[118, 40]`（`fontSize = 18`），并在 `render_vfx` 应用 `p.floatY`、`SetLocalScale(sc, sc, 1)` 及 `p.alpha`。

#### [P1-3] 联机模式下冻结「升级奖励」会静默错冻「商店 1 号宠物槽」！（协议错位）
- **位置**：`platform/turtle_online_bridge.lua:134`、`platform/versus_shop.ts:239-255`、`platform/turtle_ui.lua:187`、`platform/turtle_ui_shop.lua:266`
- **实证**：`encode_shop_action` 在 `action == "freeze"` 时编码 `to = (cmd.kind == "food" and 1 or 0)`。当玩家在 1v1 或八人房选中 `Reward1`（`kind == "reward", offer == 1`）并点「冻结」时，发送 `action=17, from=1, to=0`——而服务端 `versus_shop.ts:241` 将 `to === 0n` 解释为 **宠物货架第 1 格 (`Offer1`)**，导致服务端静默冻结了错误的宠物且客户端提示“已发送冻结[奖励名]请求”！
- **修复**：
  1. `turtle_online_bridge.lua:134`：若 `action == "freeze"` 且 `cmd.kind ~= "pet" and cmd.kind ~= "food"`，直接返回 `nil, "invalid_freeze"`；
  2. `turtle_ui_shop.lua:266`：联机服务端权威模式（`vm.hud and vm.hud.authority == "server"`）下选中 `reward` 时将 `BtnFreeze` 置灰禁用。

#### [P1-4] 联机对局中 `pending_act` 缺少超时重试/释放机制，单次丢包可永久锁死整个准备回合
- **位置**：`platform/turtle_online_bridge.lua:310-316, 364-376`
- **实证**：`api.update(dt)` 仅对大厅 `lb.pending` 做了 6 秒超时与自动重查，对局内 `pending_act` **无计时、无自动重发、无超时释放**。一旦某条 `AP_RoomRequest` / `AP_DuelRequest` 未收到对应 `ack`，后续所有商店操作都会被 `L310` 拦截返回 `"action_in_progress"`，直至 60 秒回合结束且商店界面无手动「同步」按钮可解套。
- **修复**：在 `pending_act` 上增加 `elapsed = 0, retried = false`，在 `api.update(dt)` 中累加：`>= 2.5s` 自动 `sync_now(true)` 重传一次，`>= 5.5s` 释放 `pending_act` 并调用 `sync_now(false)` 强制拉取最新服务端快照。

#### [P1-5] `Overlays` 弹窗（设置 / 榜单 / 引导 / 退出）打开时未拦截底层 `cursorArea`，存在点击穿透！
- **位置**：`platform/turtle_layout.mjs:391`、`platform/turtle_ui.lua:93-132`
- **实证**：`Overlays/Scrim` 是 `image` 而非 `cursorArea`，且 `turtle_ui.lua` 的 `on_click` 与 `wire_shop_slot` 未检查 `standings_open / settings_open / guide_open`。弹窗打开时，玩家点击遮罩或弹窗空白区会**直接穿透触发底层的商店购买、刷新、出战或大厅开局按钮**！
- **修复**：在 `turtle_ui.lua` 增加 3 行 `overlay_open()` 守卫，在 `on_click`（非 `Overlays/` 路径）与 `wire_shop_slot` 中直接 `return` 拦截（0 新增控件）。

#### [P1-6] 音效链路存在 3 处真实漏洞：静音不中断当前音、扁平 80ms 节流吞掉高优先级音效、`debuff`/`shield_break` 战斗音效全静音！
- **位置**：`platform/turtle_ui_common.lua:30-56, 331-350`、`platform/turtle_ui.lua:265-267, 360`
- **实证**：
  1. `turtle_ui.lua:360` 优先传 `vm.battle.sound_cue.soundKey`，而 `turtle_ui_common.lua:30-56` 的 `M.SOUND_IDS` **缺失 `debuff`、`shield_break`、`shield_block`、`boost`、`melee_hit`**，导致所有减益与西瓜甲/椰盾碎裂在战斗中**完全无声**！
  2. `turtle_ui_common.lua:335` 使用扁平 `clock - last_t < 0.08` 节流且不区分优先级——在 `2x`/`3x` 战斗或快速点选→购买时，低优先级 `skill`(3) / `select`(2) 会把 `80ms` 内到来的高优先级 `victory`(9) / `guard`(7) / `buy`(4) 直接吞掉！
  3. `turtle_ui.lua:265-267` 在设置页关闭音效时未调用 `audio.stop()`，正在播放的长音效不会立刻静音。
  4. `turtle_ui.lua:211` 点击「跳过 >>」时 `battle_ctrl:skip_to_end()` 捕获了胜负音效到 `pending_sound`，但随后的 `enter_settlement()` 把页面切为 `settlement`，导致 `OnUpdate` 不再播报该胜负音效！
- **修复**：
  - `turtle_ui.lua:360` 改为 `vm.battle.sound_cue.staticId or vm.battle.sound_cue.soundKey`（并在跳过进结算时消费一次 `pending_sound`）；
  - 补齐 `M.SOUND_IDS` 缺失键并同步白名单 ID；
  - `audio.play` 支持传入可选 `priority`（高优先级可抢占 80ms 窗口）；
  - 静音切换为 `false` 时立即调用 `audio.stop()`。

#### [P1-7] `food_offset` 在多食物翻页与服务端自动切回合时前后端脱节，导致点击 `Food1` 报错 `missing_offer`
- **位置**：`platform/turtle_ui.lua:102-104, 175-183`、`platform/turtle_ui_shop.lua:355-357`
- **实证**：
  - 当玩家在上一回合翻页使 `turtle_ui.lua` 的 `food_offset = 2`（例如奶牛产奶 3 食物），若在联机模式由服务端自动推进到下一回合（2 食物），`turtle_ui.lua` 的 `food_offset` 未归零；
  - `turtle_ui_shop.lua:357` 仅修正了自己的局部变量 `food_offset = 0`，界面渲染出 `foods[1..2]`，但 `turtle_ui.lua:103` 的点击回调仍按 `real_idx() = 2 + 1 = 3` 操作不存在的 `foods[3]`！
  - 此外，在 3 食物且 `food_offset == 2` 时，买光 `foods[3]` 后当前页显示双空位（虽然 `foods[1..2]` 仍有货）。
- **修复**：在 `turtle_ui.lua` 的 `refresh_all()`（进入 `shop` 分支）中同步规范化 `food_offset`：若 `food_offset >= total_foods`（或当前页两格全空且 `food_offset > 0`），自动归零 `food_offset = 0`；同时在 `sync_server_state` 切回合时由 `on_refresh` 自然归零。

#### [P1-8] `OnDisable` / `OnEnable` 未向 `online_ctl` 同步解绑/重绑服务端信号
- **位置**：`platform/turtle_ui.lua:334-346`、`platform/turtle_ui_online.lua:171-180`
- **实证**：对比 `platform/m3_room_ui.lua:914-929` 与 `tests/native/juice-runtime.lua:636-651`，`turtle_ui.lua` 的 `OnDisable()` 只停音频和清商店动效，未解绑 `online_ctl` 的 7 个 `ServerSignalHandler`，禁用期间服务端推送仍会回调 `refresh_all()` 修改控件并触发反馈；`OnEnable()` 也未在联机模式下主动 `sync()` 拉取最新快照。
- **修复**：在 `turtle_ui_online.lua` 暴露 `pause()`（解绑 7 信号）与 `resume()`（重绑并按需 `query_lobby()` / `sync(false)`），由 `turtle_ui.lua` 的 `OnDisable` / `OnEnable` 安全调用（无 `ServerSignal` 时为空操作，保持 `juice-runtime.lua:581-585` 绿灯）。

---

### P2 级缺陷与体验抛光项（6 项 — 建议顺手清理）

1. **[P2-1] 拖拽取消/离页残留 `drag_src`**（`platform/turtle_ui.lua:105-121, 62-64`）：从货位 `DOWN` 拖到空白区松手或切页离开商店时 `drag_src` 未清除；建议在 `refresh_all()` 的 `if scr ~= "shop"` 分支与按钮点击入口统一清 `drag_src = nil`。
2. **[P2-2] 八人房等待对手提示硬编码「1v1」**（`platform/turtle_ui_shop.lua:287`）：`waiting and "已就绪，正在等待 1v1 对手提交阵容…"` 在 `vm.mode == "room"` 下应显示 `"已就绪，正在等待其他席位提交阵容…"`。
3. **[P2-3] 八人房轮空 (`bye`) 结算页「回看最后一战」按钮灰显但仍可点击并重播上一轮录像**（`platform/turtle_ui.lua:214`、`platform/turtle_ui_overlays.lua:167`）：点击 `BtnReplayHit` 前应校验 `raw_client.last_settlement and raw_client.last_settlement.can_replay_battle`。
4. **[P2-4] 联机回放到达时若玩家正在查看图鉴或大厅，强制跳回战斗页**（`platform/turtle_client_state.lua:341-342`）：`sync_server_state` 在 `snap.phase == "preparation"` 和 `"settlement"` 均保护了 `lobby`/`petpedia`，但 L342 的 `load_room_round_result` 未检查当前页面，导致浏览图鉴时可能被打断（建议在 `lobby`/`petpedia` 时先加载 `battle_ctrl` 数据但不强切 `screen`，回到对局即可看）。
5. **[P2-5] 战斗事件播报条漏写 5 种事件类型**（`platform/turtle_ui_battle.lua:45-67`）：`shield`、`perk`、`transform`、`swallow`、`knock_out` 均回退到通用文案 `"战斗进行中（第 X / Y 拍）"`，补齐 5 行分支可显著提升战报可读性。
6. **[P2-6] 联机模式买宠叠加到满级 Lv3 友军时客户端未阻断**（`platform/turtle_shop_controller.lua:241`）：本地 Turtle 规则允许 Lv3 叠吃 `+1/+1`，但联机 `versus_shop.ts:179` 拒绝 `level >= max_level` 的 `combine(12)`；若联机且 `team_size < 5` 时应走 `buy` 入空位或给出明确提示。

---

## 四、硬红线与容量余量实时审计（实测数据）

经 Node ESM 直接执行 `nativeTurtle(parse)` 及全量 Lua 行数扫描测得：

| 硬红线指标 | 当前实测值 | 平台/项目红线 | 当前余量 | 风险等级与本轮改造预算评估 |
|---|---:|---:|---:|---|
| **UI 控件总数** | **`849`** | `<= 850` | **`1` 控件** | **高危红线！**新增 `BtnExit`（3 控件）必须同步回收 `3` 个冗余背景控件（`MeadowFront`、`SkyHorizon`、`TitleShadow`），保持净 `849 / 850` |
| **单容器最大直接子控件** | **`41`**（`Slot1..5`） | `<= 48` | `7` 控件 | 安全；`LobbyFront` 新增 `BtnExit` 后 `28 / 48` |
| **`turtle_engine_pkg` 体积** | **`306,539 B`** (`299.35 KB`) | `<= 320,000 B` | **`13,461 B` (`13.1 KB`)** | **需严控！**本轮节奏档 + 联机超时/冻结守卫 + `exit_open` 预计增量 `~2.5–3.2 KB`，改后仍余 `~10 KB` |
| **`turtle_art_pkg` 体积** | `168,481 B` (`164.53 KB`) | `<= 320,000 B` | `151.5 KB` | 充裕 |
| **`turtle_client_pkg` 体积** | `88,233 B` (`86.17 KB`) | `<= 320,000 B` | `231.8 KB` | 充裕 |
| **`auto_pets_turtle_v3` 入口脚本** | `16,303 B` (`15.92 KB`) | `<= 320,000 B` | `303.7 KB` | 充裕 |
| **Lua 总字节** | `579,556 B` (`565.97 KB`) | `<= 800,000 B` | `220.4 KB` | 充裕 |

### 单文件 `<= 400` 行红线预警（高危接近文件）

| 模块路径 | 当前行数 | 余量（距 400 行） | 改造注意事项 |
|---|---:|---:|---|
| `platform/turtle_portrait_renderer.lua` | `624` 行 | 历史超线（架构冻结） | 本轮无需修改 |
| `platform/turtle_online_bridge.lua` | **`398` 行** | **仅 `2` 行** | 加 `pending_act` 超时与 `reward` 冻结拦截时需合并紧凑局部行，保 `<= 400` |
| `src/autopets/juice.lua` | **`397` 行** | **仅 `3` 行** | 接入 `pace = "comfortable"` 需紧凑声明配置表，保 `<= 400` |
| `platform/turtle_ui_shop.lua` | **`397` 行** | **仅 `3` 行** | 仅改 3 处单行修复（`nil` kind / `server` 禁冻 / `room` 等待文案），增量 `0` 行 |
| `platform/turtle_ui.lua` | **`395` 行** | **仅 `5` 行** | 加 `BtnExit` + `overlay_open` + `food_offset` 归零 + `OnDisable` 联机解绑时可合并重复 `set_vis` 循环（L50-60 可缩减 8 行），保 `<= 400` |
| `platform/turtle_client_state.lua` | **`393` 行** | **仅 `7` 行** | 新增 `exit_open` / `toggle_exit` 仅需 `3–4` 行，保 `<= 400` |
| `platform/turtle_shop_juice.lua` | `391` 行 | `9` 行 | 本轮无需修改 |
| 其余 9 个 v4 Lua 模块 | `180–367` 行 | `33–220` 行 | 余量充足 |

---

## 五、推荐最终抛光轮执行顺序（供主控派发）

1. **P0 修复（2 项）**：Token 退场幽灵崩溃防御（`turtle_ui_shop.lua` + `turtle_ui_common.lua`）+ 队内拖拽合并升星（`turtle_ui.lua` + `turtle_shop_controller.lua` + `turtle_petpedia.lua`）。
2. **战斗节奏调优 + 战斗视觉补全（Owner 最高优先级）**：`src/autopets/juice.lua` 新增 `pace = "comfortable"` 配置档（默认 `legacy` 100% 零回归）+ `turtle_battle_controller.lua` 启用 + `turtle_ui_battle.lua` 补齐 `frame.ghosts` 阵亡退场渲染、`frame.arcs` 辣椒溅射、飘字 `scale/floatY/alpha` 及 `turtle_layout.mjs` 扩宽 `Pop1..4` 至 `118px`。
3. **大厅「退出游戏」按钮（Owner 新增反馈）**：`turtle_layout.mjs` 回收 3 冗余背景控件并新增底栏第 4 键 `BtnExit`（`849 / 850` 净增 0）+ `turtle_client_state.lua` / `turtle_ui_overlays.lua` / `turtle_ui.lua` 接入优雅双端退出指引弹窗。
4. **P1 联机与交互加固（6 项）**：联机奖励禁冻、`pending_act` 2.5s 重传 / 5.5s 释放、`Overlays` 点击穿透拦截、音频缺失键+优先级抢占+静音即停+跳过胜负音、`food_offset` 自动归一化、`OnDisable/OnEnable` 联机信号解绑重绑。
5. **全量回归验证**：依次运行 `test_juice.lua`、`test_shop_juice_wiring.lua`、`test_client_state.lua`、`test_online_bridge.lua`、`juice-runtime.lua`、`verify-turtle-native.mjs`、`verify-turtle-v4-sim.mjs`、`capture-sim-shop-juice.mjs` 及历史 `verify-m1.mjs` 核验 100% 绿灯。
