# T06 · 《小动物自走棋》游戏体验、生态平衡与产品完整性分析报告

> **责任角色**：T06 · 游戏体验、生态平衡与产品完整性分析工程师  
> **规则基准**：[`docs/design/TURTLE_PACK_SPEC.md`](../design/TURTLE_PACK_SPEC.md)（106 项节点：`60 常规宠 + 1 稀有树懒 + 7 召唤物 + 18 常规食物 + 9 衍生食物 + 11 装备`）  
> **审计脚本**：[`scripts/audit-turtle-balance.lua`](../../scripts/audit-turtle-balance.lua)（纯 Lua 5.3 / 5.4，只读挂钩，零修改核心业务代码）  
> **实跑规模**：**64 局单人 Arena + 32 场好友 1v1 决斗 + 24 场八人吃鸡（192 席）** + 16 局裸 `run.new` 对照 + 32 场反事实换阵探针（Pivot Probe），合计 **2,049 场标准对局战斗 / 3,489 商店回合 / 15,272 次商店合法操作**  
> **双运行时一致性**：Lua 5.4.6 与 Lua 5.3.6 实跑确定性文本（6,611 字节）与 JSON（15,282 字节）**逐字节 100% 一致**，确定性摘要 `digest = cd8ee33a`

---

## 0. 核心结论速览（Executive Summary）

1. **底层引擎与规则稳定性（PASS · 强健康）**：在 2,049 场自动战斗、3,489 商店回合、15,272 次商店命令（含权威 `room:request` 协议）中达成 **0 熔断（`trigger_limit=0, strike_limit=0, room_round_limit=0`）、0 非法行动、0 不变量违背**；单战平均 **0.590 ms**、峰值 **5.000 ms**（远低于 50 ms 预算）；配合现有 `test_matrix_106.lua`（22/22）与 `test_parity_edges.lua`（106/106 节点、424/424 断言、22/22 边界）验证，**未发现规则引擎偏离 `TURTLE_PACK_SPEC.md` 的致命缺陷**。
2. **经济节奏与反事实验证（引擎经济健康，但标准 AI 存在结构性盲区）**：每回合 10 金币利用率达 **90.8%**，R1/3/5/7/9/11 升阶与货架解锁完全符合规格。然而，现行 [`src/autopets/turtle/bot.lua`](../../src/autopets/turtle/bot.lua) 存在“**永不出售（`sell=0`）、永不覆盖装备、禁买安眠药、站位不识技能**”四大盲区，导致标准机器人对局中 **50/106 项内容（含全部 30 只 T4–T6 宠物与 T6 终局装备西瓜/牛排/蘑菇）真实出现率为 0%**，升级奖励实际购入率仅 **1.4%**。反事实探针（仅赋予合法出售换阵与装备覆盖能力）证明：同一底层经济在 32 场对局内即可将活跃覆盖率拉升至 **96/106（常规宠 58/60、常规食物 18/18、召唤物 7/7、装备 11/11）**，奖励转化率升至 **79.0%**——确证问题出在机器人策略而非底层经济数值。
3. **产品体验与文案体检（发现 4 项 P1 体验/数据准确性缺口）**：客户端视图层存在 **商店食物卡片标签数值错误（6 项与规格不符、2 项缺失）**、**衍生食物第 3+ 槽位在 UI 层不可见不可点**、**装备短标签沿用过期键名**、**新手提示首击后被 Toast 永久覆盖且群体食物点击提示与交互不符** 等可立即落地的 P1 体验缺口（详见 §5 与 §6）。

---

## 1. 大规模自动对局实测总表

### 1.1 运行时确定性、稳定性与性能基线

| 审计指标 | Lua 5.4.6 实测 | Lua 5.3.6 实测 | 验收门禁 / 结论 |
| --- | ---: | ---: | --- |
| 确定性摘要 `digest` | `cd8ee33a` | `cd8ee33a` | **完全一致（PASS）** |
| `--deterministic` 文本 / JSON 逐字节比对 | 6,611 B / 15,282 B | 6,611 B / 15,282 B | **100% 字节一致（PASS）** |
| 非法行动数 `illegal_actions` | `0` | `0` | 要求 `= 0`（PASS） |
| 熔断统计（`trigger / strike / other / room_round_limit`） | `0 / 0 / 0 / 0` | `0 / 0 / 0 / 0` | 要求 `= 0`（PASS） |
| 不变量违背（属性越界/超 5 格/负金币/越阶/货架槽错） | `0 / 0 / 0 / 0 / 0` | `0 / 0 / 0 / 0 / 0` | 要求 `= 0`（PASS） |
| 总战斗场次（Arena 64 + 1v1 32 + 八人房 24） | `2,049` | `2,049` | 样本充分 |
| 单战平均 / 最大耗时 | `0.590 ms` / `5.000 ms` | —（同数量级） | 门禁 `< 50 ms`（10× 裕度） |
| 单战平均 / 最大碰撞次数（`strikes`） | `7.89` / `15` | `7.89` / `15` | 远低于 256 上限 |
| 单战平均 / 最大技能触发次数（`triggers`） | `6.11` / `17` | `6.11` / `17` | 远低于 256 上限 |
| 全量审计总耗时（含反事实探针） | `5.18 s` | — | 适合纳入常规回归 |

复验命令：
```powershell
lua5.4 scripts/audit-turtle-balance.lua --deterministic
lua5.3 scripts/audit-turtle-balance.lua --deterministic
lua5.4 scripts/audit-turtle-balance.lua --json --deterministic
```

---

### 1.2 单人 Arena 实测（64 局，各流派 16 局，使用真实 `mp.new_ghost_pool`）

| 策略原型 | 10 胜局数 / 总局数 | 10 胜夺冠率 | 满分局（0 败） | 平均胜场 | 平均轮次 | 结束平均余命 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `summon`（召唤） | 4 / 16 | 25.0% | 0 | 5.19 | 11.25 | 0.50 |
| `scaling`（养成） | 5 / 16 | **31.2%** | **1** | **5.50** | 11.19 | **0.94** |
| `snipe`（狙击） | 2 / 16 | **12.5%** | 0 | 4.50 | 10.94 | 0.31 |
| `balanced`（均衡） | 4 / 16 | 25.0% | 0 | 4.94 | 11.56 | 0.50 |
| **标准 Arena 合计** | **15 / 64** | **23.4%** | **1** | **5.03** | **11.23** | **0.56** |
| `[对照]` 裸 `run.new`（无 `ghost_pool`，16 局） | **16 / 16** | **100.0%** | — | 10.00 | 11.38 | — |

> **关键发现**：
> - 在 `platform/turtle_session_adapter.lua` 的真实客户端配置下（挂载 `mp.new_ghost_pool`），4 流派平均 10 胜率为 **23.4%**（与理论同水平 50% 单轮胜率下“先到 10 胜先于 5 败”的二项概率 `~15%~25%` 高度吻合，单局时长约 11.2 轮，节奏健康）。
> - 但 **`run.new(seed, catalog)` 未传 `ghosts` 时**（例如 CLI `scripts/play-turtle.lua`），[`src/autopets/turtle/run.lua:7`](../../src/autopets/turtle/run.lua#L7) 的内置回退对手只做 `for slot = 1, math.min(#bot.pets, 5 - #bot.team) do bot:buy(slot) end`，R2 买满 5 只 1 阶白板宠后永不合成/喂食/换阵，导致 **100.0% 碾压通关**，完全丧失难度曲线。
> - 客户端 Arena 的 `mp.new_ghost_pool` 在池空时默认调用 `bot.generate_ghost(self.catalog, round, random:next())`（[`src/autopets/turtle/multiplayer.lua:65`](../../src/autopets/turtle/multiplayer.lua#L65)），**未传入流派参数**，因此离线 Arena 对手 100% 固定为 `balanced`，玩家遇不到 `summon / scaling / snipe` 多样镜像。

---

### 1.3 好友 1v1 决斗实测（32 场，4×4 全配对 × 2 种子，双端 `room:request` 权威协议）

- **总体指标**：32 场全部以 `lives_depleted` 正常分胜负（`round_limits = 0`），平均对局 **8.44 轮**；1 号席胜场 **15/32（46.9%）**，无显著先手/座位偏差。

| 策略原型 | 总胜场（含镜像） | 非镜像胜率（12 场） | vs `summon` | vs `scaling` | vs `snipe` | vs `balanced` |
| --- | ---: | ---: | :---: | :---: | :---: | :---: |
| `summon` | 7 / 16 (43.8%) | **41.7%** (5/12) | 1/2 | 1/2 | 2/2 | 0/2 |
| `scaling` | 9 / 16 (56.2%) | **58.3%** (7/12) | 1/2 | 1/2 | 0/2 | 2/2 |
| `snipe` | 8 / 16 (50.0%) | 50.0% (6/12) | 2/2 | 0/2 | 1/2 | 0/2 |
| `balanced` | 8 / 16 (50.0%) | 50.0% (6/12) | 1/2 | 1/2 | 0/2 | 2/2 |

---

### 1.4 八人吃鸡锦标赛实测（24 房 / 192 席，每策略严格 48 席）

- **总体指标**：24 场八人房全部以 `last_player` 决出唯一冠军（`round_limits = 0`），平均每房 **15.92 轮**，排名 1–8 全覆盖无冲突。

| 策略原型 | 席位数 | 吃鸡率（第 1 名） | 前四率（Top 4） | 平均名次（理论均值 4.50） | 平均胜场 | 平均存活轮次 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `summon`（召唤） | 48 | 5 / 48 (10.4%) | **17 / 48 (35.4%)** | **5.21（最弱）** | 3.73 | 10.54 |
| `scaling`（养成） | 48 | 5 / 48 (10.4%) | **28 / 48 (58.3%)** | 4.19 | 4.94 | 11.98 |
| `snipe`（狙击） | 48 | 6 / 48 (12.5%) | 25 / 48 (52.1%) | 4.44 | 4.71 | 11.56 |
| `balanced`（均衡） | 48 | **8 / 48 (16.7%)** | 26 / 48 (54.2%) | **4.17（最优）** | **5.50** | **12.38** |

> **生态平衡诊断**：在 192 席样本中，**`summon` 前四率仅 35.4%（落后 `scaling` 22.9 个百分点，平均名次 5.21 明显劣势）**，而 `balanced` 与 `scaling` 统治榜单。但需注意：**这并非 Turtle Pack 召唤流本身弱，而是机器人无法换阵导致召唤流永远进不了 T4–T6 后期核心（Deer / Rooster / Turkey / Fly），被迫用 R1 购入的 2/1 Horse 与 1/3 Cricket 一直打到 R12+**（详见 §2、§3）。

---

## 2. 经济节奏与升阶曲线分析

### 2.1 全程经济利用率与操作分布（3,489 有效商店回合）

| 指标 | 标准机器人实测 | 反事实 Pivot 探针（32 场） | 解读 |
| --- | ---: | ---: | --- |
| 回合均起始金币 | `10.07` | `10.05` | 基础 10 金稳定；Swan 出场极少故额外金币微弱 |
| 回合均剩余金币 | `0.92` | `0.90`（R11） | 剩金集中在 0–1 金区间，基本无卡手死金 |
| **金币利用率** | **90.8%** | **~91%** | 10 金币结构（3+3+3+1 刷新）节奏紧凑 |
| `buy / combine / merge` | `1,963 / 2,701 / 363` | `391 / 225 / 1` | 标准机器人后期靠同种合成堆星，但几乎不换新种 |
| **`sell`（出售次数）** | **`0`（0.0%）** | **`211`** | **致命盲区**：标准机器人 0 出售，彻底锁死阵容演化 |
| `feed / reroll / freeze / move` | `5,220 / 2,283 / 43 / 2,699` | `447 / 77 / 5 / —` | 标准机器人 `freeze` 仅 0.012 次/回合，严重低估冻结价值 |
| 升级次数（Lv2 / Lv3） | `924 / 147` | — | 每 3.26 回合产生 1 次升级，升星体验流畅 |
| **升级奖励购入转化率** | **`15 / 1,071 (1.4%)`** | **`79.0%`** | **98.6% 奖励被浪费**：满编后无法腾位购入高一阶奖励 |

### 2.2 关键升阶节点成长曲线（R1 / R3 / R5 / R7 / R9 / R11）

| 回合（解锁阶 / 货架） | 样本数 `n` | 平均人数 | 阵容总攻血 | 平均阶数 | Lv2+ 占比 | Lv3 占比 | **T4–T6 占比** | 持装备占比 | 期末余金 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **R1**（T1 · 3宠1食） | 320 | 3.00 | 13.5 | 1.00 | 0.0% | 0.0% | 0.0% | 0.0% | 1.00 |
| **R3**（T1–2 · 3宠2食） | 320 | 4.79 | 31.0 | 1.14 | 7.5% | 0.0% | 0.0% | 21.2% | 0.77 |
| **R5**（T1–3 · 4宠2食） | 320 | 4.98 | 39.0 | 1.19 | 22.6% | 0.1% | 0.0% | 57.1% | 0.62 |
| **R7**（T1–4 · 4宠2食） | 301 | 5.00 | 49.1 | 1.19 | 36.1% | 0.7% | **0.0%** | 88.6% | 0.70 |
| **R9**（T1–5 · 5宠2食） | 226 | 5.00 | 62.5 | 1.21 | 50.7% | 4.2% | **0.0%** | 96.7% | 1.08 |
| **R11**（T1–6 · 5宠2食） | 157 | 5.00 | 77.7 | **1.24** | 62.3% | 8.3% | **0.0%** | **100.0%** | 1.43 |
| *[对照] Pivot 探针 R11* | *10* | *5.00* | ***83.2*** | ***4.58*** | — | — | ***82.0%*** | *68.0%* | *0.90* |

**经济节奏深层解读**：
- **R1–R5 曲线健康**：R1 稳定 3 宠（9 金 + 1 刷新余 1 金），R2–R3 迅速填满 5 格并开始出现 Lv2 与早期食物/装备，属性从 `13.5 → 31.0 → 39.0` 平滑爬坡。
- **R7–R11 货架解锁在标准 AI 中“空转”**：从 R7 开始，虽然商店按规格正确解锁 T4/T5/T6 并扩充到 4/5 宠格，但由于标准 AI 在 R3 已满 5 格且永不出售，后期 10 金币被迫不断投入刷新（均 0.65 次/回合）和 T1–T4 纯数值食物，R11 期末余金反而抬头至 `1.43` 金；而反事实探针在 R11 已平滑换代至 **4.58 均阶、82.0% T4–T6 占比、83.2 总攻血**，证明**货架扩格与升阶经济本身具备极强的构筑迭代激励**。

---

## 3. 106 项节点真实覆盖、孤岛排查与机器人盲区诊断

### 3.1 106 项节点真实活跃覆盖对比（标准机器人 vs 反事实换阵探针）

| 节点类别 | 规格总数 | 标准机器人真实活跃（2,049 战） | 反事实 Pivot 探针（32 场） | 标准机器人零出场 / 缺失清单 |
| --- | ---: | ---: | ---: | --- |
| 常规宠物 T1 | 10 | 10 / 10（冠军 10/10） | 10 / 10 | 无 |
| 常规宠物 T2 | 10 | 10 / 10（冠军 10/10） | 10 / 10 | 无 |
| 常规宠物 T3 | 10 | 10 / 10（冠军 7/10） | 10 / 10 | 无（仅极少数通过 R2–R3 合并空位进入） |
| **常规宠物 T4** | **10** | **0 / 10（0.0%）** | **10 / 10** | **全灭**：`bison, blowfish, deer, hippo, parrot, penguin, skunk, squirrel, turtle, whale` |
| **常规宠物 T5** | **10** | **0 / 10（0.0%）** | **10 / 10** | **全灭**：`armadillo, cow, crocodile, monkey, rhino, rooster, scorpion, seal, shark, turkey` |
| **常规宠物 T6** | **10** | **0 / 10（0.0%）** | **8 / 10** | **全灭**：`boar, cat, dragon, fly, gorilla, leopard, mammoth, snake, tiger, wolverine` |
| 稀有宠物 Sloth | 1 | 0 / 1（商店刷出 2 次） | 0 / 1 | 1/10000 概率实测刷出 2 次符合期望，因满编未买 |
| 召唤模板 Tokens | 7 | **4 / 7** | **7 / 7 (100%)** | 缺 `bus, chick, zombie_fly`（依赖 T4–T6 来源） |
| 常规食物 | 18 | **14 / 18** | **18 / 18 (100%)** | 缺 `sleeping_pill, melon, mushroom, steak` |
| 衍生食物 | 9 | **1 / 9** | 2 / 9 | 仅买过 `better_apple`；缺 `best_apple, bread_crumbs` 及 6 种牛奶（依赖卖鸽子/买奶牛） |
| 装备与状态 Perks | 11 | **7 / 11** | **11 / 11 (100%)** | 缺 `mushroom, steak, peanut, coconut`（`melon` 仅靠 T3 `ox` 偶尔触发） |
| **106 项合计** | **106** | **56 / 106（52.8%）** | **96 / 106（90.6%）** | **标准 AI 屏蔽了近半数 Turtle Pack 核心内容** |

### 3.2 热门出场排行揭示的生态畸形

标准机器人 2,049 场战斗 Top 10 出场宠物**100% 全是 Tier 1 宠物**（第 1 名 `fish` 2,191 次、第 2 名 `ant` 1,938 次、第 3 名 `otter` 1,851 次……甚至 4 只纯卖宠 `pig / duck / beaver / pigeon` 全部位列 Top 8，带着 0 触发的出售技能一直打到游戏结束）。

食物购买行为同样失真：
- `cupcake`（临时 +3/+3）购入率高达 **85.7%（907/1,058）**，高居第 2，仅因 [`src/autopets/turtle/bot.lua:82`](../../src/autopets/turtle/bot.lua#L82) 把临时属性和永久属性等价相加（`3+3=6` > 永久 `pear` `2+2=4` > 终局装备 `3`）；
- `canned_food`（商店永久 +1/+1）购入率 **86.7%（423/488）**——讽刺的是机器人从不买新宠，花 3 金买罐头几乎 0 收益！
- `melon / mushroom / steak` 在 R11+ 商店刷出后购买率为 **0.0%**，因为 [`src/autopets/turtle/bot.lua:81`](../../src/autopets/turtle/bot.lua#L81) 的条件 `(not food.perk or not pet.perk)` 阻止用 T6 顶级装备替换前期穿上的蜂蜜/骨头/大蒜/蛋糕！

### 3.3 机器人强度与盲区根因定位（`src/autopets/turtle/bot.lua`）

| 序号 | 严重度 | 代码位置 | 盲区描述与实测后果 |
| :---: | :---: | --- | --- |
| B1 | **P1** | [`bot.lua:48-92`](../../src/autopets/turtle/bot.lua#L48-L92) | **零出售逻辑（`sell=0`）**：满 5 格后永不卖低阶宠腾位，导致 T4–T6 宠物 0% 出场、升级奖励 98.6% 浪费、卖宠技能 0% 触发。 |
| B2 | **P1** | [`bot.lua:81`](../../src/autopets/turtle/bot.lua#L81) | **禁止装备覆盖**：`not pet.perk` 导致前期挂上 Honey/Meat Bone 后永远不换 Melon/Steak/Mushroom，终局肉度与爆发骤降。 |
| B3 | **P1** | [`bot.lua:77-83`](../../src/autopets/turtle/bot.lua#L77-L83) | **食物估值失真**：临时 Cupcake 得分高于永久 Pear/Melon/Steak/Chocolate；群食（Salad/Sushi/Pizza）未乘目标数；Canned Food 无视满编盲买；`sleeping_pill` 写死排除。 |
| B4 | **P2** | [`bot.lua:3-9, 104-112`](../../src/autopets/turtle/bot.lua#L3-L9) | **流派权重窄 + 站位盲目**：4 流派仅覆盖 21/60 宠（`snipe` 仅 5 宠且 4 只在 T3–T6）；除 5 只 `support` 外全按 `atk+hp` 排前排，不理解 Parrot/Tiger/Whale/Badger/Turtle/Shark/Snake/Dodo 的前后位置关系。 |
| B5 | **P1** | [`run.lua:7`](../../src/autopets/turtle/run.lua#L7) & [`multiplayer.lua:65`](../../src/autopets/turtle/multiplayer.lua#L65) | **Arena 对手源缺陷**：裸 `run.new` 退化为 1 阶白板木桩（100% 胜率）；客户端 `ghost_pool` 池空时只生成 `balanced` 一种流派，缺失多流派对手多样性。 |

---

## 4. 规则规格一致性核查与证据边界（对照 `TURTLE_PACK_SPEC.md`）

### 4.1 已验证一致项

1. **核心矩阵与边界断言**：实跑 [`tests/turtle/test_matrix_106.lua`](../../tests/turtle/test_matrix_106.lua) **22/22 通过**（106 节点、经典 Combo G01–G15、10/10 字节级一致回放、最大 3.00 ms/战）；实跑 [`tests/turtle/test_parity_edges.lua`](../../tests/turtle/test_parity_edges.lua) **106/106 节点匹配、424/424 检查通过、22/22 边界用例通过、0 跳过**。
2. **大规模真实对局不变量**：2,049 场标准战 + 探针战全程 0 空指针、0 死循环、0 熔断、0 属性越界（严格夹紧 `1..50` / 战斗扣血 `0..50`）、0 越阶刷货、0 货架格数偏差，Sloth 按 `1/10000` 概率在约 2 万次补货中自然出现 2 次，与 §5 规格吻合。
3. **跨运行时确定性**：Lua 5.3.6 与 Lua 5.4.6 在全量 64 Arena + 32 1v1 + 24 八人房 + 探针中产出完全一致的事件摘要与胜负序列（`digest = cd8ee33a`）。

### 4.2 细微实现观察与证据边界（明确标注，未改任何规则代码）

| 项目 | 位置 | 规格对照说明与证据边界 |
| --- | --- | --- |
| 商店 `end_of_turn` 装备顺序 | [`shop.lua:214-218`](../../src/autopets/turtle/shop.lua#L214-L218) | 规格 §8 写“先按攻序执行动物能力，再按攻序执行 Cake 与 Bread”；现行代码先按攻序执行动物能力，再按槽序遍历执行 Cake/Bread。因 Cake 仅自增 `cake_bonus`、Bread 仅自增 `+7 临时血` 且无连锁事件/RNG 消耗，**对外部状态无任何可观测差异**（记录留档，非缺陷）。 |
| Arena 镜像池自匹配风险 | [`run.lua:11`](../../src/autopets/turtle/run.lua#L11) & [`turtle_client_state.lua:219`](../../platform/turtle_client_state.lua#L219) | `run.lua` 调用 `pool:match(round, self.ghost_rng)` 未传 `exclude_player_id`；当前每局新建独立空池所以未触发，若后续接入跨局持久化镜像池，需透传 `player_id` 避免玩家打到自己上一局的镜像。 |
| Steam 原版线上对照 | 规格 §10 | 本次审计属于纯 Lua 离线规则引擎验证；Steam 实时客户端的构建号录制与原版逐帧对照属于独立 M3 外采流程，**不在本报告断言范围内**。 |
| 同期并行分支美术检查 | `tests/turtle/test_client_state.lua` | 本次体检期间外部并行模块 `art_turtle_t1_t3.lua:73` 正处于在途调整（旋转层超出 44×44 画布断言），本报告对 `turtle_client_state.lua` / `turtle_shop_controller.lua` / `turtle_petpedia.lua` / `turtle_ui_*.lua` 的结论基于静态代码全量审读与 stub 化只读脚本验证，待美术侧落定后再重跑 `test_client_state.lua` 完整闭环。 |

---

## 5. 产品完整性、文案与新手体验审查

逐一审读 [`platform/turtle_client_state.lua`](../../platform/turtle_client_state.lua)、[`platform/turtle_shop_controller.lua`](../../platform/turtle_shop_controller.lua)、[`platform/turtle_shop_viewmodel.lua`](../../platform/turtle_shop_viewmodel.lua)、[`platform/turtle_petpedia.lua`](../../platform/turtle_petpedia.lua)、[`platform/turtle_session_adapter.lua`](../../platform/turtle_session_adapter.lua) 及原生 UI 层 [`platform/turtle_ui_common.lua`](../../platform/turtle_ui_common.lua)、[`platform/turtle_ui_shop.lua`](../../platform/turtle_ui_shop.lua)、[`platform/turtle_ui_overlays.lua`](../../platform/turtle_ui_overlays.lua)、[`platform/turtle_ui.lua`](../../platform/turtle_ui.lua)，识别出以下具体可落地缺口：

### 5.1 <span style="color:#d93025">**[P1 标红]**</span> 影响核心玩法认知或功能可达性的体验缺口

1. **<span style="color:#d93025">[P1-UX-01]</span> 商店食物卡片标签 `FOOD_TAG` 存在 6 处数值造假/失实 + 2 处缺失（严重误导玩家决策）**
   - **定位**：[`platform/turtle_ui_common.lua:71-97`](../../platform/turtle_ui_common.lua#L71-L97)
   - **实测对照**：
     | 食物 ID | UI 卡片当前显示 `FOOD_TAG` | 规格 & 引擎真实效果 | 偏差影响 |
     | --- | --- | --- | --- |
     | `meat_bone` | **`+5攻`** | **`+3攻`**（[`perks.lua:3`](../../src/autopets/turtle/perks.lua#L3)） | 玩家高估前期骨头伤害 67% |
     | `canned_food` | **`商店+2/+1`** | **`商店+1/+1`**（[`foods.lua:21`](../../src/autopets/turtle/foods.lua#L21)） | 虚标攻击收益翻倍 |
     | `bread_crumbs` | **`+1/+1`** | **`+1攻`**（[`foods.lua:32`](../../src/autopets/turtle/foods.lua#L32)） | 误以为加血，实际 0 血 |
     | `chocolate_milk` | **`+2/+2`** | **`+1攻`**（[`foods.lua:33`](../../src/autopets/turtle/foods.lua#L33)） | 严重虚标（实为 +1 攻无血） |
     | `better_chocolate_milk` | **`+4/+4`** | **`+2攻`**（[`foods.lua:34`](../../src/autopets/turtle/foods.lua#L34)） | 严重虚标 |
     | `best_chocolate_milk` | **`+6/+6`** | **`+3攻`**（[`foods.lua:35`](../../src/autopets/turtle/foods.lua#L35)） | 严重虚标 |
     | `cake` / `bread` | **`nil`（退回 `"效果"`）** | **`回合末+1售价` / `回合末+7临血`** | 商店卡面看不出任何效果 |
   - **修复建议**：将 `FOOD_TAG` 全部与 `catalog.food_by_id` / `TURTLE_PACK_SPEC.md` 严格对齐，补全 `cake = "卖价+1/轮"`、`bread = "+7临血"`，并在自动化测试中新增 `FOOD_TAG` 与 `foods.lua` 一致性断言。

2. **<span style="color:#d93025">[P1-UX-02]</span> 商店 UI 写死仅渲染/绑定 2 个食物槽，导致 Worm / Pigeon 生成的衍生食物不可见且不可购买**
   - **定位**：[`platform/turtle_ui_shop.lua:227`](../../platform/turtle_ui_shop.lua#L227) & [`platform/turtle_ui.lua:156`](../../platform/turtle_ui.lua#L156)（`for i = 1, 2 do`）
   - **后果**：R3+ 常规 2 个食物槽已满时，蠕虫（`worm` 开轮追加苹果）和鸽子（`pigeon` 出售追加 1–3 份免费面包屑）会按 §5 规格把衍生食物追加到 `foods[3..5]`。ViewModel 已正确输出全部槽位，但原生 UI 仅渲染 `Food1..2`，玩家卖掉鸽子后**完全看不到也买不到免费面包屑**！同时奖励栏（[`turtle_ui_shop.lua:251`](../../platform/turtle_ui_shop.lua#L251)）仅渲染 `rewards[1]`，多奖励排队时无数量提示。
   - **修复建议**：食物区扩展支持衍生食物展示（例如在 UI 中提供溢出翻页/附加槽或把 `foods[3..5]` 以紧凑卡位渲染），奖励卡右上角在 `#shop_vm.rewards > 1` 时显示 `奖励 ×N` 队列角标。

3. **<span style="color:#d93025">[P1-UX-03]</span> 宠物头顶装备短标签 `PERK_SHORT` 沿用旧版键名（7/11 装备未命中）**
   - **定位**：[`platform/turtle_ui_common.lua:57-69`](../../platform/turtle_ui_common.lua#L57-L69)
   - **事实**：映射表里写的是 `melon_armor / garlic_armor / bone_attack / coconut_shield / extra_life / splash / weak`（旧版非 Turtle Pack 键名），真实 11 种装备仅命中 `honey / chili / steak / peanut` 4 项；其余 7 项（`melon / garlic / meat_bone / coconut / mushroom / cake / bread`）全部未命中，其中 `"带肉骨头"` 4 字退回易溢出窄标签。
   - **修复建议**：替换为 Turtle Pack 真实 11 键：`honey="蜜蜂", meat_bone="骨头", garlic="蒜甲", cake="蛋糕", bread="面包", chili="辣椒", melon="瓜甲", mushroom="蘑菇", steak="牛排", peanut="花生", coconut="椰盾"`。

4. **<span style="color:#d93025">[P1-UX-04]</span> 新手引导条首击即永久消失 + 自动食物提示文案与真实交互不符**
   - **定位**：
     - [`platform/turtle_ui_shop.lua:124-127`](../../platform/turtle_ui_shop.lua#L124-L127) 与 [`platform/turtle_shop_controller.lua:23`](../../platform/turtle_shop_controller.lua#L23)：`ToastBar` 优先显示 `vm.last_feedback.text`，但 `last_feedback` 在 `reset()` 或 `next_round()` 时从未清零，因此玩家整局点完第 1 下后，`beginner_tip`（升级奖励提示、冻结提示、空阵提示）就**永久不再出现**！
     - [`platform/turtle_petpedia.lua:196,199`](../../platform/turtle_petpedia.lua#L196-L199) 与 [`platform/turtle_shop_controller.lua:192-199`](../../platform/turtle_shop_controller.lua#L192-L199)：Tooltip 提示“**点击直接使用**”，实际交互需**首次点击选中、再次点击同一食物才执行使用**，容易让新手误以为点击无响应。
   - **修复建议**：(a) 在 `next_round()` 及 `start_mode()` 时清空 `last_feedback`（或增加 3 秒 Toast 过期计时后恢复显示 `beginner_tip`）；(b) 将群体/罐头食物提示改为“**再次点击直接使用**”，或在选中态底部主 CTA 明确出现“使用食物”按钮。

---

### 5.2 [P2] 产品完整性与打磨建议

1. **[P2-UX-01] 联机/断线错误码缺少中文映射**：[`platform/turtle_shop_viewmodel.lua:9-27`](../../platform/turtle_shop_viewmodel.lua#L9-L27) 未映射 `reconnect_expired`、`sequence_conflict`、`room_full`、`not_enough_players`、`invalid_request`、`invalid_command`、`invalid_mode`、`empty_slot` 等错误码，异常时会向用户展示裸英文 `"操作失败：reconnect_expired"`。建议补全全量中文错误表。
2. **[P2-UX-02] 八人吃鸡中途淘汰后缺少“快进终局”按钮 & 1v1 缺少“等待对手”横幅**：[`turtle_session_adapter.lua:189`](../../platform/turtle_session_adapter.lua#L189) 与 [`turtle_client_state.lua:298`](../../platform/turtle_client_state.lua#L298) 已实现 `can_fast_forward` 与 `fast_forward_room()`，[`turtle_client_state.lua:233`](../../platform/turtle_client_state.lua#L233) 已维护 `waiting_opponent`，但 `turtle_ui_overlays.lua` / `turtle_ui_shop.lua` / `turtle_ui.lua` 尚未绑定按钮与等待态遮罩。
3. **[P2-UX-03] 宠物技能中文文案跨阶格式不统一**：T1（10/10）、T2（8/10）、T4（9/10）带有“`触发时机：`”前缀，而 T3（10/10）、T5（10/10）省略前缀；且 [`t6.lua:146`](../../src/autopets/turtle/tiers/t6.lua#L146) `dragon` 混用英文 `"Tier 1"`（其余 59 宠全用中文 `"一阶"`/`"1 阶"`）。建议统一规范：**正文不再重复触发前缀**（由 UI 的 `trigger_label` 胶囊统一呈现），并将 `"Tier 1"` 统一为 `"1 阶"`。
4. **[P2-UX-04] 图鉴（Petpedia）缺少分阶快速筛选**：60 只常规宠在 6 格分页 UI 下需翻 10 页，`turtle_petpedia.lua` 底层已内置 `t1..t6` 桶与搜索能力，建议在图鉴页“宠物”Tab 下补充 `1~6 阶` 二级小标签以提升查阅效率。
5. **[P2-UX-05] 重玩与恢复闭环评估**：经审查 `Lobby → Start → Shop → Battle → Settlement → NextRound / Replay / Restart / ReturnToLobby → Continue` 主闭环完整且状态机健壮（重启自动递增 seed 防死循环，返回大厅后 `can_continue()` 准确恢复至商店/战斗/结算对应页）。仅需补齐上述 `fast_forward_room` 与 `waiting_opponent` 的 UI 闭环即可达到完整商业独立游戏体验标准。

---

## 6. 主动优化建议清单（供主控决策，严禁静默改数值）

> **边界声明**：本节所有数值或 AI 调优建议均**保持 Turtle Pack 106 项原始规则数值 100% 不变**，不触碰任何宠物/食物/装备的基础面板与机制定义，仅针对机器人策略与客户端体验层提出可安全落地的升级方案。

| 优先级 | 编号 | 目标模块 | 改造内容 | 预期收益 |
| :---: | :---: | --- | --- | --- |
| **P1** | **ACT-01** | `platform/turtle_ui_common.lua` | 修正 6 项 `FOOD_TAG` 失实数值、补全 `cake`/`bread` 标签、更新 11 项 `PERK_SHORT` 为真实 Turtle Pack 键名 | 消除商店/战斗核心数值误导 |
| **P1** | **ACT-02** | `platform/turtle_ui_shop.lua`、`platform/turtle_ui.lua` | 支持显示并交互 `foods[3..5]` 衍生食物槽位 + 多奖励 `×N` 角标 | 恢复 Worm / Pigeon 衍生食物完整可玩性 |
| **P1** | **ACT-03** | `src/autopets/turtle/bot.lua` | 为 4 大流派机器人补齐：(1) 低阶换高阶/奖励出售换阵决策；(2) 高阶装备覆盖低阶装备（按强度阶梯）；(3) 修正 Cupcake/群食/Chocolate/Canned Food/Pill 评分；(4) 扩充 4 流派 T4–T6 偏置表与基础站位意识 | 将自动对局生态覆盖从 **56/106 提升至 90+/106**，T4–T6 出场率从 **0% 升至正常区间**，修复 `summon` 在八人房垫底问题，大幅提升玩家中后期对抗乐趣 |
| **P1** | **ACT-04** | `src/autopets/turtle/run.lua`、`src/autopets/turtle/multiplayer.lua` | (1) `run.lua` 缺失 `ghosts` 时改用 `bot.play_turn` 而非 1 阶白板木桩；(2) `mp.new_ghost_pool` 池空回退生成镜像时轮换 4 大流派（按 seed 选取 `summon/scaling/snipe/balanced`）；(3) `run.lua` 透传 `exclude_player_id` | 修复 CLI Arena 100% 胜率漏洞，让单人 Arena 玩家可对战 4 种风格的高质量镜像 |
| **P1** | **ACT-05** | `platform/turtle_shop_controller.lua`、`platform/turtle_ui_shop.lua`、`platform/turtle_petpedia.lua` | 换轮时重置 `last_feedback`（或 Toast 超时淡出回显 `beginner_tip`）；修正自动食物“再次点击直接使用”文案 | 修复新手提示“一击即逝”与误导性点击文案 |
| **P2** | **ACT-06** | `platform/turtle_shop_viewmodel.lua`、`platform/turtle_ui_overlays.lua`、`platform/turtle_ui.lua` | 补齐 10+ 联机错误码中文文案；绑定八人房淘汰后“快进终局”按钮与 1v1“等待对手”提示；统一 T1–T6 技能文案格式与 `"1 阶"` 术语 | 完整收口联机体验与图鉴/提示专业度 |

---

## 7. 复验与交付文件清单

- 审计脚本：[`scripts/audit-turtle-balance.lua`](../../scripts/audit-turtle-balance.lua)
- 实证报告：[`docs/evidence/t06-gameplay-balance-report.md`](t06-gameplay-balance-report.md)
- 已严格遵守文件所有权：未改动 `src/autopets/turtle/` 或其他业务文件，未执行 `git commit`。
