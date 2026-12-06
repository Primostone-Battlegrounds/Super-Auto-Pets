# 小动物自走棋 · 千星奇域 Turtle Pack & 独立游戏级重制 REASONS Canvas (v3)

> **目标平台**：原神·千星奇域（Miliastra GIL），以 Steam 独立游戏级还原度、美术质感与战斗打击感为品质标准。  
> **基线提交**：`develop` (`40509e9`)，严格保护既有 `docs/design/revisions/v2.0.0/` 冻结资产与 `tests/design-contract.test.mjs` 门禁。

---

## 1. R — Requirements（需求、边界与验收条件）

### Scope In（必做）
1. **100% 确定性纯 Lua 领域引擎（兼容 Lua 5.3 / 5.4 与千星 32-bit Lua VM）**：
   - 无 `string.pack` 依赖、整数安全（不越 32-bit 有符号范围）、内置 `SeededRNG`（沿用/兼容 `autopets.rng`）。
   - **完整 SAP 优先级触发队列**：按当前攻击力从高到低触发，同攻用 `SeededRNG` 随机破平局（Seed 100% 可复现）。
   - **全量触发时机**：
     - 战斗阶段：`start_of_battle`、`before_attack`、`attacks`、`after_attack`、`hurt`、`faint`、`knock_out`、`friend_summoned`、`enemy_summoned`、`friend_ahead_attacks`、`friend_ahead_faints`、`friend_faints`。
     - 商店阶段：`start_of_turn`、`buy`、`sell`、`level_up`、`eat_food`、`friend_eats_food`、`friend_sold`、`buy_tier1_pet`、`friend_bought`、`roll`、`end_of_turn`。
   - **完整状态语义**：50/50 攻血封顶（最小值 1/1，受伤扣至 0 退场）、永久属性（`base_atk/base_hp`）与本轮临时属性（`temp_atk/temp_hp`，下轮清零）、持有装备/状态（`perk`：`honey`/`meat_bone`/`garlic`/`cake`/`bread`/`chili`/`melon`/`mushroom`/`steak`/`peanut`/`coconut`）、限次触发计数（`triggers_used`）、死亡统一清理与召唤原位占位、Tiger 复制身后触发、Whale 吞噬释放、Parrot 复制前方技能、最大触发深度熔断（`max_triggers = 256`）。
2. **完整商店状态机与 Arena / 多人循环**：
   - 5 格队伍（槽位 `1` 为最前排，面向右侧交战中心）、商店货架随回合动态解锁（T1 R1、T2 R3、T3 R5、T4 R7、T5 R9、T6 R11；宠物槽 R1-4 为 3 格，R5-8 为 4 格，R9+ 为 5 格；食物槽 R1-2 为 1 格，R3+ 为 2 格）。
   - 买/卖/刷/冻/换位/合并升星（Lv1→Lv2 需 2 经验即 3 只，Lv2→Lv3 需 5 经验即 6 只；升星掉落高一阶免费/可买奖励宠物槽）、喂食、生成食物（Milk / Apple / Bread Crumbs 等）、Sleeping Pill 商店内触发 Faint、Canned Food 永久商店加成、10 胜 / 5 命结算。
3. **Turtle Pack 全量 106 节点实现与 Lv1~3 矩阵验证**：
   - 60 只常规动物（Tier 1~6 各 10 只）+ 1 只稀有动物（Sloth）+ 7 种召唤物 + 18 种常规食物 + 9 种额外生成食物 + 11 种装备/状态。
   - 完整定义见 [TURTLE_PACK_SPEC.md](TURTLE_PACK_SPEC.md)。
4. **千星原生独立游戏级美术、UI 与 Game Feel 重制**：
   - 严格遵循 [ART_BIBLE.md](ART_BIBLE.md) 与千星原生控件/16 层几何图元预算。
   - 彻底告别灰蒙素面板，升级为明快阳光草地 + 暖木商店托盘 + 锐利粗描边高对比轮廓动物与食物 + 红蓝金盾攻血/装备/等级徽章 + 不遮挡技能卡 + 丝滑拖拽反馈。
   - 独立战斗演出编排层：冲撞蓄力回弹（Lunge & Recoil）、受击闪白与微震屏、技能触发高光脉冲、投射物/伤害/增益飘字、退场消散与召唤出现动效、1x/2x/3x 倍速与跳过、完整交互与战斗音效钩子。
5. **千星联机、GIL 隔离构建与 Beyond Simulator 真机前截图验收**：
   - 保持 `autopets.duel` / `autopets.room` / `platform/game-native.mjs` 兼容与升级；
   - 隔离构建 `.gil`（`MILIASTRA_ALLOW_LIVE_WRITE=0`），通过 `Beyond Simulator` 在 `1600×900`（PC）与 `1280×720`（Compact/Mobile）真实运行并导出 PNG，经独立评审子代理逐屏审图通过。

### Scope Out（明确不做）
- 不做非千星发行（不做 Steam/Web 商业包、不做内购/账号系统）。
- 不塞入非 Turtle Pack 扩展包宠物/食物。
- 不修改已冻结的 `docs/design/revisions/v2.0.0/` 资产（保证既有 `design-contract.test.mjs` 全绿）。
- 不触碰官方正式存档（始终 `MILIASTRA_ALLOW_LIVE_WRITE=0`）。

### DoD（可验证验收条件）
- `Given` 任意固定种子与两支满编 Turtle Pack 队伍，`When` 重复结算 10 次（跨 Lua 5.3 与 Lua 5.4），`Then` `BattleEvent[]` 序列与胜负 100% 字节级一致，且单局纯引擎结算 `< 50ms`。
- `Given` Turtle Pack 全部 60 宠物 + Sloth + 7 召唤 + 18 食物 + 9 生成食物 + 11 装备，`When` 运行 `tests/turtle/` 全套单测，`Then` 100% 覆盖 Lv1~3 行为及经典 Combo 边界（Whale+Deer/Tiger、Badger 溅射、Honey+Bee、Hedgehog+Blowfish、Rooster+Turkey+Fly、Parrot+Tiger、Mushroom+Scorpion 等）并在 Lua 5.3 与 5.4 全通过。
- `Given` 通过隔离 MCP 构建 GIL 并在 Beyond Simulator 运行完整流程，`When` 导出 1600×900 与 1280×720 截图送独立评审子代理，`Then` 零运行时异常、零零行不可见文本、无遮挡错位、画面与动效层级达到独立游戏品质并获 `APPROVE`。

---

## 2. E — Entities（核心领域实体与 SSOT）

- **唯一数据源（SSOT）**：所有规则、数值、商店、队伍、战斗状态与事件序列**唯一由 `src/autopets/turtle/` 持有与修改**。
- **`platform/` 与 UI**：只读取快照与 `BattleEvent[]` 渲染演出，严禁私自篡改任何游戏数值或战斗结果。
- **核心数据结构契约（所有并行切片必须严格遵守）**：
  - `PetInstance`：
    ```lua
    {
      uid = integer,            -- 会话内单调递增正整数
      id = string,              -- 物种 ID，如 "ant", "deer"
      side = "player"|"enemy",  -- 战斗内归属
      slot = integer,           -- 1..5（1 为最前排）
      base_atk = integer,       -- 永久攻击 (1..50)
      base_hp = integer,        -- 永久生命 (1..50)
      temp_atk = integer,       -- 本轮临时攻击
      temp_hp = integer,        -- 本轮临时生命
      attack = integer,         -- 战斗中实时攻击 (1..50)
      health = integer,         -- 战斗中实时生命 (0..50)
      max_health = integer,     -- 战斗中最大生命
      xp = integer,             -- 累计经验 0..5 (0-1:Lv1, 2-4:Lv2, 5:Lv3)
      level = integer,          -- 1..3
      perk = string|nil,        -- "honey"|"meat_bone"|"garlic"|"cake"|"bread"|"chili"|"melon"|"mushroom"|"steak"|"peanut"|"coconut"|nil
      triggers_used = integer,  -- 限次技能计数（如 Gorilla/Fly/Elephant）
      copied_id = string|nil,   -- Parrot 复制的物种 ID
      swallowed = table|nil,    -- Whale 吞噬的宠物快照 {id, level, attack, health}
      frozen = boolean|nil,     -- 仅商店槽位使用
    }
    ```
  - `BattleEvent`（确定性帧流，前端纯演播）：
    - `type`: `"start"` | `"skill"` | `"attack"` | `"damage"` | `"buff"` | `"perk"` | `"summon"` | `"faint"` | `"knock_out"` | `"snipe"` | `"swallow"` | `"transform"` | `"result"`
    - 必备字段：`seq`（全局递增序号）、`strike`（0 为开场阶段，>=1 为交锋轮次）、`side`、`slot`、`uid`、`id`、`board`（关键状态变化后双方快照）。
  - `AbilityRegistry` 注册表契约（供 M3 五路并行 Tier 实现零冲突挂载）：
    ```lua
    -- src/autopets/turtle/tiers/t1.lua .. t6.lua 均返回数组，每项为：
    {
      id = "ant",
      name = "蚂蚁",
      en_name = "Ant",
      tier = 1,
      attack = 2,
      health = 2,
      trigger = "faint", -- 对应标准触发名，支持数组（如多触发）或 nil（无技能如 Sloth）
      desc = {
        [1] = "阵亡：使 1 名随机友军获得 +2/+1。",
        [2] = "阵亡：使 1 名随机友军获得 +4/+2。",
        [3] = "阵亡：使 1 名随机友军获得 +6/+3。",
      },
      -- 战斗技能函数：fn(ctx, pet, level, payload)
      -- 商店技能函数：shop_fn(ctx, pet, level, payload)
      fn = function(ctx, pet, level, payload) ... end,
    }
    ```

---

## 3. A — Approach（技术策略与权衡）

- **数据驱动 + 注册表 + 确定性优先级队列**：
  - 放弃“边播动画边算逻辑”的耦合方案，换取 100% 确定性双运行时单测、任意 1x/2x/3x 倍速/步进/跳过回放以及联机零分叉。
- **并行零冲突模块拆片**：
  - `src/autopets/turtle/` 按引擎内核、商店状态机、T1/T2/T3/T4/T5/T6、食物与装备拆分成独立文件，每片生产代码严格 `<= 400` 行、`<= 10` 文件。
- **千星原生视觉与 Juice 编排**：
  - 美术资产严格遵守 44×44 画布、16 层图元预算与统一色板；打击感（冲撞回弹、闪白、微震、粒子、飘字、音效钩子）独立成表现层模块 `src/autopets/juice.lua` + `platform/` 适配器，零业务污染。

---

## 4. S — Structure（目录结构与依赖方向）

```text
src/autopets/
  turtle/
    constants.lua       -- 50/50 封顶、触发优先级、槽位与阶数解锁表
    state.lua           -- PetInstance / Team / 50/50 夹紧 / 深拷贝 / 快照
    perks.lua           -- 11 种装备/状态伤害修正与触发钩子
    queue.lua           -- 优先级触发队列（高攻先手、同攻 SeededRNG、深度熔断）
    engine.lua          -- BattleEngine（open_battle、collide、hurt/faint/summon/ko 闭环）
    shop.lua            -- ShopState（买/卖/刷/冻/换位/合并升星/喂食/商店技能/回合推进）
    run.lua             -- 10 胜 / 5 命完整单局控制器 + Ghost 对手/合法 Bot 接入
    catalog.lua         -- 聚合 T1..T6 + Sloth + tokens + foods + perks
    tiers/
      t1.lua            -- Tier 1 (10 pets)
      t2.lua            -- Tier 2 (10 pets)
      t3.lua            -- Tier 3 (10 pets)
      t4.lua            -- Tier 4 (10 pets)
      t5.lua            -- Tier 5 (10 pets)
      t6.lua            -- Tier 6 (10 pets + Sloth)
    tokens.lua          -- 7 种召唤模板
    foods.lua           -- 18 种常规食物 + 9 种额外生成食物
  art_palette.lua       -- 独立游戏级色板与图元辅助
  art_turtle.lua        -- 全 Turtle Pack 宠物/召唤/食物/装备千星 16 层图元定义
  juice.lua             -- 纯数据战斗演出时间轴编排（冲撞/闪白/震屏/飘字/粒子/音效事件）
platform/               -- 千星原生 UI 布局、表现播放、联机节点图与 GIL 构建
tests/turtle/           -- 纯 Lua 5.3/5.4 单测、全 106 节点矩阵、经典 Combo 与性能测试
```

**强制依赖方向**：
- `platform/` -> `src/autopets/`
- `src/autopets/juice.lua` -> `src/autopets/turtle/`（只读事件）
- `src/autopets/turtle/engine.lua`, `shop.lua` -> `src/autopets/turtle/{constants,state,perks,queue,catalog}.lua` + `src/autopets/rng.lua`
- **严禁 `src/autopets/` 任何文件引用 `platform/`、`game`、`Enum`、DOM、文件 IO 或外部进程！**

---

## 5. O — Operations（里程碑与并行 Headless Codex 派发波次）

| 波次 | 里程碑 | 并行 Worktree 切片 | 生产代码预算 |
| --- | --- | --- | --- |
| Phase 0 | 仓库盘点 + 三文档落盘 | `REASONS-v3.md` + Codex 并行生成 `TURTLE_PACK_SPEC.md`、`ART_BIBLE.md` | 文档切片 |
| Wave 1 | M1 核心战斗引擎 + M2 商店状态机 | 2 路并行 Codex (`wt-m1-engine`, `wt-m2-shop`) | 每片 <= 400 行 |
| Wave 2 | M3 Turtle Pack 全量 106 节点 | 5 路并行 Codex (`wt-m3-t1t2`, `wt-m3-t3`, `wt-m3-t4`, `wt-m3-t5`, `wt-m3-t6food`) | 每片 <= 400 行 |
| Wave 3 | M4 千星美术/UI 重制 + M5 战斗演出 Juice | 3 路并行 Codex (`wt-m4-art`, `wt-m4-ui`, `wt-m5-juice`) | 每片 <= 400 行 |
| Wave 4 | M6 联机与 GIL 集成 + M7 Simulator 全链路截屏验收 | 集成 + 隔离 GIL 构建 + Beyond Simulator 截屏 + 独立评审子代理 | 全链路闭环 |

---

## 6. N — Norms（跨模块规范）
- 严格 TDD（先写失败测试 RED → 最小实现 GREEN → 清理重构 REFACTOR）。
- 每次派发 Headless Codex 必附带对应级别 REASONS Canvas 与明确文件所有权，生产代码严格 `<= 400` 行 / `<= 10` 文件。
- 所有 Lua 代码必须在 `lua5.4` 与 `lua5.3`（Fengari）双运行时下全绿，禁止使用 `string.pack` 或依赖 64 位整数溢出。

## 7. S — Safeguards（红线）
- 单局纯引擎战斗结算 `< 50ms`；最大触发深度 `256` 熔断防死循环。
- 严禁 Mock 核心结算逻辑；严禁 `TODO`、占位方块、静音无反馈、零行不可见文本、运行时报错。
- 任何未通过实跑验证及独立评审子代理 `APPROVE` 的变更，严禁合入集成主线。
