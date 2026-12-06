# T05 · Gate 2 Game Feel / Game Juice 演出曲线与原生音频白名单规范

> **责任角色**：T05 · Game Feel / Game Juice 专项工程师（Gate 2 动态演出闭环）  
> **代码基线**：分支 `feat/turtle-v3-miliastra`（基于 Gate 1 冻结基线 `b08258a`）  
> **交付模块**：[`src/autopets/juice.lua`](../../src/autopets/juice.lua)（397 行，strict `≤ 400`）· [`platform/turtle_shop_juice.lua`](../../platform/turtle_shop_juice.lua)（246 行，strict `≤ 260`）  
> **Gate 2 盲审状态**：`APPROVE_JUICE_GATE2`（T07 盲审 8.25/10，Clip 03 8.8/10）→ **已完成 P0/P1/P2 三项收口抛光**。
> **兼容性约束**：100% 纯 Lua 5.3 / Lua 5.4 确定性实现，零 `game`/`Enum`/`io`/`os`/`string.pack` 依赖，绝不修改任何战斗规则结果，100% 兼容 `tests/native/juice-runtime.lua` 与旧版回放器。

---

## 1. 战斗动态手感曲线规格（`src/autopets/juice.lua`）

全部角色姿态输出统一包含 `{dx, dy, scaleX, scaleY, rotZ, alpha, flashAlpha, ...}`，可直接通过 Gate 1 锁定的父容器渲染器 [`platform/turtle_portrait_renderer.lua`](../../platform/turtle_portrait_renderer.lua) 的 `r.set_pose()` 写入，保持每活跃单位每帧 `≤ 3` 次变换写入。

### 1.1 五段式近战交锋弧线（`attack`，总长 `320 ms`，接触点 `t = 180 ms`）

令方向 `dir = sign(targetX - x)`（己方右攻为 `+1`，敌方左攻为 `-1`），`contact` 为双方接触位移 `dx`（双边对撞取中线减半身宽，单边突击取满距减身宽）：

| 阶段 | 时间窗口 | 缓动函数 | 位移 `(dx, dy)` | 挤压拉伸 `(scaleX, scaleY)` | 倾角 `rotZ` | 视觉与体感要点 |
| --- | --- | --- | --- | --- | --- | --- |
| **1. 蓄力 Anticipation** | `0 .. 80 ms` | `u = (t/80)^2` | `(-11·dir·u, +3.5·u)` | `(1→0.90, 1→1.10)` | `0° → -8°·dir` | 向后压身抬起蓄势，清晰建立“即将出击”预告 |
| **2. 冲锋 Lunge** | `80 .. 180 ms` | 三次加减速 `ease_io(u)` | `(-11·dir → contact, 3.5→0)` | `(0.90→1.14, 1.10→0.88)` | `-8°·dir → +11°·dir` | 前倾扑击拉伸，附带暖金速度尾迹（`w=52, h=9, #FFD76B`） |
| **3. 顿帧 Hitstop** | **`180 .. 220 ms`（40 ms）** | 定格保持 | `(contact, -1.5)` | **`(1.22, 0.74)`** | **`+6°·dir`** | `p.hitstop=true`，40ms 接触定格压扁 + 双侧纯白闪击（`flashAlpha=1`）+ 双层爆裂光环 |
| **4. 弹性回弹 Recoil** | `220 .. 270 ms` | `ease_out_cubic(u)` | `(contact → -6·dir, 小弹跳)` | `(1.22→0.94, 0.74→1.07)` | `+6°·dir → -4°·dir` | 越过原位过冲回弹 + 反向甩头回摆，呈现重量与弹性 |
| **5. 归位 Settle** | `270 .. 320 ms` | `1 - smoothstep(u)` | `(-6·dir → 0, 0)` | `(0.94→1, 1.07→1)` | `-4°·dir → 0°` | 柔和止振落定，无生硬截断 |

### 1.2 受击闪白、受击抖动与加权微震屏

- **受击闪白（Hit Flash，`90 ms`）**：接触后 `0..40 ms`（与 Hitstop 同步）保持 `flashAlpha = 1.0`（`#FFFDF5`），`40..90 ms` 线性衰减至 `0`（在 `t=45 ms` 时 `flashAlpha = 0.90`，严格兼容 `juice-runtime.lua` 的半程断言）。
- **非攻击态受击抖动**：遭狙击/溅射/被动伤害的单位附加 `90 ms` 阻尼后仰抖动（`dx ±4.5px` 振荡、`rotZ = -6°·dir` 后倾与轻微压扁），不影响近战攻击者 Hitstop 定格精度。
- **按伤害量级加权微震屏（`112 ms`，16ms/步共 8 阶）**：

| 震屏档位 | 触发条件 | 水平峰值 | 垂直峰值 | 波形序列（px，乘以撞击方向） |
| --- | --- | ---: | ---: | --- |
| **Light（轻击）** | `max_loss ≤ 3` 且非 KO | **2 px** | 1 px | `(0,0) (2,-1) (-2,1) (1,-1) (-1,0) (1,0) (0,0) (0,0)` |
| **Medium（中击）** | `4 ≤ max_loss ≤ 7` 且非 KO | **4 px** | 2 px | `(0,0) (4,-2) (-3,2) (2,-1) (-2,1) (1,0) (-1,0) (0,0)` |
| **Heavy / KO（重击或击杀）** | `max_loss ≥ 8` 或目标生命归零 | **6 px** | 3 px | `(0,0) (6,-3) (-5,3) (4,-2) (-3,1) (2,-1) (-1,0) (0,0)` |

- **设置开关清零**：当 `opts.reduceMotion == true` **或** `opts.screen_shake == false` 时，强制输出 `shake = {x = 0, y = 0}`（HUD 始终不受震屏位移影响）。

### 1.3 技能、增益、弹道、护盾、召唤与阵亡曲线

| 动效事件 | 时长 | 核心曲线与姿态参数 |
| --- | ---: | --- |
| **增益 Buff** | `180 ms` | 正增益搭载 **120ms 轻盈鼓胀弹性脉冲**：`0..60ms` 起跳 `dy +13px`、鼓胀 `(1.10, 1.15)`、歪头 `rotZ = +5°·sd` + 暖金翠光晕 `buffGlow`；`60..120ms` 弹性回落 `(1.05, 0.95)`、回歪 `-3°·sd`；`120..180ms` 归位。减益则向下微沉 `-5px` 并微倾 `-5°`。 |
| **辣椒溅射火弧** | `112 ms` | 装备辣椒触发后排 `splash` 伤害时自动输出 `frame.arcs` 定向暖红火弧（`#FF5A36` 外焰 + `#FFD166` 亮芯，从前排 `±50` 拱掠至后排 `±150`）。 |
| **伤害/装备飘字** | `300 ms` | 强化弹出缩放 **`0.80 → 1.12 → 1.00`** + 明显 **`16–18px`** 纵向持续上浮渐隐（`floatY` 与非分轨 `y`）；全部 11 种装备飘字 100% 中文化（`西瓜甲`/`大蒜甲`/`椰盾`/`辣椒`/`肉骨`/`牛排`/`蘑菇`/`蜂蜜`/`蛋糕`/`花生`/`面包`），杜绝英文泄漏。 |
| **远程狙击 Snipe** | `220 ms` | 抛物线弧高 `200·u·(1-u)`（顶点 `y=94`），通过 `math.atan(200*(1-2u), x1-x0)` 实时输出精确**切线旋转角 `rotZ`**，叠加 `24ms` 主尾迹 `trail` 与 `48ms` 衰减副尾 `tail`。 |
| **护盾格挡 Guard** | `90 ms` | 冰蓝护盾 `#BCEBFF` 脉冲缩放 `1.00 → 1.20 → 1.00`（顶点 `45ms`），配合蓝色 `"盾 N"` 双轨浮字；零实伤时不触发白闪。 |
| **召唤 Summon** | `240 ms` | `0..120ms` 淡入（`alpha 0.30→1.0`）下落（`dy +18→-3`）过冲压扁 `(1.12, 0.90)` + **3 团暖尘散开**（`#FFF3D1` / `#F5D8A3`，水平向外扩散）；`120..180ms` 弹性回弹 `(0.96, 1.06)`；`180..240ms` 稳态归位。 |
| **阵亡 Faint** | `200 ms` | `0..44ms` 戏剧顿帧微弹（`dy +4`, `scale (1.06, 0.92)`, `rotZ -4°·dir`, `alpha 1`）；`44..200ms` 旋缩退场（**`rotZ → -18°·dir`**、`scale → (0.62, 0.56)`、`dy → -14`、`alpha → 0`）。 |

---

## 2. 商店经营微动效引擎规格（`platform/turtle_shop_juice.lua`）

直接消费 T01 [`platform/turtle_shop_controller.lua`](../../platform/turtle_shop_controller.lua) 产出的 `ui_feedback_events`（支持 `sj.ingest(ctrl)` 一键排空消费，或 `sj.push(events)` 注入），按 `dt`（秒）推进并采样每个槽位 `{dx, dy, scaleX, scaleY, rotZ, alpha, flash, glowColor, glowAlpha, ringScale, ringAlpha, popupText, popupColor, popupY, popupAlpha}`。同时支持点号调用（推荐，`scene_check_client` 零警告）与冒号调用。

| 经营事件 | 作用槽位 | 时长 | 动态手感设计 | 浮字与高亮 |
| --- | --- | ---: | --- | --- |
| `buy` | `team:<target>` | `320 ms` | 空中落入微拉 `(0.90, 1.12)` → **落地触底横向压扁 `(1.14, 0.86)`**（`100ms`）→ **弹起纵向拉伸 `(0.92, 1.10)`**（`200ms`）→ 柔和归位 | `-N金` 金色浮字 + 暖绿光晕 |
| `feed` | `team:<target>`（群食错峰 `30ms`） | `360 ms` | **双段咀嚼挤压拉伸**（`0..180ms` 主嚼 `(1.15, 0.86)` + `180..360ms` 二嚼 `(1.10, 0.91)` + `±7°` 咀嚼歪头） | `+增益` / 实属性绿字 + 翠绿柔光 |
| `merge` / `level_up` | `team:<slot>` | `400 / 520 ms` | 蓄力内收 `(0.86)` → 弹性大爆发 `(1.18 / 1.26)` + 阻尼摇摆 + 强金闪 | **扩张金光脉冲环**（`ringScale 0.72→1.78`）+ `合并!` / `升级!` |
| `freeze` / `unfreeze` | `<shelf>:<offer>` | `280 / 240 ms` | 冰晶微缩放 `(1.09 / 0.91)` + 脆倾 `±5°` + 冰霜闪白 | `#7AD8FF` 冰蓝晶晕 + `冻结` / `解冻` |
| `sell` | `team:<slot>` | `280 ms` | 向上收束（`dy +26`）、缩坍 `(0.62, 0.54)`、微旋 `+12°`、淡出 | `+N金` 金色浮字 |
| `reroll` | `pet:1..5` & `food:1..2` | `240 ms/卡` | **35 ms 错峰弹性弹入波**（自动跳过 `frozen_pets`/`frozen_foods`），清晰缩放入场 **`0.80 → 1.06 → 1.00`** + 轻微跃起 | 羊皮纸暖闪 `#FFE5A3` |
| `swap` | 交换双槽 | `240 ms` | 双向水平弹性位移 + `10px` 弧形小跳 + `±6°` 倾角 | 无冗余浮字 |
| `reward` | `reward:<offer>` | `360 ms` | 金光落入弹跳 | `奖励!` 金色浮字 |
| `faint` | `team:<slot>` | `260 ms` | 安眠药顿帧 `52ms` → 旋缩 `-18°` 淡出 | `阵亡!` 淡紫光晕 |
| `error` | 目标槽 / `global` | `260 ms` | 轻柔阻尼水平摇头（`dx ±7px`, `rotZ ±3°`, 3 半周期衰减），不刺眼 | 柔和珊瑚光晕（`0.45`）+ 错误文案 |

---

## 3. 100% 已核验原生音频 ID 映射表（全部来自 `turtle-v4-budget-ledger.md` §6）

> **零编造审计结论**：`juice.SOUND_HOOKS`（及别名 `juice.sounds`）共登记 **30 个语义钩子**，**100% 使用账本 §6 已交叉核验的 23 个原生音频 ID**（已纳入 `tests/turtle/test_juice.lua` 自动化全量白名单断言，任何未登记 ID 会直接令测试失败）。原有 16 个旧键的参数与 ID 保持 **100% 向后兼容**。

### 3.1 旧版 16 项兼容键（来自账本 §6.1，向后兼容锁定）

| 钩子键 `soundKey` | 原生 `staticId` | 精确时长 | 官方名称（账本 §6.1） | 偏移 `offsetMs` | 冷却 `minGapMs` | 占用 `occupancyMs` | 优先级 | 触发时机 |
| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: | --- |
| `buy` | `50916` | `0.453s` | `确认按钮_轻` | `0` | `100` | `90` | `4` | 商店购入宠物 |
| `sell` | `50929` | `0.978s` | `提示性UI_轻_整理背包` | `0` | `100` | `90` | `4` | 出售宠物 |
| `reroll` | `50929` | `0.978s` | `提示性UI_轻_整理背包` | `0` | `130` | `120` | `4` | 刷新商店货架 |
| `freeze` | `50937` | `0.521s` | `提示性UI_中_锁定` | `0` | `100` | `90` | `4` | 冻结货架项 |
| `merge` | `50917` | `0.785s` | `确认按钮_中` | `0` | `120` | `100` | `5` | 合成叠加经验 |
| `level_up` | `50915` | `0.347s` | `确认按钮_重` | `0` | `200` | `160` | `7` | 宠物升级升星 |
| `feed` | `50882` | `0.151s` | `按钮点击_轻_卡通_01` | `0` | `120` | `100` | `5` | 喂食食物 |
| `impact` | `50936` | `0.937s` | `提示性UI_中_扣血` | `180` | `100` | `96` | `6` | 常规近战碰撞（`max_loss < 10`） |
| `skill` | `50937` | `0.521s` | `提示性UI_中_锁定` | `0` | `120` | `90` | `3` | 宠物技能 / 击倒触发 |
| `hurt` | `50936` | `0.937s` | `提示性UI_中_扣血` | `0` | `90` | `90` | `6` | 非同步独立扣血（狙击/溅射/反伤） |
| `guard` | `51044` | `0.350s` | `碰撞_通用碰撞_轻_01` | `0` | `90` | `90` | `7` | 护盾/大蒜/西瓜甲吸收伤害 |
| `faint` | `50931` | `0.285s` | `提示性UI_轻_失败` | `0` | `130` | `100` | `2` | 宠物阵亡退场 |
| `summon` | `50916` | `0.453s` | `确认按钮_轻` | `0` | `120` | `100` | `5` | 召唤物入场 / 升级奖励 |
| `victory` | `50915` | `0.347s` | `确认按钮_重` | `0` | `500` | `320` | `9` | 战斗胜利结算（单局仅播 1 次） |
| `defeat` | `50931` | `0.285s` | `提示性UI_轻_失败` | `0` | `500` | `320` | `9` | 战斗落败结算 |
| `draw` | `50916` | `0.453s` | `确认按钮_轻` | `0` | `500` | `240` | `9` | 战斗平局结算 |

### 3.2 v4 新增 14 项分层音色键（来自账本 §6.2 + `50888`）

| 钩子键 `soundKey` | 原生 `staticId` | 精确时长 | 官方名称（账本 §6） | 偏移 `offsetMs` | 冷却 `minGapMs` | 占用 `occupancyMs` | 优先级 | 触发时机 |
| --- | ---: | ---: | --- | ---: | ---: | ---: | ---: | --- |
| `heavy_impact` | `51049` | `0.740s` | `碰撞_通用碰撞_重_01` | `180` | `120` | `110` | `7` | 高伤重击碰撞（`max_loss ≥ 10`） |
| `melee_hit` | `40113` | `0.501s` | `战斗_受击_命中_躯体打击…` | `180` | `100` | `96` | `6` | 物理肉感打击备选钩子 |
| `snipe` | `40203` | `0.473s` | `战斗_受击_命中_弓箭受击_01` | `0` | `100` | `96` | `5` | 远程抛物线狙击（蚊/海豚/鳄/蛇/豹） |
| `buff` | `50935` | `0.784s` | `提示性UI_中_恢复` | `0` | `120` | `96` | `4` | 正向属性增益（火鸡/鱼/兔/猴等） |
| `boost` | `50940` | `0.120s` | `切换_轻_提升_01` | `0` | `90` | `80` | `4` | 短脆单点提升/星级微跳 |
| `debuff` | `50941` | `0.691s` | `切换_轻_下降_01` | `0` | `120` | `96` | `4` | 负向属性削弱（臭鼬/蝙蝠类） |
| `shield_block` | `40322` | `0.612s` | `战斗_防御_格挡_物理盾牌…` | `0` | `100` | `96` | `7` | 物理重盾完全格挡备选钩子 |
| `shield_break` | `40201` | `1.000s` | `战斗_受击_命中_护盾碎裂_09` | `0` | `140` | `120` | `7` | 西瓜甲 / 椰子盾消耗破碎瞬间 |
| `unfreeze` | `50864` | `0.294s` | `取消按钮_轻` | `0` | `100` | `80` | `4` | 货架解冻 / 取消操作 |
| `select` | `50942` | `0.404s` | `切换_轻_选择_01` | `0` | `70` | `60` | `2` | 选中宠物或货架卡片 |
| `swap` | `51054` | `0.500s` | `碰撞_金属_轻_01` | `0` | `90` | `80` | `3` | 编队换位 / 轻脆金属成交 |
| `error` | `50934` | `0.422s` | `提示性UI_中_错误_02` | `0` | `140` | `100` | `6` | 金币不足 / 非法落位拒绝反馈 |
| `discard` | `50930` | `0.608s` | `提示性UI_轻_删除` | `0` | `100` | `90` | `4` | 清理/删除备选音色 |
| `ui_click` | `50888` | `0.495s` | `按钮点击_轻_通用_03` | `0` | `70` | `60` | `2` | 通用次级按钮点击 |

---

## 4. Gate 2 真实引擎驱动动态证据清单

全部 4 段动态 GIF 与 4 张带毫秒时间戳 8 帧连续分镜图均由 [`scripts/render-juice-clips.py`](../../scripts/render-juice-clips.py) 调用真实 `lua5.4` 执行 `engine.resolve` → `juice.compile` → `juice.sample` / `turtle_shop_controller` + `turtle_shop_juice` 与 `art_turtle` 原生图元（采用 Gate 1 盲审冻结的 Direction B 暖木绘本 + 盾牌/爱心徽章 + 白色贴纸外描边）生成，并经逐张肉眼检查确认动作节奏自然、数值零重叠、无缺字方块：

| 编号 | 动画 GIF | 8 帧毫秒时间戳连续分镜图 | 规格与实录焦点 |
| --- | --- | --- | --- |
| **01** | [`clip-01-melee-clash.gif`](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/golden-juice/clip-01-melee-clash.gif) | [`strip-01-melee-clash.png`](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/golden-juice/strip-01-melee-clash.png) | `880×340` · 30fps · 野牛(12/22) vs 河马(10/20)：蓄力 `-7.2°` → 冲锋 `+9.9°` 尾迹 → **40ms Hitstop 定格 `(1.22, 0.74)`** 双侧闪白 + 双层爆裂 + **6px 重击震屏** + 弹性过冲回弹 + `heavy_impact (51049)` |
| **02** | [`clip-02-snipe-and-perk.gif`](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/golden-juice/clip-02-snipe-and-perk.gif) | [`strip-02-snipe-and-perk.png`](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/golden-juice/strip-02-snipe-and-perk.png) | `880×340` · 25fps · 蚊子开场抛物线狙击（切线 `rotZ +26.6°→0°→-34.3°` + 彗尾，`snipe 40203`）→ 乌龟西瓜甲脉冲格挡（`guard 51044` / `shield_break 40201`）→ 猪辣椒后排溅射 + 三浮字零重叠 |
| **03** | [`clip-03-summon-and-faint.gif`](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/golden-juice/clip-03-summon-and-faint.gif) | [`strip-03-summon-and-faint.png`](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/golden-juice/strip-03-summon-and-faint.png) | `880×340` · 25fps · 鹿阵亡顿帧 → 旋缩淡出（`-17.8°`, `faint 50931`）→ 公交车三团暖尘弹性落地过冲（`summon 50916`）→ 火鸡触发光环（`skill 50937`）+ 增益弹跳歪头（`+5.0°`, `攻+6 命+2`, `buff 50935`） |
| **04** | [`clip-04-shop-juice.gif`](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/golden-juice/clip-04-shop-juice.gif) | [`strip-04-shop-juice.png`](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/golden-juice/strip-04-shop-juice.png) | `880×440` · 25fps · 真实 `turtle_shop_controller` + `turtle_shop_juice`：购买落入弹跳（`-3金`, `50916`）→ 喂食苹果双段咀嚼（`攻+1 命+1`, `50882`）→ 升星金光爆发环（`升级!`, `50915`）→ 冻结冰晶闪耀（`50937`）→ 35ms 错峰刷新波（`50929`） |

### 自动化测试验证回执

- `lua5.3 tests/turtle/test_juice.lua`：**PASS**（覆盖 5 段攻击弧线、`rotZ`、40ms Hitstop、3 档加权震屏、`screen_shake=false` 清零、30 个音频钩子全量 23-ID 白名单校验、商店 12 种微动效与 `turtle_shop_controller` 直连）
- `lua5.4 tests/turtle/test_juice.lua`：**PASS**（与 Lua 5.3 结果完全一致）
- `lua5.3 tests/native/juice-runtime.lua`：**PASS**（100% 向后兼容原生客户端运行时与音频抢占断言）
- `lua5.4 tests/native/juice-runtime.lua`：**PASS**
- `lua5.3` / `lua5.4 tests/turtle/test_review2_fixes.lua`：**PASS**（13/13）

---

## 5. T07 盲审收口抛光记录（P0 / P1 / P2 全部闭环）

| 优先级 | T07 反馈要点 | 落地改动与验证 |
| :---: | --- | --- |
| **P0** | 装备飘字禁止出现英文 `melon`/`garlic` 等原文 | `src/autopets/juice.lua` 新增 11 项 `perk_cn` 映射（`西瓜甲`/`大蒜甲`/`椰盾`/`辣椒`/`肉骨`/`牛排`/`蘑菇`/`蜂蜜`/`蛋糕`/`花生`/`面包`），`test_juice.lua` 全量断言 + `strip-02` 实拍已显示 `西瓜甲`。 |
| **P0** | 辣椒溅射补充前排→后排暖红火弧 | `juice.lua` 为 `kind=="splash"` 输出 `frame.arcs`（`#FF5A36` / `#FFD166`），`render-juice-clips.py` 绘制定向火焰弧与星芒尾焰，`strip-02` 第 07 帧清晰可见。 |
| **P0** | 撞击白烟压低透明度/置于受击轮廓后层 | `juice.lua` 下调撞击云透明度并标 `layer="back"`；渲染器将柔光烟云置于肖像底层、仅在前景保留锐利接触星芒与速度线，受击闪白上限控至 `0.72` 保描边锐度，`strip-01` 第 04–05 帧动物轮廓清晰锐利。 |
| **P1** | 强化伤害飘字缩放 `0.80→1.12→1.00` + `14–18px` 纵向上浮 | `popups()` 升级为 `0.80 → 1.12 → 1.00` 弹出曲线 + `floatY` `16px`（非分轨 `18px`）上浮渐隐，兼顾分轨防撞与可读性。 |
| **P1** | 受增益目标补 120ms 轻盈鼓胀弹性脉冲 | `buff` 前 `120ms` 输出 `(1.10, 1.15)` 轻盈鼓胀与 `buffGlow` 暖金翠光晕，`strip-03` 第 08 帧公交车明显鼓胀闪耀。 |
| **P2** | 修正商店购买落地压扁/弹起拉伸相位 + 刷新 `0.80→1.06→1.00` | `platform/turtle_shop_juice.lua` 修正 `buy` 落地触底 `(1.14, 0.86)` → 弹起拉伸 `(0.92, 1.10)`，刷新单槽提升至 `0.80 → 1.06 → 1.00`，`strip-04` 第 01/02/08 帧已逐帧复核通过。 |

---

## 6. 官方真机听觉待复核项清单（Miliastra Real-Device QA）

由于离线模拟器不输出实际音频混音波形，以下 **6 项主观听感与响度平衡项**须在千星奇域真机 / 官方编辑器预览中做最终人工听测微调：

1. **`40xxx` 战斗类与 `50xxx` UI 类响度落差**：实测 `snipe (40203)`、`shield_break (40201)` 与常规 UI 音效 `buy (50916)` / `impact (50936)` 的主观响度是否均衡；若 `40xxx` 明显偏响，需在真机客户端播放层做分级音量衰减或改换轻度 `51054`。
2. **重击 `heavy_impact (51049)` vs 常规 `impact (50936)` 辨识度**：确认中后期高攻对撞（`≥ 10` 伤害）切到 `51049`（`碰撞_通用碰撞_重_01`, 0.740s）时低频冲击感是否明显强于 `50936`；若需更强的“躯体打击肉感”，可一键将常规 `impact` 评估切换为同白名单中的 `melee_hit (40113, 0.501s)`（注意同步更新 `juice-runtime.lua` 旧基线期望）。
3. **3× 倍速下的听觉疲劳度检查**：连续 5v5 群伤+多段召唤在 `3×` 速下验证 `minGapMs`（90–140ms）与 `occupancyMs`（80–120ms）是否出现尖锐连发刺耳感；必要时在 3× 模式下将非结算钩子的 `minGapMs` 乘以 `1.25`。
4. **`shield_break (40201)` 长尾音抢占听感**：`40201` 原长 `1.000s`，当前 `occupancyMs = 120ms`；当西瓜甲破碎后紧接 Chili 溅射 `guard (51044)` 或 `hurt (50936)` 时，真机 `StopAudio` 截断是否存在爆音（click/pop）。
5. **商店 `sell` 与 `reroll` 区分度**：当前为保持旧运行时兼容二者均绑定 `50929`（`整理背包`）；真机听测若感觉出售与刷新过于雷同，可在 T03 v4 商店表现层将出售独立路由至已核验的 `discard (50930, 0.608s)` 或 `swap (51054, 0.500s)` 清脆金币声。
6. **移动端外放高频舒适度**：在手机外放 60% 音量下连续体验 `feed (50882)`、`buff (50935)`、`level_up (50915)`、`error (50934)` 的连续反馈节奏，确认无刺耳高频共振。
