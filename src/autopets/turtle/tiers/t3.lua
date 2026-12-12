local function badger_damage(pet, level)
    return math.max(1, pet.attack * level // 2)
end

local function badger(ctx, pet, level, payload)
    local neighbors = payload.neighbors
    local amount = badger_damage(pet, level)
    ctx:damage(ctx:live_pet(neighbors.enemy_front_uid or neighbors.ahead_uid), amount)
    ctx:damage(ctx:live_pet(neighbors.behind_uids[1]), amount)
end

local function shop_badger(ctx, pet, level)
    ctx:damage_neighbors(pet, badger_damage(pet, level))
end

local function camel(ctx, _, level)
    ctx:buff(ctx:behind(), level, 2 * level)
end

local function dodo(ctx, pet, level)
    local amount = pet.attack * level // 2
    if amount > 0 then ctx:buff(ctx:ahead(), amount, 0) end
end

local function dog(ctx, pet, level)
    ctx:buff(pet, 2 * level, level)
end

local function shop_dog(ctx, pet, level)
    ctx:buff(pet, 2 * level, level, {temp = true})
end

local function snipe(ctx, pet, target, amount)
    ctx:emit("snipe", pet, {target_uid = target.uid})
    ctx:damage(target, amount)
end

local function lowest_enemy(ctx)
    local lowest, ties = math.huge, {}
    for _, enemy in ipairs(ctx:enemies()) do
        if enemy.health < lowest then lowest, ties = enemy.health, {} end
        if enemy.health == lowest then ties[#ties + 1] = enemy end
    end
    if #ties > 1 then return ties[ctx.rng:int(1, #ties)] end
    return ties[1]
end

local function dolphin(ctx, pet, level)
    for _ = 1, level do
        local target = lowest_enemy(ctx)
        if not target or ctx.state.status then return end
        snipe(ctx, pet, target, 4)
        ctx:flush()
        if pet.health <= 0 then return end
    end
end

local function elephant(ctx, pet, level)
    for _ = 1, level do
        local target = ctx:behind()
        if not target or ctx.state.status then return end
        snipe(ctx, pet, target, 1)
        -- Hurt reactions resolve per shot. Lethal hits stay in the collision batch.
        ctx:flush()
        if pet.health <= 0 then return end
    end
end

local function giraffe(ctx, pet, level)
    for distance = 1, level do
        local target = ctx:ahead(pet, distance)
        if not target then return end
        ctx:buff(target, 1, 1)
    end
end

local function use_charge(pet, limit)
    if pet.triggers_used >= limit then return false end
    pet.triggers_used = pet.triggers_used + 1
    return true
end

local function ox_ready(_, pet)
    return pet.triggers_used < pet.level
end

local function ox(ctx, pet)
    if not use_charge(pet, pet.level) then return end
    ctx:set_perk(pet, "melon")
    ctx:buff(pet, 1, 0)
end

local function shop_ox(ctx, pet)
    pet.triggers_used = pet.triggers_used + 1
    pet.perk = "melon"
    ctx:buff(pet, 1, 0)
end

local function rabbit_ready(_, pet)
    return pet.triggers_used < 3
end

local function rabbit(ctx, pet, level, payload)
    pet.triggers_used = pet.triggers_used + 1
    ctx:buff(payload.target, 0, level)
end

local function sheep(ctx, _, level)
    for _ = 1, 2 do ctx:summon("ram", 2 * level, 2 * level, 1) end
end

local function shop_sheep(ctx, pet, level)
    for offset = 0, 1 do
        ctx:summon_shop("ram", pet.slot + offset, {attack = 2 * level, health = 2 * level})
    end
end

local function pet(id, name, en_name, attack, health, trigger, desc, fn, shop_fn, extra)
    local def = {id = id, name = name, en_name = en_name, tier = 3, attack = attack, health = health,
        trigger = trigger, desc = desc, fn = fn, shop_fn = shop_fn}
    if extra then for k, v in pairs(extra) do def[k] = v end end
    return def
end

return {
    pet("badger", "獾", "Badger", 6, 3, "faint", {
        "对前后最近的有效目标造成自身攻击力 50% 的伤害。",
        "对前后最近的有效目标造成自身攻击力 100% 的伤害。",
        "对前后最近的有效目标造成自身攻击力 150% 的伤害。",
    }, badger, shop_badger),
    pet("camel", "骆驼", "Camel", 3, 3, "hurt", {
        "使身后最近的友军获得 +1/+2。",
        "使身后最近的友军获得 +2/+4。",
        "使身后最近的友军获得 +3/+6。",
    }, camel),
    pet("dodo", "渡渡鸟", "Dodo", 4, 2, "start_of_battle", {
        "使身前最近的友军获得相当于自身攻击力 50% 的攻击。",
        "使身前最近的友军获得相当于自身攻击力 100% 的攻击。",
        "使身前最近的友军获得相当于自身攻击力 150% 的攻击。",
    }, dodo),
    pet("dog", "狗", "Dog", 3, 2, "friend_summoned", {
        "自身临时获得 +2/+1。",
        "自身临时获得 +4/+2。",
        "自身临时获得 +6/+3。",
    }, dog, shop_dog),
    pet("dolphin", "海豚", "Dolphin", 4, 3, "start_of_battle", {
        "狙击生命最低的敌人 1 次，每次造成 4 点伤害。",
        "狙击生命最低的敌人 2 次，每次造成 4 点伤害。",
        "狙击生命最低的敌人 3 次，每次造成 4 点伤害。",
    }, dolphin),
    pet("elephant", "大象", "Elephant", 3, 7, "after_attack", {
        "对身后最近的友军造成 1 点伤害，发射 1 次。",
        "对身后最近的友军造成 1 点伤害，发射 2 次。",
        "对身后最近的友军造成 1 点伤害，发射 3 次。",
    }, elephant),
    pet("giraffe", "长颈鹿", "Giraffe", 1, 2, "start_of_turn", {
        "使身前最近的 1 名友军获得 +1/+1。",
        "使身前最近的 2 名友军各获得 +1/+1。",
        "使身前最近的 3 名友军各获得 +1/+1。",
    }, nil, giraffe),
    pet("ox", "公牛", "Ox", 1, 3, "friend_ahead_faints", {
        "自身获得西瓜和 +1 攻击，每场战斗或每个商店回合限 1 次。",
        "自身获得西瓜和 +1 攻击，每场战斗或每个商店回合限 2 次。",
        "自身获得西瓜和 +1 攻击，每场战斗或每个商店回合限 3 次。",
    }, ox, shop_ox, {ready = ox_ready, shop_ready = ox_ready}),
    pet("rabbit", "兔子", "Rabbit", 1, 2, "friend_eats_food", {
        "使进食的己方动物额外获得 +1 生命，每轮限 3 次。",
        "使进食的己方动物额外获得 +2 生命，每轮限 3 次。",
        "使进食的己方动物额外获得 +3 生命，每轮限 3 次。",
    }, nil, rabbit, {shop_ready = rabbit_ready}),
    pet("sheep", "绵羊", "Sheep", 2, 2, "faint", {
        "在原位召唤两只 2/2 的 Lv1 公羊。",
        "在原位召唤两只 4/4 的 Lv1 公羊。",
        "在原位召唤两只 6/6 的 Lv1 公羊。",
    }, sheep, shop_sheep, {faint_summon = true}),
}
