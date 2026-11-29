local C = require("autopets.turtle.constants")
local S = require("autopets.turtle.state")

local function crab_open(ctx, pet, level)
    local highest = 0
    for _, friend in ipairs(ctx:allies()) do highest = math.max(highest, friend.health) end
    local gain = highest * level // 4
    if gain > 0 then ctx:buff(pet, 0, gain) end
end

local function flamingo_faint(ctx, _, level)
    local first = ctx:behind()
    if not first then return end
    for _, friend in ipairs(ctx:allies()) do
        if friend.slot >= first.slot and friend.slot <= first.slot + 1 then
            ctx:buff(friend, level, level)
        end
    end
end

local function flamingo_shop_faint(ctx, pet, level)
    for distance = 1, 2 do
        local friend = ctx:behind(pet, distance)
        if friend then ctx:buff(friend, level, level) end
    end
end

local function hedgehog_faint(ctx, pet, level)
    local allies, enemies = ctx:allies(), ctx:enemies()
    local player = pet.side == "player" and allies or enemies
    local enemy = pet.side == "enemy" and allies or enemies
    for _, team in ipairs({player, enemy}) do
        for _, target in ipairs(team) do ctx:damage(target, 2 * level) end
    end
end

local function kangaroo_ahead_attacks(ctx, pet, level)
    ctx:buff(pet, level, level)
end

local function peacock_hurt(ctx, pet, level)
    ctx:buff(pet, 3 * level, 0)
end

local function rat_faint(ctx, pet, level)
    local state, side = ctx.state, C.OPPONENT[pet.side]
    local team, line = state.teams[side], state.lines[side]
    local base = ctx.rat_offset or 0
    local count = math.min(level, C.TEAM_SIZE - #team)
    -- Silent summons update both the active team and the line of faint anchors.
    for i = 1, count do
        local slot = math.min(base + i, #team + 1)
        local line_index = slot <= #team and S.index(line, team[slot]) or #line + 1
        local rat = S.pet(state, {id = "dirty_rat", attack = 1, health = 1, level = 1}, side, S.uid(state))
        table.insert(line, line_index, rat)
        table.insert(team, slot, rat)
        for j = slot, #team do team[j].slot = j end
        ctx:emit("summon", rat, {source_uid = pet.uid, origin_slot = pet.slot, attack = 1, health = 1})
    end
    ctx.rat_offset = base + count
end

local function snail_end_turn(ctx, pet, level)
    if ctx.round == 1 or ctx.last_outcome ~= "loss" then return end
    for distance = 1, 3 do
        local friend = ctx:ahead(pet, distance)
        if friend then ctx:buff(friend, level, 0) end
    end
end

-- The battle context exposes definitions by ID. Keep the spec's Tier 3 row
-- order for seeded selection, matching the ordered shop catalog.
local tier3_ids = {"badger", "camel", "dodo", "dog", "dolphin", "elephant", "giraffe", "ox", "rabbit", "sheep"}

local function spider_faint(ctx, pet, level)
    if #ctx.state.teams[pet.side] >= C.TEAM_SIZE then return end
    local id = tier3_ids[ctx.rng:int(1, #tier3_ids)]
    ctx:summon(id, 2 * level, 2 * level, level)
end

local function spider_shop_faint(ctx, pet, level)
    if #ctx.team >= C.TEAM_SIZE then return end
    local pool = ctx.catalog.pets_at_tier(3)
    if #pool == 0 then return end
    local def = pool[ctx.rng:int(1, #pool)]
    ctx:summon_shop(def.id, pet.slot, {attack = 2 * level, health = 2 * level, level = level})
end

local function swan_start_turn(ctx, _, level)
    ctx:add_gold(level)
end

local apples = {"apple", "better_apple", "best_apple"}

local function worm_start_turn(ctx, _, level)
    ctx:add_food_offer(apples[level], {cost = 2})
end

return {
    {
        id = "crab", name = "螃蟹", en_name = "Crab", tier = 2, attack = 4, health = 1,
        trigger = "start_of_battle", fn = crab_open,
        desc = {"战斗开始：自身增加最高友军当前生命的 25%，向下取整，生命上限为 50。",
            "战斗开始：自身增加最高友军当前生命的 50%，向下取整，生命上限为 50。",
            "战斗开始：自身增加最高友军当前生命的 75%，向下取整，生命上限为 50。"},
    },
    {
        id = "flamingo", name = "火烈鸟", en_name = "Flamingo", tier = 2, attack = 3, health = 2,
        trigger = "faint", fn = flamingo_faint, shop_fn = flamingo_shop_faint,
        desc = {"阵亡：原位身后最近至多两名友军各获得 +1/+1。", "阵亡：原位身后最近至多两名友军各获得 +2/+2。",
            "阵亡：原位身后最近至多两名友军各获得 +3/+3。"},
    },
    {
        id = "hedgehog", name = "刺猬", en_name = "Hedgehog", tier = 2, attack = 4, health = 2,
        trigger = "faint", fn = hedgehog_faint,
        desc = {"阵亡：对双方所有存活单位各造成 2 点伤害。", "阵亡：对双方所有存活单位各造成 4 点伤害。",
            "阵亡：对双方所有存活单位各造成 6 点伤害。"},
    },
    {
        id = "kangaroo", name = "袋鼠", en_name = "Kangaroo", tier = 2, attack = 2, health = 2,
        trigger = "friend_ahead_attacks", fn = kangaroo_ahead_attacks,
        desc = {"紧邻前方的友军普攻时，自身获得 +1/+1。", "紧邻前方的友军普攻时，自身获得 +2/+2。",
            "紧邻前方的友军普攻时，自身获得 +3/+3。"},
    },
    {
        id = "peacock", name = "孔雀", en_name = "Peacock", tier = 2, attack = 2, health = 5,
        trigger = "hurt", fn = peacock_hurt,
        desc = {"每次实际受伤且存活时，自身获得 +3 攻击。", "每次实际受伤且存活时，自身获得 +6 攻击。",
            "每次实际受伤且存活时，自身获得 +9 攻击。"},
    },
    {
        id = "rat", name = "大鼠", en_name = "Rat", tier = 2, attack = 3, health = 6,
        trigger = "faint", faint_summon = true, fn = rat_faint,
        desc = {"阵亡：在敌方最前方静默召唤一只 Lv1 1/1 脏老鼠。",
            "阵亡：在敌方最前方静默召唤最多两只 Lv1 1/1 脏老鼠。",
            "阵亡：在敌方最前方静默召唤最多三只 Lv1 1/1 脏老鼠。"},
    },
    {
        id = "snail", name = "蜗牛", en_name = "Snail", tier = 2, attack = 2, health = 3,
        trigger = "end_of_turn", shop_fn = snail_end_turn,
        desc = {"回合结束：若上场战败，身前最近至多三名友军各获得 +1 攻击。",
            "回合结束：若上场战败，身前最近至多三名友军各获得 +2 攻击。",
            "回合结束：若上场战败，身前最近至多三名友军各获得 +3 攻击。"},
    },
    {
        id = "spider", name = "蜘蛛", en_name = "Spider", tier = 2, attack = 2, health = 2,
        trigger = "faint", faint_summon = true, fn = spider_faint, shop_fn = spider_shop_faint,
        desc = {"阵亡：有空位时，原位等权随机召唤一只 Lv1 2/2 的三阶宠物。",
            "阵亡：有空位时，原位等权随机召唤一只 Lv2 4/4 的三阶宠物。",
            "阵亡：有空位时，原位等权随机召唤一只 Lv3 6/6 的三阶宠物。"},
    },
    {
        id = "swan", name = "天鹅", en_name = "Swan", tier = 2, attack = 1, health = 2,
        trigger = "start_of_turn", shop_fn = swan_start_turn,
        desc = {"回合开始：获得 1 金币。", "回合开始：获得 2 金币。", "回合开始：获得 3 金币。"},
    },
    {
        id = "worm", name = "蠕虫", en_name = "Worm", tier = 2, attack = 1, health = 4,
        trigger = "start_of_turn", shop_fn = worm_start_turn,
        desc = {"回合开始：在商店追加一份 2 金币的苹果。", "回合开始：在商店追加一份 2 金币的优质苹果。",
            "回合开始：在商店追加一份 2 金币的顶级苹果。"},
    },
}
