local shop = require("autopets.turtle.shop")
local C = require("autopets.turtle.constants")

local function sample(ctx, candidates, count)
    if count >= #candidates then return candidates end
    local selected = {}
    for i = 1, count do
        selected[i] = table.remove(candidates, ctx.rng:int(1, #candidates))
    end
    return selected
end

local function ant_faint(ctx, _, level)
    local friend = sample(ctx, ctx:allies(), 1)[1]
    if friend then ctx:buff(friend, level, level) end
end

local function ant_shop_faint(ctx, pet, level)
    local friend = ctx:random_allies(pet, 1, true)[1]
    if friend then ctx:buff(friend, level, level) end
end

local function beaver_sell(ctx, pet, level)
    for _, friend in ipairs(ctx:random_allies(pet, 2, true)) do
        ctx:buff(friend, level, 0)
    end
end

local function cricket_faint(ctx, _, level)
    ctx:summon("zombie_cricket", level, level, 1)
end

local function cricket_shop_faint(ctx, pet, level)
    ctx:summon_shop("zombie_cricket", pet.slot, {attack = level, health = level})
end

-- The shared checkout reads stats from the catalog. Give that transaction
-- a view of the selected offer while keeping the shared catalog intact.
local function buy_with_offer_health(ctx, action, index, position, reward, ...)
    local shelf = reward == true and ctx.rewards or ctx.pets
    local offer = math.type(index) == "integer" and shelf[index]
    if ctx.trigger_count or (action ~= "buy" and action ~= "combine") or not offer or not offer.health_bonus then
        return shop.apply_action(ctx, action, index, position, reward, ...)
    end
    local catalog = ctx.catalog
    local definitions = catalog.pet_by_id
    local adjusted = shop.copy(definitions[offer.id])
    adjusted.health = adjusted.health + offer.health_bonus
    ctx.catalog = setmetatable({
        pet_by_id = setmetatable({[offer.id] = adjusted}, {__index = definitions}),
    }, {__index = catalog})
    local ok, result, reason = pcall(shop.apply_action, ctx, action, index, position, reward, ...)
    ctx.catalog = catalog
    if not ok then error(result, 0) end
    return result, reason
end

local offer_health_shop = {
    __index = setmetatable({apply_action = buy_with_offer_health}, {__index = shop}),
}

local function duck_sell(ctx, _, level)
    for _, shelf in ipairs({ctx.pets, ctx.rewards}) do
        for _, offer in ipairs(shelf) do
            if offer then
                local base = ctx.catalog.pet_by_id[offer.id].health + ctx.shop_buff_hp
                offer.health_bonus = math.min(math.max(0, C.MAX_STAT - base), (offer.health_bonus or 0) + level)
            end
        end
    end
    setmetatable(ctx, offer_health_shop)
end

local function fish_level_up(ctx, pet, _, payload)
    local bonus = payload.old_level
    for _, friend in ipairs(ctx:random_allies(pet, 2, true)) do
        ctx:buff(friend, bonus, bonus)
    end
end

local function horse_summoned(ctx, _, level, friend)
    ctx:buff(friend, level, 0)
end

local function horse_shop_summoned(ctx, _, level, payload)
    ctx:buff(payload.subject, level, 0, {temp = true})
end

local function mosquito_open(ctx, pet, level)
    local targets = sample(ctx, ctx:enemies(), level)
    table.sort(targets, function(a, b) return a.slot < b.slot end)
    for _, enemy in ipairs(targets) do
        ctx:emit("snipe", pet, {target_uid = enemy.uid})
        ctx:damage(enemy, 1)
    end
end

local function otter_buy(ctx, pet, level)
    for _, friend in ipairs(ctx:random_allies(pet, level, true)) do
        ctx:buff(friend, 0, 1)
    end
end

local PIG_SELL_GOLD_PER_LEVEL = 1

local function pig_sell(ctx, _, level)
    ctx:add_gold(level * PIG_SELL_GOLD_PER_LEVEL)
end

local function pigeon_sell(ctx, _, level)
    for _ = 1, level do
        local tail = #ctx.foods + 1
        local offer = ctx:add_food_offer("bread_crumbs", {cost = 0})
        -- Only normal shelf slots may be filled ahead of existing generated stock.
        for slot = ctx.food_slots + 1, tail - 1 do
            if ctx.foods[slot] == offer then
                ctx.foods[slot], ctx.foods[tail] = false, offer
                break
            end
        end
    end
end

return {
    {
        id = "ant", name = "蚂蚁", en_name = "Ant", tier = 1, attack = 2, health = 2,
        trigger = "faint", fn = ant_faint, shop_fn = ant_shop_faint,
        desc = {"阵亡：随机一名友军获得 +1/+1。", "阵亡：随机一名友军获得 +2/+2。",
            "阵亡：随机一名友军获得 +3/+3。"},
    },
    {
        id = "beaver", name = "河狸", en_name = "Beaver", tier = 1, attack = 3, health = 2,
        trigger = "sell", shop_fn = beaver_sell,
        desc = {"出售：随机最多两名不同友军各获得 +1 攻击。", "出售：随机最多两名不同友军各获得 +2 攻击。",
            "出售：随机最多两名不同友军各获得 +3 攻击。"},
    },
    {
        id = "cricket", name = "蟋蟀", en_name = "Cricket", tier = 1, attack = 1, health = 3,
        trigger = "faint", faint_summon = true, fn = cricket_faint, shop_fn = cricket_shop_faint,
        desc = {"阵亡：原位召唤一只 Lv1 1/1 僵尸蟋蟀。", "阵亡：原位召唤一只 Lv1 2/2 僵尸蟋蟀。",
            "阵亡：原位召唤一只 Lv1 3/3 僵尸蟋蟀。"},
    },
    {
        id = "duck", name = "鸭子", en_name = "Duck", tier = 1, attack = 2, health = 2,
        trigger = "sell", shop_fn = duck_sell,
        desc = {"出售：所有当前在售宠物各获得 +1 生命，包括冻结及奖励宠物。",
            "出售：所有当前在售宠物各获得 +2 生命，包括冻结及奖励宠物。",
            "出售：所有当前在售宠物各获得 +3 生命，包括冻结及奖励宠物。"},
    },
    {
        id = "fish", name = "鱼", en_name = "Fish", tier = 1, attack = 2, health = 3,
        trigger = "level_up", shop_fn = fish_level_up,
        desc = {"升至 Lv2：随机最多两名不同友军各获得 +1/+1。",
            "升至 Lv3：随机最多两名不同友军各获得 +2/+2。", "满级：无升级技能。"},
    },
    {
        id = "horse", name = "马", en_name = "Horse", tier = 1, attack = 2, health = 1,
        trigger = "friend_summoned", fn = horse_summoned, shop_fn = horse_shop_summoned,
        desc = {"友军入场：该友军临时获得 +1 攻击。", "友军入场：该友军临时获得 +2 攻击。",
            "友军入场：该友军临时获得 +3 攻击。"},
    },
    {
        id = "mosquito", name = "蚊子", en_name = "Mosquito", tier = 1, attack = 2, health = 2,
        trigger = "start_of_battle", fn = mosquito_open,
        desc = {"战斗开始：随机对一名敌人造成 1 点伤害。", "战斗开始：随机对最多两名不同敌人各造成 1 点伤害。",
            "战斗开始：随机对最多三名不同敌人各造成 1 点伤害。"},
    },
    {
        id = "otter", name = "水獭", en_name = "Otter", tier = 1, attack = 1, health = 4,
        trigger = "buy", shop_fn = otter_buy,
        desc = {"购买：随机一名友军获得 +1 生命。", "购买：随机最多两名不同友军各获得 +1 生命。",
            "购买：随机最多三名不同友军各获得 +1 生命。"},
    },
    {
        id = "pig", name = "猪", en_name = "Pig", tier = 1, attack = 4, health = 1,
        trigger = "sell", shop_fn = pig_sell, sell_gold_per_level = PIG_SELL_GOLD_PER_LEVEL,
        desc = {"出售：额外获得 1 金币。", "出售：额外获得 2 金币。", "出售：额外获得 3 金币。"},
    },
    {
        id = "pigeon", name = "鸽子", en_name = "Pigeon", tier = 1, attack = 3, health = 2,
        trigger = "sell", shop_fn = pigeon_sell,
        desc = {"出售：在商店追加一份 0 金币的面包屑。", "出售：在商店追加两份 0 金币的面包屑。",
            "出售：在商店追加三份 0 金币的面包屑。"},
    },
}
