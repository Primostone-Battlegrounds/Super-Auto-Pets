local B = require("autopets.turtle.board")

local function boar(ctx, pet, level)
    ctx:buff(pet, 4 * level, 2 * level)
end

local function cat_ready(_, pet)
    return pet.triggers_used < 2
end

local function cat(ctx, pet, _, payload)
    -- The shop stops dispatching once a handler changes the food's stat payload.
    -- Resolve all eligible Cats together so each contributes its level once.
    local multiplier = 1
    for _, ally in ipairs(ctx:allies(pet, true)) do
        if ally.id == "cat" and cat_ready(ctx, ally) then
            ally.triggers_used = ally.triggers_used + 1
            multiplier = multiplier + ally.level
        end
    end
    payload.attack = payload.attack * multiplier
    payload.health = payload.health * multiplier
end

local function dragon_ready(_, pet)
    return pet.triggers_used < 4
end

local function dragon(ctx, pet, level)
    pet.triggers_used = pet.triggers_used + 1
    for _, ally in ipairs(ctx:allies(pet)) do
        ctx:buff(ally, level, level)
    end
end

local function can_summon_fly(pet, fainted)
    return fainted and fainted.id ~= "zombie_fly" and pet.triggers_used < 3
end

local function fly(ctx, pet, level, fainted)
    if not can_summon_fly(pet, fainted) then return end
    -- The battle summon API uses its context pet as the formation anchor.
    local anchored = setmetatable({pet = fainted}, {__index = ctx})
    if anchored:summon("zombie_fly", 4 * level, 4 * level) then
        pet.triggers_used = pet.triggers_used + 1
    end
end

local function shop_fly(ctx, pet, level, payload)
    local fainted = payload.subject
    local position = payload.fly_position or fainted.slot
    if not payload.fly_position then
        local replacement = ctx.team[position]
        if replacement and ((fainted.perk == "honey" and replacement.id == "bee")
            or (fainted.perk == "mushroom" and replacement.id == fainted.id)) then
            position = position + 1
        end
    end
    if ctx:summon_shop("zombie_fly", position, {attack = 4 * level, health = 4 * level}) then
        pet.triggers_used = pet.triggers_used + 1
        payload.fly_position = position + 1
    end
end

local function shop_fly_ready(ctx, pet, payload)
    return can_summon_fly(pet, payload.subject) and B.first_empty(ctx.team) ~= nil
end

local function fly_ready(state, pet, target)
    return can_summon_fly(pet, target) and B.first_empty(state.teams[pet.side]) ~= nil
end

local function gorilla_ready(_, pet)
    return pet.triggers_used < pet.level
end

local function gorilla(ctx, pet)
    if pet.triggers_used >= pet.level then return end
    pet.triggers_used = pet.triggers_used + 1
    ctx:set_perk(pet, "coconut")
end

local function snipe(ctx, pet, target, amount)
    ctx:emit("snipe", pet, {target_uid = target.uid})
    ctx:damage(target, amount)
end

local function pick_enemies(ctx, count)
    local enemies = ctx:enemies()
    if count >= #enemies then return enemies end
    local selected = {}
    for index = 1, count do
        selected[index] = table.remove(enemies, ctx.rng:int(1, #enemies))
    end
    table.sort(selected, function(left, right) return left.slot < right.slot end)
    return selected
end

local function leopard(ctx, pet, level)
    local amount = math.max(1, pet.attack // 2)
    for _, target in ipairs(pick_enemies(ctx, level)) do
        snipe(ctx, pet, target, amount)
    end
end

local function mammoth(ctx, pet, level)
    for _, ally in ipairs(ctx:allies(pet)) do
        ctx:buff(ally, 2 * level, 2 * level)
    end
end

local function snake_ready(_, pet)
    return pet.triggers_used < 5
end

local function snake(ctx, pet, level)
    if pet.triggers_used >= 5 then return end
    local target = pick_enemies(ctx, 1)[1]
    if not target then return end
    pet.triggers_used = pet.triggers_used + 1
    snipe(ctx, pet, target, 5 * level)
end

local function wolverine_ready(state, pet, _, _, copied)
    if copied then return true end
    state.wolverine_hurts = state.wolverine_hurts or {}
    local hurts = (state.wolverine_hurts[pet.uid] or 0) + 1
    state.wolverine_hurts[pet.uid] = hurts % 4
    return hurts == 4
end

local function wolverine(ctx, _, level)
    for _, target in ipairs(ctx:enemies()) do
        local removed = math.min(target.health - 1, 3 * level)
        if removed > 0 then
            target.health = target.health - removed
            ctx:emit("buff", target, {attack_delta = 0, health_delta = -removed,
                attack_amount = 0, health_amount = -removed})
        end
    end
end

return {
    {
        id = "boar", name = "野猪", en_name = "Boar", tier = 6, attack = 10, health = 6,
        trigger = "before_attack", fn = boar,
        desc = {"攻击前，自身 +4/+2。", "攻击前，自身 +8/+4。", "攻击前，自身 +12/+6。"},
    },
    {
        id = "cat", name = "猫", en_name = "Cat", tier = 6, attack = 4, health = 5,
        trigger = "before_food_apply", shop_fn = cat, shop_ready = cat_ready,
        desc = {"食物的直接攻血效果 ×2，每轮限 2 次。", "食物的直接攻血效果 ×3，每轮限 2 次。",
            "食物的直接攻血效果 ×4，每轮限 2 次。"},
    },
    {
        id = "dragon", name = "龙", en_name = "Dragon", tier = 6, attack = 3, health = 8,
        trigger = "buy_tier1_pet", shop_fn = dragon, shop_ready = dragon_ready,
        desc = {"购买 Tier 1 宠物时，其他友军各 +1/+1，每轮限 4 次。",
            "购买 Tier 1 宠物时，其他友军各 +2/+2，每轮限 4 次。",
            "购买 Tier 1 宠物时，其他友军各 +3/+3，每轮限 4 次。"},
    },
    {
        id = "fly", name = "苍蝇", en_name = "Fly", tier = 6, attack = 4, health = 4,
        trigger = "friend_faints", ready = fly_ready, fn = fly, shop_fn = shop_fly, shop_ready = shop_fly_ready,
        desc = {"友军阵亡后原位召唤 4/4 僵尸苍蝇，每轮、每战各限 3 次。",
            "友军阵亡后原位召唤 8/8 僵尸苍蝇，每轮、每战各限 3 次。",
            "友军阵亡后原位召唤 12/12 僵尸苍蝇，每轮、每战各限 3 次。"},
    },
    {
        id = "gorilla", name = "大猩猩", en_name = "Gorilla", tier = 6, attack = 7, health = 10,
        trigger = "hurt", ready = gorilla_ready, fn = gorilla,
        desc = {"受伤后自身获得椰子，每战限 1 次。", "受伤后自身获得椰子，每战限 2 次。",
            "受伤后自身获得椰子，每战限 3 次。"},
    },
    {
        id = "leopard", name = "豹", en_name = "Leopard", tier = 6, attack = 10, health = 4,
        trigger = "start_of_battle", fn = leopard,
        desc = {"开战时，对 1 名随机敌军造成自身攻击 50% 的伤害。",
            "开战时，对 2 名不同的随机敌军各造成自身攻击 50% 的伤害。",
            "开战时，对 3 名不同的随机敌军各造成自身攻击 50% 的伤害。"},
    },
    {
        id = "mammoth", name = "猛犸象", en_name = "Mammoth", tier = 6, attack = 4, health = 12,
        trigger = "faint", fn = mammoth, shop_fn = mammoth,
        desc = {"阵亡时，其他存活友军各 +2/+2。", "阵亡时，其他存活友军各 +4/+4。",
            "阵亡时，其他存活友军各 +6/+6。"},
    },
    {
        id = "snake", name = "蛇", en_name = "Snake", tier = 6, attack = 8, health = 3,
        trigger = "friend_ahead_attacks", ready = snake_ready, fn = snake,
        desc = {"紧邻前方友军攻击时，对随机敌军造成 5 点伤害，每战限 5 次。",
            "紧邻前方友军攻击时，对随机敌军造成 10 点伤害，每战限 5 次。",
            "紧邻前方友军攻击时，对随机敌军造成 15 点伤害，每战限 5 次。"},
    },
    {
        id = "tiger", name = "老虎", en_name = "Tiger", tier = 6, attack = 6, health = 4,
        trigger = "friend_ability_repeated",
        desc = {"使紧邻前方友军的战斗技能按 Lv1 追加一次。", "使紧邻前方友军的战斗技能按 Lv2 追加一次。",
            "使紧邻前方友军的战斗技能按 Lv3 追加一次。"},
    },
    {
        id = "wolverine", name = "狼獾", en_name = "Wolverine", tier = 6, attack = 5, health = 7,
        trigger = "friend_hurt", ready = wolverine_ready, fn = wolverine,
        desc = {"友军累计受伤四次后，移除所有敌军各 3 点生命，最低留 1。",
            "友军累计受伤四次后，移除所有敌军各 6 点生命，最低留 1。",
            "友军累计受伤四次后，移除所有敌军各 9 点生命，最低留 1。"},
    },
    {
        id = "sloth", name = "树懒", en_name = "Sloth", tier = 1, rare = true, attack = 1, health = 1, cost = 3,
        desc = {"它真心相信你！", "它真心相信你！", "它真心相信你！"},
    },
}
