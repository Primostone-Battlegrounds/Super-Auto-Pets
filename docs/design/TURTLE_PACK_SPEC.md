# 小动物自走棋 · Turtle Pack 规则规范

## 1. 数据基线与实现边界

成员与动物数值采用 [Turtle 研究覆盖表](TURTLE-COVERAGE-v1.md) 锁定的 `sap-turtle-grounded-2026-03-16` 历史档案。`PetInstance`、`BattleEvent` 和 `AbilityRegistry` 沿用 [REASONS v3](REASONS-v3.md) 的字段。Ant 为 2/2，三级增益采用历史行的 +1/+1、+2/+2、+3/+3。

106 个节点由 `(类别, id)` 唯一识别。常规动物和 Sloth 属于 `pet`，召唤模板、食物、装备各用 `token`、`food`、`perk`。Worm 生成的普通 Apple 共用 `food.apple`。生成、复制和复活均使用本规范的目录和实例状态。

2026-03-16 是档案标签。覆盖表保留 `turtle_research_facts.json` 的历史 SHA-256 和目录出处。Steam 构建号与普通 Arena 轨迹按 M3 验收流程采集。本文为同攻抽样、原位召唤排序、商店容量冲突、比例取整和复制状态提供项目判定。Rat 的静默召唤、Tiger 受原技能限次约束见官方 v44，Mushroom 继承已用次数见官方 v37。[Steam 官方公告](https://steamcommunity.com/app/1714040/announcements/) · [Grounded 触发顺序](https://groundedsap.co.uk/Article.aspx?ID=11) · [Grounded 食物索引](https://groundedsap.co.uk/Foods.aspx)

## 2. Lua 契约

- `PetInstance` 字段为 `uid, id, side, slot, base_atk, base_hp, temp_atk, temp_hp, attack, health, max_health, xp, level, perk, triggers_used, copied_id, swallowed, frozen`。每侧有五个固定槽，按 1 至 5 从前到后读取，各槽可独立留空。队伍计数按实际占用，存档、对手快照和战斗回放保留绝对槽位。`uid` 单调分配。双队快照若来自独立 UID 域，保留首次出现的 UID，按己方后敌方、各队前到后给冲突项分配新 UID。新实例分配新 UID。`frozen` 仅用于货架。
- 永久攻血各夹紧至 1..50，商店有效攻血为永久加临时值后夹紧至 1..50，溢出舍弃。战斗深拷贝锁定阵容，用有效攻血初始化 `attack, health, max_health`。战斗加血同时提升当前和最大生命，各自封顶 50。扣血最低至 0，生命为 0 立即失去活体资格。战斗效果仅本场有效，商店技能增益默认永久，标明临时的效果于下轮清空。
- `xp` 为累计 0..5，0–1 为 Lv1、2–4 为 Lv2、5 为 Lv3。直接生成指定等级时，经验取该级门槛 0、2、5。`perk` 单槽，授予即覆盖。`triggers_used` 记当前主技能已用次数。复制技能的计数和 Wolverine 的受伤累积由上下文按 `(uid, skill_id)` 持有。`copied_id` 记录能力所属物种。`swallowed` 保持首条 `{id, level, attack, health}`，额外吞入项按序置于 `swallowed.extra`。
- `tiers/t1.lua` 至 `t6.lua` 各返回数组。注册项字段为 `id, name, en_name, tier, attack, health, trigger, desc, fn, shop_fn`。`trigger` 取字符串、字符串数组或 `nil`，`desc[1..3]` 逐级取表中语义。签名为 `fn(ctx, pet, level, payload)` 和 `shop_fn(ctx, pet, level, payload)`，无对应处理器时用 `nil`。`t6.lua` 收录 `sloth`，属性为 `tier=1, rare=true`。召唤目录用 `token=true`。
- 技能由内核提交效果。公共操作为 `ctx:friends(pet)`、`ctx:enemies(pet)`、`ctx:sample(candidates, count)`、`ctx:buff(target, atk, hp, lifetime)`、`ctx:damage(source, hits)`、`ctx:remove_health(source, targets)`、`ctx:set_perk(target, id)`、`ctx:summon(source, spec)`、`ctx:faint(target, cause)`。友军列表排除自身。`hits` 为 `{target, amount, kind}[]`，`kind=attack|splash|ability`。扣血列表为 `{target, amount}[]`。`spec` 提供 `id, side, anchor`，可指定 `level, attack, health, perk` 覆盖模板。商店另提供 `ctx:add_gold(n)`、`ctx:stock_food(id, count, price, mode)`、`ctx:buff_shop_pets(atk, hp, future)`、`ctx:discount_food(amount)`。货架生成模式为 `append|replace`。`ctx:set_copy(pet, copied_id)` 更新复制记录。`ctx:swallow(pet, target, level)` 原子地写入吞入记录并请求阵亡，`ctx:release(pet, anchor)` 消费记录并登记原位召唤。Tiger 的被动由队列读取当前有效技能并复制调用，技能函数无需自行查找 Tiger。

| 触发名 | 派发条件与接收者 |
| --- | --- |
| `start_of_battle` | 对初始上场的活体登记一次。 |
| `before_attack` / `attacks` / `after_attack` | 每次有效交锋的双方前排各自触发，依次为锁定对手后、提交伤害前、提交伤害后。 |
| `hurt` / `friend_hurt` | 实际扣血后，存活受害者获 `hurt`。其他存活同队动物各获一次 `friend_hurt`，致死伤害也计入友军受伤。 |
| `faint` / `friend_ahead_faints` / `friend_faints` | 分别通知阵亡者、同批扣血前紧邻其后的存活友军、其他所有存活友军。后一触发对每名阵亡者各派发一次。 |
| `knock_out` | 对每名被击倒的敌人，通知造成致命伤害的来源。该来源同时阵亡时，仍可执行有合法目标的效果。 |
| `summoned` / `friend_summoned` / `enemy_summoned` | 成功入场时分层结算入场者、其他友军及对手。同层按实时攻击和种子确定顺序，每层执行前复核监听者存活。Rat 对敌召出的 Dirty Rat 走静默入场。 |
| `friend_ahead_attacks` | 发出普攻后，通知碰撞前紧邻攻击者身后的同队活体。 |
| `buy` / `friend_bought` / `buy_tier1_pet` | 货架交易完成后，依次通知购入动物、其他友军及其中的 Tier 1 购买订阅者。 |
| `sell` / `friend_sold` | 卖出单位离场并支付售价后，依次通知售出者、其他存活友军。 |
| `level_up` | 每跨过一个等级门槛派发一次，附升级前后等级。跨两级按先 Lv2 再 Lv3 结算。 |
| `before_food_apply` / `eat_food` / `friend_eats_food` | 先修正一次食物交易数值。食物应用后，对每个选中目标通知进食者和友方进食订阅者。后者包括进食者自身。 |
| `roll` / `start_of_turn` / `end_of_turn` | 分别在付费刷新完成、新轮补货完成、阵容锁定前派发。 |
| `friend_ability_repeated` | Tiger 被动订阅，当前方紧邻友军的战斗技能执行后登记追加调用。 |

`summoned`、`friend_hurt`、`before_food_apply` 和 `friend_ability_repeated` 是 Turtle 注册表的补充键。标准触发与战斗事件类型保持 v3 契约。`payload` 以 `trigger, subject, source, target, cause` 为通用字段，按事件增加 `amount, food_id, old_level, new_level, origin_slot, echo`。`subject` 是产生触发的实例，`source` 是致因实例或 `nil`。位置关系由事件快照确定，应用效果时按 UID 复核合法性并读取即时属性。`payload.neighbors` 提供触发时前、后紧邻实例，`payload.anchor` 是阵亡清理保留的原位锚点。触发时尚无目标的能力交给技能选择器，目标缺失时跳过。

`BattleEvent.type` 取 `start, skill, attack, damage, buff, perk, summon, faint, knock_out, snipe, swallow, transform, advance, result`。每条包含 `seq, strike, side, slot, uid, id, board`。`seq` 从 1 连续递增，开场 `strike=0`，首次交锋为 1。全局事件使用 `side="player", slot=0, uid=0, id=""`。个体动作主体取发起者，`damage/buff/perk/faint/summon/transform` 取被作用者。离场主体沿用最后槽位。`board` 是事件提交后双方活体的独立快照，按槽位排序。`advance` 记录全体前移后的快照，按 UID 对应移动前后的实例。`skill` 附 `trigger, skill_id, level, echo`，`damage` 附 `source_uid, kind, raw, blocked, amount`，`attack/knock_out` 附 `target_uid`，`summon` 附 `source_uid, origin_slot`，`result` 附 `outcome=win|loss|draw`，均从 `player` 视角。完全格挡仍产出 `damage`。`buff` 附 `attack_delta, health_delta`，取提交的实际变化。`perk` 附 `old_perk, new_perk`，`swallow` 附 `target_uid, release_level`。直接减血用负 `health_delta` 的 `buff` 记录。`snipe` 表示 Mosquito、Dolphin、Elephant、Blowfish、Crocodile、Rhino、Leopard 或 Snake 的定向伤害，每个命中先记 `snipe` 再在 `damage` 记扣血，附 `target_uid`。`transform` 表示身份变化，Parrot 复制由 `skill` 表达。商店在领域内部复用触发，战斗帧流由战斗入口创建。

### 顺序与 RNG

商店和战斗分别由宿主提供种子，复用 `autopets.rng.new(seed)`。随机候选稳定排序为己方后敌方、前到后、UID、登记序，目录候选采用各表行序。抽样用 `rng:int(1,n)`，无放回时删除命中项并保留余项顺序。零个、唯一候选或者全取均直接返回。用于解决属性相等的单目标选择只在并列组内抽样。比例先乘整数百分数再整除 100。正攻比例伤害和 Chick 攻击至少为 1。

先按阶段、事件门类排序。同门类每次取当前攻击最高的能力，商店使用有效攻击，阵亡者用离场前攻击。最高攻击并列时抽取一条，再比较余项。登记后的能力在执行前复核存活、阶段、次数与目标。商店的无副作用 `shop_ready` 检查在每次比较攻击前运行，额度、目标和容量变化可改变有效候选。仅有效同攻并列消费随机状态。注明逐发的能力每次重选目标并结清该发反应。单次多目标能力只扣一次。单次召唤满格而失败时保留次数。每个开场、交锋或商店命令最多执行 `max_triggers=256` 次能力与装备钩子，含 Tiger 追加。再激活时战斗结束为 `result(draw, reason="trigger_limit")`，商店回滚本次指令和随机状态。


## 3. 战斗结算

1. 独立复制双方队伍并保留空槽。发出 `start`，登记开场技能并按优先级执行。每次技能提交后先处理其反应再继续开场队列。期间召出的宠物可以响应后续事件，其开场技能本局不登记。开场阶段允许技能导致的局部移位，系统统一前移须等连锁全部结清。任一方暂时全灭时，仍处理待登记或已登记的阵亡及复活反应。[Steam Update 0.28](https://store.steampowered.com/news/app/1714040/view/3689065475857403445)
2. 双方各取最前活体作为交锋对象。按 `before_attack`、`attacks` 顺序完成能力与反应。任一锁定对象在提交碰撞前离场时，取消该次碰撞并重新找前排。高攻先手适用于同类技能。双方普通攻击共享一次碰撞快照，互相伤害同时提交。
3. 发出双方 `attack` 按攻击降序，同攻抽签一次决定先后。提交该批所有命中，再处理 `after_attack`、`friend_ahead_attacks`、`hurt`、`friend_hurt`。`after_attack` 的来源须在碰撞后存活。`friend_ahead_attacks` 的攻击者可在碰撞中阵亡。每条反应执行时复核目标。处理完这些反应，再收集并清理该批所有零血实例。
4. 一次技能中同时列出的多个命中共用一批。连续多发的能力每发独立结算。批内先记录位置与攻击方原始伤害，再按来源提交顺序和目标槽序依次结算格挡与扣血。装备消耗立即对同批后续命中生效。批内所有扣血提交后才派发反应。处理碰撞的后置攻击反应时，新伤害造成的零血单位并入当前清理批。每只实例只登记一次退场。
5. 每次清理先记录双方退场原槽与邻位，从双方队形统一摘除零血动物，再按双方原槽顺序记 `faint`。先按攻处理 `faint` 中的伤害、增益和装备等非召唤部分，再处理 `friend_ahead_faints`，之后结算 `faint` 的召唤作业，再处理 `friend_faints` 与 `knock_out`。某个效果造成新一批阵亡时，完成该效果提交并建立下一清理批，新批优先清空至稳定状态，再续跑外层清理。所有活体能力均复核是否仍存活。
6. 阵亡召唤按阵亡者原槽升序，跨队同槽时按对应阵亡者攻击降序并以 RNG 破同攻。单个原槽先结算本体召唤与其 Tiger 追加，再结算 Honey 或 Mushroom。在稳定的队形锚点插入生成物，原槽前后的幸存者相对顺序保持不变，同锚点后生成者排在该锚点已成功生成者之后。只按当前活体计容量，即使原来五格全满，清掉双亡后也可用腾出的格。多份生成逐只尝试，成功后立即处理该只的召唤反应，再尝试下一只。Rat 的生成目标为对手最前，同次复制的多个 Dirty Rat 按生成序占据前列。Fly 由友军阵亡触发，使用对应原槽锚点。
7. 每个完整开场或交锋结束后判定胜负。仅己方存活为胜，仅敌方存活为败，双方全空为平。两方都有动物时统一前移，保留各自相对顺序，以稳定 UID 和新槽位呈现并选定下一对最前活体。连续 256 次交锋仍无法结束时以 `result(draw, reason="strike_limit")` 终止，避免两个可持续补血阵容占住演出。

### 伤害、状态与击倒

- 普攻主命中从双方当前攻击读取，附加 Meat Bone 或 Steak 后可超过 50 点伤害。Chili 对碰撞前敌方第二槽产生独立的 5 点溅射。技能命中不享受攻击装备。实际扣血取格挡后伤害与当前生命的较小值。0 点伤害无受伤触发。所有生命与装备变更后才记录本批伤害快照。
- 正伤害先由受击装备修正。Garlic 最低留 1，Melon 与 Coconut 可归零。Peanut 检查普攻主命中格挡后是否仍为正，满足时该次普攻使目标生命归零。Skunk 和 Wolverine 的直接减血跳过装备、受伤和伤害来源击倒奖励，目标最低留 1。Sleeping Pill 与吞噬直接设置阵亡，跳过伤害、受伤和击倒奖励。
- 普攻、溅射和技能致死均可产生击倒，来源与目标须敌对。一次范围伤害击倒多个敌人时各登记一次。阵亡的 Hippo 无法自增，阵亡的 Rhino 仍可继续向场上敌人发射。Rhino 技能击倒可继续登记新的 `knock_out`。无有效敌人时结束该链。

## 4. 复制与复活

- **Parrot** 的本体始终在商店执行复制能力。`end_of_turn` 取结算时紧邻前方的友军，写入其有效战斗技能的物种 ID。若前方是 Parrot，取它在当前回合开场锁阵前已经取得的 `copied_id`。目标缺失或无战斗技能时清除记录。战斗中由 Parrot 的 UID、槽位、攻击和生命执行被复制技能，技能等级取 Parrot 自身。复制不继承目标装备、吞噬记录或计数。战斗副本结算后，新轮清除商店复制记录。
- **Tiger** 位于技能来源紧邻身后时，使该友军按 Tiger 的有效等级额外执行一次。来源仍为原有 UID，载荷保留触发时的事件关系，目标按技能规则重新选取。关系在触发登记时锁定，Tiger 执行追加前必须存活。Tiger 已随邻居退场时不追加。Parrot 复制 Tiger 可提供同一被动，每次原技能最多追加一次，追加不再次触发 Tiger。自带装备、开场登记本身以及商店技能均不可被 Tiger 追加。重复与原技能共享来源实例的计数，用原技能持有者等级决定总上限。逐发数量由追加调用的有效等级决定。
- **Whale** 每次有效开场结算吞眼前最近的存活友军。记录其物种、吞入瞬间攻血与本次调用所用的技能等级。被吞者立即排入正常阵亡清理，原技能和装备照常触发。Tiger 追加时可继续吞此时最近的友军。Whale 自身阵亡时，每条吞入记录释放一次，按吞入顺序从 Whale 原位尝试。召出的物种用目录基础攻血和记录的等级，清除吞前装备、临时值、复制和限次计数。恢复模板固有装备并运行自身入场能力。单个吞吐记录只消费一次，Tiger 不复制已经消费的释放。该基础属性口径服从本项目需求，社区 Whale 页记录过保留入吞属性的行为。[Whale 社区观察](https://superautopets.wiki.gg/wiki/Whale)
- **Mushroom** 在原位生成同物种同等级的 1/1 新实例。保留累计经验和当前物种主技能的已用次数，去掉已消耗的 Mushroom、临时属性、吞噬和复制记录。新实例运行默认装备与自身召唤能力，因此复活的 Scorpion 获 Peanut。由 Mushroom 在商店产生的实例继承本轮限次，进入下一轮后统一重置。
- 战斗内首次出现的实例限次从 0 开始，Mushroom 例外。商店开始新轮时清零商店计数，建立战斗副本时单独开启战斗计数。`每战`、`每轮` 与 `每次技能` 三种范围按表中所在阶段计数，跨 UID 的限制另行注明。

## 5. 商店与回合

| 回合 | 已解锁动物与食物 | 普通宠物格 | 普通食物格 |
| --- | --- | ---: | ---: |
| 1–2 | Tier 1 | 3 | 1 |
| 3–4 | Tier 1–2 | 3 | 2 |
| 5–6 | Tier 1–3 | 4 | 2 |
| 7–8 | Tier 1–4 | 4 | 2 |
| 9–10 | Tier 1–5 | 5 | 2 |
| 11+ | Tier 1–6 | 5 | 2 |

- 新轮先加回合，再清空临时属性、复制、计数与旧轮未冻结货架，重置金币为 10，按本轮槽数顺序补普通宠物格和食物格，最后结算 `start_of_turn`。付费刷新消耗 1 金，先补宠物后补食物，再触发 `roll`。回合开始和刷新均从各自已解锁的常规目录逐格等权、有放回抽取。普通宠物补货至少有一格时，先抽 `rng:int(1,10000)`，命中 1 时最左待补宠物格用 Sloth 替换，其他格照常抽。空货架不可喂食或购买，失败命令保持金币、货架、队伍、装备、经验、技能计数、已提交事件和 RNG。熔断回滚恢复原有对象及其值，使客户端持有的商品与实例标识继续有效。固定格索引用于冻结与交易，消耗留空直到补货。每轮一次 `end_of_turn`，结算后锁队。普通 Arena 从 5 命开始，胜利 +1 胜，失败 −1 命，平局保持，先到 10 胜或 0 命结束。
- 宠物普通售价 3 金，出售返还自身等级加 Cake 累积，Pig 再给技能金币。冻结保留货架条目，解冻可被下一次补货替换。购入时精确落在指定空槽，触发自身入场、友军召唤和购买事件。同物种目标接受购买合并，满队也允许，仍触发购买类能力、不派发召唤。购买到异种目标拒绝且保留完整交易状态与 RNG。队内移动到空槽清除源槽，异种交换，同种合并到目标并清除源槽。同槽操作和取消无副作用。队内合并仅发升级类触发。售出、调位、合并和药丸造成的阵亡保留其他队友槽位，技能引起的合法局部移位照常结算。
- 同物种合并保留目标 UID、槽位和已用技能次数，装备优先取目标，目标没有装备时继承源装备，然后吸收源条目。经验为 `min(5, target.xp + source.xp + 1)`，此处以仓库累计 `xp` 为准。双方永久攻血分别取较高的一项各 +1 再封顶。临时攻血按分量各取较高的一项，再按合并后永久属性剩余空间夹紧。商店购买合并到 Lv3、队内以 Lv3 为源或目标以及两只 Lv3 之间的合并均沿用现有契约。购买合并中先结算经验、升等奖励和升级技能，再按合并后的等级发出购买能力。Cake 累积附着其持有者，合并保留目标累积，源累积随源离场。更换装备后已有 Cake 累积仍保留到出售。
- 每跨过一级生成一个奖励宠物，阶数为 `min(当前商店已解锁阶+1, 6)`，在该阶的十只中均匀抽取。生成免费、购买花 3 金。奖励栏独立于普通宠物格，按生成序追加，付费刷新保持，进入下一轮清除未冻结奖励。冻结的奖励保留同一实例和价格。Canned Food 全局商店加成适用于奖励宠物。Duck 只改变触发当下全部在售宠物，含冻结和奖励。
- 生成食物分为追加和替换。Pigeon 与 Worm 优先填普通食物空格，余量追加到该轮生成食物栏，保留既有条目与冻结状态。生成栏可冻结，付费刷新和进轮时移除未冻结的旧生成物。Cow 的替换清除普通及生成食物栏，包括冻结的食物，再将两份奶按顺序放入食物区，空余普通格优先。食物区与奖励动物栏独立。重复生成时以技能实际执行顺序为准。
- 每份食物保留原价、已应用折扣和冻结标记。Squirrel 的折扣作用于触发时货架全体食物，可叠加，成交价最低 0。折扣随条目保存，新生成和后续刷新得到的食物使用各自原价。被冻结条目下轮仍在时，可再受新轮 Squirrel 折扣。折扣后价写进快照。零价购买走相同交易与进食流程。
- 喂食先校验目标、金币及食物类型，扣款移除食物，选定目标并应用直接效果。随机多目标食物按无放回抽样；Canned Food 作用货架，队伍为空也可买。Chocolate 可以给满级宠物，经验仍封顶且保持进食能力。喂 Cow 时，先结经验与奖励，再用升级后的等级选择一对巧克力奶。Cat 只修正食物本体对进食目标直接添加的攻血，含 Cupcake 和生成食物。经验、装备、Canned Food 的货架加成和动物技能的增益均不参与。每只尚有额度的 Cat 消耗一次，倍率为 `1 + Σ Cat有效等级`，例如 Lv1 与 Lv3 同时修正时为 ×5。
- 食物的团队增益先全部提交，再按抽中顺序发进食事件。每一目标事件先处理 `eat_food`，后处理 `friend_eats_food`。直接属性进食、装备、经验均算进食。Sleeping Pill 先处理该目标的进食通知，再对同一 UID 请求阵亡。商店先结算本体非召唤阵亡效果，再结算后位友军的 `friend_ahead_faints`，随后处理本体及装备召唤，最后通知 `friend_faints`。商店中有敌军或对抗伤害的效果因缺少合法敌方上下文跳过，Ant、Flamingo、Turtle、Mammoth 的友军增益，召唤和 Ox、Shark 等友军监听照常。商店召唤转成永久实例，但明确临时的 Horse/Dog 增益仍于下轮清空。Canned Food 没有进食目标。

货架冲突、折扣跨轮方式以及概率与冻结的组合属于本项目实现口径。后续 Steam 对照按本规范的差异登记流程核查。[社区刷新与稀有动物记录](https://superautopets.wiki.gg/wiki/Roll_Chances) · [经验机制](https://superautopets.wiki.gg/wiki/Experience) · [Cow 交互](https://superautopets.wiki.gg/wiki/Cow)

满级合并的四类边界、源装备继承、属性计算与技能计数的原版对应关系仍待定向核实。历史资料的 `Exp` 与仓库 `xp` 的映射尚无充分证据，现有规则按上述契约保留。[经验机制](https://superautopets.wiki.gg/wiki/Experience)


## 6. 动物目录

“友军”排除自身，“己方动物”包含自身。前方与后方以槽位朝向为准，按距离最近顺序取活体，阵亡定位以原槽为起点。未标限次的触发为每个有效事件一次。开场触发每个初始实例一次。等级列内的攻血变化均为逐目标数值。`+A/H` 分别增加攻击和生命。数字序列与表头的 Lv1、Lv2、Lv3 一一对应。

### Tier 1 · 10 只

| ID | 中文名 / 英文名 | 基础攻/血 | 触发 | Lv1 | Lv2 | Lv3 | 目标与限制 |
| --- | --- | ---: | --- | --- | --- | --- | --- |
| `ant` | 蚂蚁 / Ant | 2/2 | `faint` | +1/1 | +2/2 | +3/3 | 一名随机友军。 |
| `beaver` | 河狸 / Beaver | 3/2 | `sell` | +1 攻 | +2 攻 | +3 攻 | 最多两名不同的随机友军。 |
| `cricket` | 蟋蟀 / Cricket | 1/3 | `faint` | 一只 1/1 | 一只 2/2 | 一只 3/3 | 原位生成 Lv1 `zombie_cricket`。 |
| `duck` | 鸭子 / Duck | 2/2 | `sell` | +1 血 | +2 血 | +3 血 | 所有当前在售宠物，包括冻结及奖励。 |
| `fish` | 鱼 / Fish | 2/3 | `level_up` | 升到 Lv2 时 +1/1 | 升到 Lv3 时 +2/2 | 无 | 最多两名不同的随机友军。取升级前等级。 |
| `horse` | 马 / Horse | 2/1 | `friend_summoned` | +1 攻 | +2 攻 | +3 攻 | 只给刚入场的友军，临时。 |
| `mosquito` | 蚊子 / Mosquito | 2/2 | `start_of_battle` | 一名各伤 1 | 两名各伤 1 | 三名各伤 1 | 随机不同敌人，单批命中。 |
| `otter` | 水獭 / Otter | 1/4 | `buy` | 一名 +1 血 | 两名各 +1 血 | 三名各 +1 血 | 随机不同友军。 |
| `pig` | 猪 / Pig | 4/1 | `sell` | 额外 1 金 | 额外 2 金 | 额外 3 金 | 叠加基础售价与 Cake 累积。 |
| `pigeon` | 鸽子 / Pigeon | 3/2 | `sell` | 一份 | 两份 | 三份 | 追加对应数量的 0 金 `bread_crumbs`。 |

### Tier 2 · 10 只

| ID | 中文名 / 英文名 | 基础攻/血 | 触发 | Lv1 | Lv2 | Lv3 | 目标与限制 |
| --- | --- | ---: | --- | --- | --- | --- | --- |
| `crab` | 螃蟹 / Crab | 4/1 | `start_of_battle` | 获其 25% 血 | 获其 50% 血 | 获其 75% 血 | 读取生命最高友军的当前血，自身增加相应生命，无友军则跳过。 |
| `flamingo` | 火烈鸟 / Flamingo | 3/2 | `faint` | +1/1 | +2/2 | +3/3 | 给原位身后最近最多两名友军。 |
| `hedgehog` | 刺猬 / Hedgehog | 4/2 | `faint` | 各伤 2 | 各伤 4 | 各伤 6 | 双方全部活体，一批结算。 |
| `kangaroo` | 袋鼠 / Kangaroo | 2/2 | `friend_ahead_attacks` | +1/1 | +2/2 | +3/3 | 自身增益，仅紧邻前方友军的普攻。 |
| `peacock` | 孔雀 / Peacock | 2/5 | `hurt` | +3 攻 | +6 攻 | +9 攻 | 每次实际受伤且存活时自增。 |
| `rat` | 大鼠 / Rat | 3/6 | `faint` | 一只 | 两只 | 三只 | 敌方最前方生成 Lv1 1/1 `dirty_rat`，不派发入场能力通知。商店缺少敌队时无效果。 |
| `snail` | 蜗牛 / Snail | 2/3 | `end_of_turn` | 各 +1 攻 | 各 +2 攻 | 各 +3 攻 | 仅上场结果为败，作用身前最近最多三名友军。首轮和平局无效果。 |
| `spider` | 蜘蛛 / Spider | 2/2 | `faint` | 一只 Lv1 2/2 | 一只 Lv2 4/4 | 一只 Lv3 6/6 | 有空位才在本表十只 Tier 3 等权抽一只，原位新实例，按通用召唤初始化。 |
| `swan` | 天鹅 / Swan | 1/2 | `start_of_turn` | +1 金 | +2 金 | +3 金 | 叠加回合基础金币。 |
| `worm` | 蠕虫 / Worm | 1/4 | `start_of_turn` | `apple` | `better_apple` | `best_apple` | 追加一份，均 2 金。 |

### Tier 3 · 10 只

| ID | 中文名 / 英文名 | 基础攻/血 | 触发 | Lv1 | Lv2 | Lv3 | 目标与限制 |
| --- | --- | ---: | --- | --- | --- | --- | --- |
| `badger` | 獾 / Badger | 6/3 | `faint` | 50% 攻伤害 | 100% 攻伤害 | 150% 攻伤害 | 触发时从原槽向前、后各锁定一名最近存活友军，跳过空槽。战斗中若前方没有友军，前方目标为敌方最前活体。商店吃药只查友军，先提交两个命中再处理由此产生的阵亡与召唤。伤害以离场前攻击计算。 |
| `camel` | 骆驼 / Camel | 3/3 | `hurt` | +1/2 | +2/4 | +3/6 | 给最近的身后友军。 |
| `dodo` | 渡渡鸟 / Dodo | 4/2 | `start_of_battle` | 转赠 50% 攻 | 100% 攻 | 150% 攻 | 给最近的身前友军，自身保留攻击。 |
| `dog` | 狗 / Dog | 3/2 | `friend_summoned` | +2/1 | +4/2 | +6/3 | 自身临时增益。 |
| `dolphin` | 海豚 / Dolphin | 4/3 | `start_of_battle` | 伤害 4，一发 | 伤害 4，两发 | 伤害 4，三发 | 逐发找当前生命最低的敌人。 |
| `elephant` | 大象 / Elephant | 3/7 | `after_attack` | 伤害 1，一发 | 伤害 1，两发 | 伤害 1，三发 | 逐发找身后最近友军，一次普攻触发一轮。目标退场后下一发可命中其后继。 |
| `giraffe` | 长颈鹿 / Giraffe | 1/2 | `start_of_turn` | 一名 +1/1 | 两名各 +1/1 | 三名各 +1/1 | 取身前最近的友军。 |
| `ox` | 公牛 / Ox | 1/3 | `friend_ahead_faints` | +1 攻与 Melon，限 1 次 | +1 攻与 Melon，限 2 次 | +1 攻与 Melon，限 3 次 | 自身增益。商店每轮、战斗每场各自计次。 |
| `rabbit` | 兔子 / Rabbit | 1/2 | `friend_eats_food` | +1 血 | +2 血 | +3 血 | 给进食的己方动物，含自身，每轮最多 3 名次。 |
| `sheep` | 绵羊 / Sheep | 2/2 | `faint` | 两只 2/2 | 两只 4/4 | 两只 6/6 | 原位依次生成 Lv1 `ram`。 |

### Tier 4 · 10 只

| ID | 中文名 / 英文名 | 基础攻/血 | 触发 | Lv1 | Lv2 | Lv3 | 目标与限制 |
| --- | --- | ---: | --- | --- | --- | --- | --- |
| `bison` | 野牛 / Bison | 4/4 | `end_of_turn` | +2/2 | +4/4 | +6/6 | 需至少一位 Lv3 友军。每侧每轮只允许一只符合条件的 Bison 按技能优先级获得增益。 |
| `blowfish` | 河豚 / Blowfish | 3/6 | `hurt` | 伤害 3 | 伤害 6 | 伤害 9 | 一名随机敌人。 |
| `deer` | 鹿 / Deer | 2/2 | `faint` | 一只 5/3 | 一只 10/6 | 一只 15/9 | 原位生成 Lv1 `bus`，自带 Chili。 |
| `hippo` | 河马 / Hippo | 4/6 | `knock_out` | +3/3 | +6/6 | +9/9 | 存活时给自身，每战 3 次。 |
| `parrot` | 鹦鹉 / Parrot | 4/2 | `end_of_turn` | Lv1 能力 | Lv2 能力 | Lv3 能力 | 复制紧邻身前友军的战斗技能，保留至下轮，按 §4 执行。 |
| `penguin` | 企鹅 / Penguin | 2/3 | `start_of_turn` | 各 +1/1 | 各 +2/2 | 各 +3/3 | 优先筛出至少 Lv2 的友军，再随机取最多两名。 |
| `skunk` | 臭鼬 / Skunk | 3/5 | `start_of_battle` | 移除 33% 血 | 移除 66% 血 | 移除 99% 血 | 当前生命最高的一名敌人，直接减血，最低留 1。 |
| `squirrel` | 松鼠 / Squirrel | 3/5 | `start_of_turn` | 减 1 金 | 减 2 金 | 减 3 金 | 折扣覆盖当时全部在售食物，最低 0 金。 |
| `turtle` | 乌龟 / Turtle | 2/5 | `faint` | 一名 | 两名 | 三名 | 原位身后最近的友军各获 Melon。 |
| `whale` | 鲸鱼 / Whale | 3/7 | `start_of_battle`、`faint` | 释放为 Lv1 | 释放为 Lv2 | 释放为 Lv3 | 每次开场调用吞前方一位，按 §4 阵亡释放。 |

### Tier 5 · 10 只

| ID | 中文名 / 英文名 | 基础攻/血 | 触发 | Lv1 | Lv2 | Lv3 | 目标与限制 |
| --- | --- | ---: | --- | --- | --- | --- | --- |
| `armadillo` | 犰狳 / Armadillo | 4/8 | `start_of_battle` | 各 +8 血 | 各 +16 血 | 各 +24 血 | 双方所有活体，含自身。 |
| `cow` | 奶牛 / Cow | 4/6 | `buy`、`eat_food` | Milk / Chocolate Milk | Better Milk / Better Chocolate Milk | Best Milk / Best Chocolate Milk | 买入生成两份斜线左侧的奶。吃 Chocolate 后生成两份右侧的奶。均免费，按 §5 替换货架。 |
| `crocodile` | 鳄鱼 / Crocodile | 8/4 | `start_of_battle` | 伤害 8，一发 | 伤害 8，两发 | 伤害 8，三发 | 每发找当前最后一名敌人。 |
| `monkey` | 猴子 / Monkey | 1/2 | `end_of_turn` | +2/2 | +4/4 | +6/6 | 己方最前动物，自己在最前时给自己。 |
| `rhino` | 犀牛 / Rhino | 6/7 | `knock_out` | 伤害 4，打 Tier 1 为 8 | 伤害 8，打 Tier 1 为 16 | 伤害 12，打 Tier 1 为 24 | 对当前最前敌人，技能致死可连锁。 |
| `rooster` | 公鸡 / Rooster | 6/5 | `faint` | 一只 | 两只 | 三只 | 原位生成 Lv1 `chick`，各 1 血、阵亡前当前攻击的 50%。 |
| `scorpion` | 蝎子 / Scorpion | 1/3 | `summoned` | 获得 Peanut | 获得 Peanut | 获得 Peanut | 自身入场时生效，包括从商店买入空位或战斗复活。 |
| `seal` | 海豹 / Seal | 3/8 | `eat_food` | 各 +1 攻 | 各 +2 攻 | 各 +3 攻 | 最多三名不同随机友军。 |
| `shark` | 鲨鱼 / Shark | 2/2 | `friend_faints` | +2/2 | +4/4 | +6/6 | 每名其他友军阵亡时给自身。 |
| `turkey` | 火鸡 / Turkey | 3/4 | `friend_summoned` | +3/1 | +6/2 | +9/3 | 给成功入场的友军。 |

### Tier 6 · 10 只

| ID | 中文名 / 英文名 | 基础攻/血 | 触发 | Lv1 | Lv2 | Lv3 | 目标与限制 |
| --- | --- | ---: | --- | --- | --- | --- | --- |
| `boar` | 野猪 / Boar | 10/6 | `before_attack` | +4/2 | +8/4 | +12/6 | 每次碰撞前给自身。 |
| `cat` | 猫 / Cat | 4/5 | `before_food_apply` | 攻血收益 ×2 | 攻血收益 ×3 | 攻血收益 ×4 | 每轮 2 次，每份符合条件的食物扣 1 次，覆盖该份全部目标。 |
| `dragon` | 龙 / Dragon | 3/8 | `buy_tier1_pet` | +1/1 | +2/2 | +3/3 | 给其他当前友军，含刚购入的 Tier 1 实例，每轮 4 次。 |
| `fly` | 苍蝇 / Fly | 4/4 | `friend_faints` | 一只 4/4 | 一只 8/8 | 一只 12/12 | 在该友军原位生成 Lv1 `zombie_fly`，每轮商店和每战分别限成功 3 次。Zombie Fly 的阵亡跳过该能力。 |
| `gorilla` | 大猩猩 / Gorilla | 7/10 | `hurt` | Coconut，限 1 次 | Coconut，限 2 次 | Coconut，限 3 次 | 自身存活时赋予，每战各级限次。 |
| `leopard` | 豹 / Leopard | 10/4 | `start_of_battle` | 一名 | 两名 | 三名 | 随机不同敌人，各受当前攻击的 50% 伤害，单批命中。 |
| `mammoth` | 猛犸象 / Mammoth | 4/12 | `faint` | 各 +2/2 | 各 +4/4 | 各 +6/6 | 给己方所有存活友军。 |
| `snake` | 蛇 / Snake | 8/3 | `friend_ahead_attacks` | 伤害 5 | 伤害 10 | 伤害 15 | 每次向一名随机敌人发射，每战 5 次。 |
| `tiger` | 老虎 / Tiger | 6/4 | `friend_ability_repeated` | 按 Lv1 追加一次 | 按 Lv2 追加一次 | 按 Lv3 追加一次 | 监听紧邻身前友军，按 §4 归属与共享限次。 |
| `wolverine` | 狼獾 / Wolverine | 5/7 | `friend_hurt` | 各移除 3 血 | 各移除 6 血 | 各移除 9 血 | 每累计四次友军实际受伤，给所有存活敌人直接减血，最低留 1。计数减四继续累计，自身受伤不计。只在第四次形成可追加的技能，Tiger 追加直接重施减血，不再次增加计数。 |

### 稀有动物 · 1 只

| ID | 中文名 / 英文名 | Tier | 基础攻/血 | 触发 | Lv1 | Lv2 | Lv3 | 目标与限制 |
| --- | --- | ---: | ---: | --- | --- | --- | --- | --- |
| `sloth` | 树懒 / Sloth | 1 | 1/1 | `nil` | 无 | 无 | 无 | 3 金。按 §5 的 1/10000 稀有替换出现。可正常合并和进食，升等照常产生奖励。 |

### 召唤模板 · 7 种

模板 Tier 为 1。表中三级表示**召唤来源**使用的技能等级，生成物实例默认 Lv1。由商店阵亡生成后可出售、喂食、按同物种合并。模板无独立技能，三个等级的 `trigger` 均为 `nil`。

| ID | 中文名 / 英文名 | Tier | 模板攻/血 | 模板装备 | 来源 Lv1 | 来源 Lv2 | 来源 Lv3 |
| --- | --- | ---: | ---: | --- | --- | --- | --- |
| `bee` | 蜜蜂 / Bee | 1 | 1/1 | 无 | Honey 生成一只 1/1 | 同为一只 1/1 | 同为一只 1/1 |
| `bus` | 巴士 / Bus | 1 | 5/3 | `chili` | Deer 生成一只 5/3 | 一只 10/6 | 一只 15/9 |
| `chick` | 小鸡 / Chick | 1 | 1/1 | 无 | Rooster 生成一只 50% 来源攻击/1 | 两只同属性 | 三只同属性 |
| `dirty_rat` | 脏老鼠 / Dirty Rat | 1 | 1/1 | 无 | Rat 敌阵生成一只 1/1 | 两只 1/1 | 三只 1/1 |
| `ram` | 公羊 / Ram | 1 | 2/2 | 无 | Sheep 生成两只 2/2 | 两只 4/4 | 两只 6/6 |
| `zombie_cricket` | 僵尸蟋蟀 / Zombie Cricket | 1 | 1/1 | 无 | Cricket 生成一只 1/1 | 一只 2/2 | 一只 3/3 |
| `zombie_fly` | 僵尸苍蝇 / Zombie Fly | 1 | 4/4 | 无 | Fly 生成一只 4/4 | 一只 8/8 | 一只 12/12 |


## 7. 食物目录

以下价格是单份未折扣原价。每次购买消耗一份。单体食物由玩家指定队内活体。随机食物由系统选择不同的己方动物，少于规定数量时取现有全部。表中属性变化默认永久。

### 常规食物 · 18 种

| ID | 中文名 / 英文名 | Tier | 金 | 目标与效果 |
| --- | --- | ---: | ---: | --- |
| `apple` | 苹果 / Apple | 1 | 3 | 一只动物 +1/1。Worm Lv1 生成版 2 金，作用一致。 |
| `honey` | 蜂蜜 / Honey | 1 | 3 | 一只动物获得 `perk.honey`。 |
| `cupcake` | 纸杯蛋糕 / Cupcake | 2 | 3 | 一只动物 +3/3，持续至下轮开始。 |
| `meat_bone` | 带肉骨头 / Meat Bone | 2 | 3 | 一只动物获得 `perk.meat_bone`。 |
| `sleeping_pill` | 安眠药 / Sleeping Pill | 2 | 1 | 一只动物在商店主动阵亡，含本体能力、Honey、Mushroom 和友军监听。 |
| `cake` | 蛋糕 / Cake | 3 | 3 | 一只动物获得 `perk.cake`。 |
| `garlic` | 大蒜 / Garlic | 3 | 3 | 一只动物获得 `perk.garlic`。 |
| `salad_bowl` | 沙拉碗 / Salad Bowl | 3 | 3 | 两只不同的随机己方动物各 +1/1。 |
| `bread` | 面包 / Bread | 4 | 3 | 一只动物获得 `perk.bread`。 |
| `canned_food` | 罐头 / Canned Food | 4 | 3 | 当前所有在售及未来生成的宠物永久 +1/1，可叠加。当前报价逐项加一次，未来报价从目录基础加累计罐头值。购买后、冻结后均保留已获得的属性。无进食目标。 |
| `pear` | 梨 / Pear | 4 | 3 | 一只动物 +2/2。 |
| `chili` | 辣椒 / Chili | 5 | 3 | 一只动物获得 `perk.chili`。 |
| `chocolate` | 巧克力 / Chocolate | 5 | 3 | 一只动物经验 +1，上限 5，不直接加攻血。按门槛生成奖励、结算 `level_up`，随后派发进食。 |
| `sushi` | 寿司 / Sushi | 5 | 3 | 三只不同的随机己方动物各 +1/1。 |
| `melon` | 西瓜 / Melon | 6 | 3 | 一只动物获得 `perk.melon`。 |
| `mushroom` | 蘑菇 / Mushroom | 6 | 3 | 一只动物获得 `perk.mushroom`。 |
| `pizza` | 披萨 / Pizza | 6 | 3 | 两只不同的随机己方动物各 +2/2。 |
| `steak` | 牛排 / Steak | 6 | 3 | 一只动物获得 `perk.steak`。 |

### 额外生成食物 · 9 种

每份只给一只指定己方动物。下表食物档案 Tier 为 1，只由指定来源生成。Lv1 Worm 的 Apple 计入常规食物表。

| ID | 中文名 / 英文名 | 生成源 | 金 | 效果 |
| --- | --- | --- | ---: | --- |
| `better_apple` | 优质苹果 / Better Apple | Lv2 Worm 开轮追加一份 | 2 | +2/2。 |
| `best_apple` | 顶级苹果 / Best Apple | Lv3 Worm 开轮追加一份 | 2 | +3/3。 |
| `bread_crumbs` | 面包屑 / Bread Crumbs | Pigeon 出售，Lv1/2/3 分别追加 1/2/3 份 | 0 | +1 攻。 |
| `chocolate_milk` | 巧克力牛奶 / Chocolate Milk | Cow 吃 Chocolate 后为 Lv1，替换为两份 | 0 | +1 攻。 |
| `better_chocolate_milk` | 优质巧克力牛奶 / Better Chocolate Milk | Cow 吃 Chocolate 后为 Lv2，替换为两份 | 0 | +2 攻。 |
| `best_chocolate_milk` | 顶级巧克力牛奶 / Best Chocolate Milk | Cow 吃 Chocolate 后为 Lv3，替换为两份 | 0 | +3 攻。 |
| `milk` | 牛奶 / Milk | Cow 买入后为 Lv1，替换为两份 | 0 | +1/2。 |
| `better_milk` | 优质牛奶 / Better Milk | Cow 买入后为 Lv2，替换为两份 | 0 | +2/4。 |
| `best_milk` | 顶级牛奶 / Best Milk | Cow 买入后为 Lv3，替换为两份 | 0 | +3/6。 |

## 8. 装备与状态 · 11 种

商店装备进入战斗副本。战斗使用或覆盖的装备随副本销毁，持久阵容保有开战前状态。商店内的消耗与覆盖直接提交至持久阵容。永久出售收益单独累计，单次装备钩子每个持有实例触发，重新获得该装备后可重新触发。

| ID | 中文名 / 英文名 | 获得 | 阶段、触发和效果 | 消耗 |
| --- | --- | --- | --- | --- |
| `honey` | 蜂蜜 / Honey | Honey | 商店或战斗，持有者阵亡后原位召一只 Lv1 1/1 Bee。 | 阵亡消费一次，满格也移除。 |
| `meat_bone` | 带肉骨头 / Meat Bone | Meat Bone | 战斗，每次普攻主命中原始伤害 +3。 | 持续。 |
| `garlic` | 大蒜 / Garlic | Garlic | 战斗，任何正伤害 −2，最低为 1。 | 持续。 |
| `cake` | 蛋糕 / Cake | Cake | 商店，每次 `end_of_turn` 增加该实例累计售价 1 金。结算后依旧持有。 | 持续，累计收益在出售时兑现。 |
| `bread` | 面包 / Bread | Bread | 商店，每次 `end_of_turn` 给持有者 +7 临时生命，持续至下一轮开始。 | 持续。 |
| `chili` | 辣椒 / Chili | Chili、Bus 模板 | 战斗，有第二敌人时，持有者攻击在同批额外对它造成独立 5 点伤害。 | 持续。 |
| `melon` | 西瓜 / Melon | Melon、Turtle、Ox | 战斗，下一次收到正伤害时减免最多 20 点。 | 判定该次正伤害后清空。 |
| `mushroom` | 蘑菇 / Mushroom | Mushroom | 商店或战斗，持有者阵亡后原位复活为同等级 1/1，载荷见 §4。 | 阵亡消费一次，满格也移除。 |
| `steak` | 牛排 / Steak | Steak | 战斗，下一次实际发出普攻时主命中原始伤害 +20。 | 攻击发出时清空。 |
| `peanut` | 花生 / Peanut | Scorpion 自身入场 | 战斗，普攻主命中经格挡后仍为正，使目标立即阵亡。 | 持续。 |
| `coconut` | 椰子 / Coconut | Gorilla 受伤 | 战斗，完全格挡下一次收到的正伤害。 | 格挡后清空。 |

商店回合结束时先按攻序执行动物能力，再按攻序执行 Cake 与 Bread。装备与动物触发各限其所属阶段。实际伤害记录在当前攻血之上，所有格挡记录在伤害之前。无攻击对象时 Steak 不消耗。直接减血、吞噬和安眠药绕过防御装备。Honey 与 Mushroom 的召唤占用实际队伍格。

食物价格、比例伤害、状态叠加与复活分别在每个节点的验收矩阵中覆盖。历史食物列表及项目覆盖表提供原始查阅入口。[Grounded 食物索引](https://groundedsap.co.uk/Foods.aspx) · [Turtle 研究覆盖表](TURTLE-COVERAGE-v1.md)


## 9. M3 必测经典 Combo 金样

队伍均按前到后书写。未标等级为 Lv1，未标属性用目录基础，写入的攻血是进入战斗的有效值。未标装备为空。双方使用连续 UID，先己方后敌方。除注明外，使用种子 1。命中次数和生命值断言取指定检查点，完整回放继续至 `result`。商店金样直接初始化列出的合法商店快照，从命令入口执行。对照 Steam 时使用能表达相同边界的合法阵容，记录具体构建和观察轨迹。

| 金样 | 输入 | 必须断言 |
| --- | --- | --- |
| G01 · 攻序与同攻 | 己方 Mosquito 2/5，敌方 Mosquito 2/5。分别用种子 1、2。再令敌方攻击为 3。 | 种子 1 首条 `skill` 为己方，种子 2 为敌方。两者开场后均 4 血。敌方为 3 攻时两种种子都先执行敌方技能。同输入重复输出完全相同。 |
| G02 · 双亡清槽与满编召唤 | 己方 [Sheep+Honey，四只 1/10 Fish]，敌方 [Cricket 3/2+Honey，四只 1/10 Fish]。 | 交锋 1 双前排阵亡，双方两条 `faint` 在第一条 `summon` 前。敌方 Cricket 攻击较高，先在敌槽 1 生成一只 1/1 Zombie Cricket。己槽 1 生成一只 2/2 Ram。仅两只生成物成功，第二只 Ram 和两只 Bee 均无入场事件，两侧仍各五只。 |
| G03 · 前排 Badger 打双方 | 己方 [Badger 7/1，Fish 1/8，Fish 1/8]，敌方 [Pig 8/10，Fish 1/8]。 | 碰撞后 Pig 剩 3 血。Badger 按 Lv1 的 50% 和本文取整规则造成 3 点伤害。同批击倒 Pig 与伤及第一只己方 Fish，后者剩 5 血。第二只己方 Fish 和敌后排均仍为 8 血。 |
| G04 · Hedgehog 与 Blowfish | 己方 [Hedgehog，Blowfish]，敌方 Fish 2/12。 | 交锋 1 Hedgehog 阵亡，双方活体各扣 2。Blowfish 剩 4 血，随后对唯一敌人造成 3 点伤害，敌 Fish 由碰撞后的 8 血降至 3。Hedgehog 自身没有第二次退场。 |
| G05 · Elephant 三发表现 | 己方 [Lv3 Elephant，Peacock]，敌方 Fish 1/14。两项变体分别将身后改为 [Camel，Blowfish] 和 [Blowfish]。 | 交锋 1 Elephant 先与敌互伤，自己剩 6 血，随后结算 3 次身后 1 点伤害。主例 Peacock 变 11/2。Camel 变体前两发分别增益 Blowfish，第三发杀死 Camel，Blowfish 为 5/10。仅 Blowfish 的变体触发三发各 3 的反击，敌 Fish 剩 2 血，Blowfish 剩 3 血。 |
| G06 · Whale、Deer、Tiger | 己方 [Lv3 Deer 12/17+Garlic，Fish 1/2，Whale 8/7，Lv2 Tiger]，敌方 Pig 9/50。 | 开场 Whale 先吞 Fish，再由 Tiger 追加吞 Deer。Deer 阵亡召 Lv1 15/9 Chili Bus。Bus 在首碰撞退场，第二次碰撞 Whale 阵亡。同锚点依吞入顺序召 Lv1 2/3 Fish、Lv2 2/2 Deer，两者新 UID，Deer 无 Garlic，Tiger 未重复已消费的吞吐记录。 |
| G07 · Parrot 与 Tiger | 锁阵 [Crocodile，Lv2 Parrot，Lv3 Tiger]，敌方 [Fish 2/30，Fish 2/40]。 | 鹦鹉保存 `copied_id="crocodile"`。开场按攻序鳄鱼 1 发、鹦鹉 2 发、Tiger 为鹦鹉追加 3 发，每发 8。前五发击倒敌尾 Fish，第六发改打前排，前排剩 22 血。追加的来源 UID 属于 Parrot。 |
| G08 · Rooster、Turkey、Fly 抢槽 | 己方 [Lv2 Rooster 11/5，Turkey，Fly，Fish 1/9]，敌方 Pig 6/30。 | Rooster 首碰撞阵亡。生成两只基础 5/1 Chick，Turkey 使各变 8/2，队伍满格。Fly 此时尚未耗次。第二次碰撞中第一只 Chick 阵亡，Fly 原位生成 4/4 Zombie Fly，Turkey 将其变 7/5。Fly 已用 1 次，Zombie Fly 之后阵亡不触发 Fly。 |
| G09 · Mushroom Scorpion 对 Melon | 己方 Scorpion+Mushroom，敌方 Fish 4/30+Melon。 | 第一碰撞敌人格挡 1，活着且移除 Melon。Scorpion 阵亡，复活 Lv1 1/1 新实例，获 Peanut。第二碰撞敌方从正伤害触发 Peanut，双方阵亡，结果为平。 |
| G10 · Sleeping Pill、Honey、Mushroom、Ox | 商店 10 金。队 [Ant+Honey，Ox]，喂 Ant 一份 1 金安眠药。变体将 Honey 换 Mushroom，另用 Lv2 Turtle+Honey 替换 Ant。 | 主例金为 9，Ox 先受 Ant +1/1 再因前友阵亡 +1 攻并获 Melon，成 3/4、已用 1 次，Bee 1/1 原位。Mushroom 变体原位新 UID 的 Lv1 1/1 Ant，移除 Mushroom。Turtle 变体给 Ox Melon，Ox 自己再获 +1 攻成为 2/3，Bee 仍原位。全程无伤害或出售事件。 |
| G11 · Rhino 死后连锁 | 己方 Rhino，敌方 [Pig 7/1，Fish 1/8，Camel 1/5]。 | 首碰撞 Rhino 与 Pig 互杀。Rhino 击倒后对 Tier 1 Fish 打 8，击倒后再对 Tier 3 Camel 打 4。Camel 剩 1，无目标的 Camel 增益跳过。结果为败。 |
| G12 · Gorilla 格挡与限次 | 己方 Gorilla 2/30、敌方 Pig 2/50。Gorilla 分别 Lv1、Lv2、Lv3，令 N 为等级。 | 前 2N+1 次交锋中，前 N 次奇数交锋受伤后取得 Coconut，随后的偶数交锋全挡。第 2N+1 次仍受伤但不补 Coconut。此时 Gorilla 血为 30−2×(N+1)，装备为空，已用 N 次。 |
| G13 · Cow、Chocolate 与满货架奖励 | R9，10 金，一只 XP1 的 Lv1 Cow，食物为 Chocolate 与冻结 Pear。喂 Chocolate。另一次从同轮两格满食物货架买入 Lv1 Cow 到空位。 | 喂食扣 3 金，Cow 到 Lv2，奖励栏新增一只可按 3 金买的 Tier 6 动物。冻结 Pear 被清除，食物区为两份 0 金 Better Chocolate Milk，各只给 +2 攻。买入变体替换为两份 0 金 Milk，各只给 +1/2。 |
| G14 · Worm、Squirrel 与 Pigeon 满架追加 | R8 结束后开启 R9，普通食物两格均冻结，分别是 3 金 Apple、3 金 Honey。己方 Lv2 Squirrel 5/5、Lv2 Worm、Lv3 Pigeon。新轮后卖 Pigeon。 | Squirrel 先将 Apple、Honey 降至 1 金，且保持冻结。Worm 新增的 Better Apple 为 2 金。卖 Pigeon 返 3 金，追加三份各 0 金的 Bread Crumbs。普通两格保持原条目，生成栏共四份，第一份是 Better Apple。 |
| G15 · Rat 静默与敌方容量 | 己方 Lv2 Rat，敌方 [Pig 7/10，Horse，Dog，Turkey]。 | 首碰撞 Rat 死，敌 Pig 剩 7 血。敌队原有一格空位，前槽新增一只 1/1 Dirty Rat，其余按原相对次序后移。它没有获得 Horse 或 Turkey 加成，Dog 保持 3/2。只有一条 `dirty_rat` 的 `summon`，结果为败。 |

## 10. 五路实现与验收

| 切片 | 独占注册表与内容 | 必须交付 |
| --- | --- | --- |
| `wt-m3-t1t2` | `tiers/t1.lua`、`tiers/t2.lua` | 20 个常规动物的三级目录与对应节点断言。 |
| `wt-m3-t3` | `tiers/t3.lua` | 10 个常规动物的三级目录与对应节点断言。 |
| `wt-m3-t4` | `tiers/t4.lua` | 10 个常规动物的三级目录与对应节点断言。 |
| `wt-m3-t5` | `tiers/t5.lua` | 10 个常规动物的三级目录与对应节点断言。 |
| `wt-m3-t6food` | `tiers/t6.lua`、`tokens.lua`、`foods.lua`、`perks.lua`、`catalog.lua` | 10 个常规动物、Sloth、7 模板、27 食物和 11 装备的目录、节点断言及集成注册。 |

M1 内核拥有伤害、原位、队列、事件与计数，M2 拥有货架和回合事务。M3 各路在自己的文件中实现注册项，测试文件置于 `tests/turtle/` 并以各切片名区分。共享原语按 §2–5 由 M1、M2 持有，跨切片技能通过物种 ID 或同一效果入口联动。M3 集成执行 G01–G15。生产代码预算沿用 v3 的每片 ≤400 行、≤10 文件。

- **清单**。按类别对[覆盖表](TURTLE-COVERAGE-v1.md) 比较 ID 集合，逐阶确认各十只。验证每个引用只指向合法节点，检查 11 个装备与同名食物各自独立。Spider 用固定种子遍历十个 Tier 3 结果。
- **节点**。每只动物断言 Lv1、Lv2、Lv3 的准确效果与目标。召唤模板断言基础值、来源三级载荷、占位和满队失败。食物断言价格、可用回合、目标数和持久性，装备断言取得、覆盖、限次以及战斗回写边界。含计数的技能额外验证耗尽、重新入场和跨轮。以有零格、一格及两格容量的场景验召唤。覆盖 Sloth 触发和未触发、全冻不抽、两种刷新入口、未额外生成升等奖励。
- **事务与战斗**。额外断言 50/50 攻血、0 血退场、双方同批扣血、多次命中格挡、0 金喂食、四次受伤的 Wolverine、经验合并的双门槛与多 Cat 的叠加与耗尽。以两个已各有 1 XP 的 Lv1 同种宠合并检验最终 3 XP，两个已各有 2 XP 的 Lv2 同种宠合并检验最终 5 XP。测试固定种子、攻序破同、满格失败无随机性消耗和非法命令回滚。
- **确定性**。Lua 5.3 与 5.4 各运行同一全量矩阵。对相同满编输入和种子重复十次，比对规范化字段顺序的 `BattleEvent[]` 及胜负字节，检查相同随机状态及 32-bit 整数边界。记录单局纯引擎耗时，验收阈值为 <50ms。战斗与档案由纯 Lua 提交，前端只读。独立评审在同一提交核对测试轨迹和覆盖清单。
- **Steam 对照**。同一 Steam 客户端构建、Turtle Pack 与普通 Arena 下采集。每项记录 Steam 构建号、回合、双方入场顺序与攻血、等级、装备、输入、可见种子、技能触发、场面或货架帧、结果。种子不可见时记录这一事实，同攻比较可能顺序的集合。发现差异时记录项目期望、原版观察、版本与证据，交由规则评审确认。G01–G15 是千星实现的金样定义。Steam 等价结论以这套独立采集的证据为准。

| 统计 | 节点数 |
| --- | ---: |
| 常规动物 T1–T6 | 60，各阶 10 |
| 稀有动物 | 1 |
| 召唤模板 | 7 |
| 常规食物 | 18 |
| 额外生成食物 | 9 |
| 装备与状态 | 11 |
| **总计** | **106** |
