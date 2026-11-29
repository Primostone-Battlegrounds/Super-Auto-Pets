local function armadillo(ctx, pet, level)
    local health = 8 * level
    ctx:buff(pet, 0, health)
    for _, ally in ipairs(ctx:allies()) do ctx:buff(ally, 0, health) end
    for _, enemy in ipairs(ctx:enemies()) do ctx:buff(enemy, 0, health) end
end

local milk = {"milk", "better_milk", "best_milk"}
local chocolate_milk = {"chocolate_milk", "better_chocolate_milk", "best_chocolate_milk"}

local function cow(ctx, _, level, payload)
    local food
    if payload.trigger == "buy" then
        food = milk[level]
    elseif payload.food_id == "chocolate" then
        food = chocolate_milk[level]
    else
        return
    end
    ctx.foods = {}
    ctx:add_food_offer(food, {cost = 0})
    ctx:add_food_offer(food, {cost = 0})
end

local function snipe(ctx, pet, target, amount)
    ctx:emit("snipe", pet, {target_uid = target.uid})
    ctx:damage(target, amount)
end

local function crocodile(ctx, pet, level)
    for _ = 1, level do
        local target = ctx:last_enemy()
        if not target or pet.health <= 0 or ctx.state.status then return end
        snipe(ctx, pet, target, 8)
        ctx:flush()
    end
end

local function monkey(ctx, pet, level)
    local front = ctx:allies(pet, true)[1]
    ctx:buff(front, 2 * level, 2 * level)
end

local function rhino(ctx, pet, level)
    local target = ctx:first_enemy()
    if not target then return end
    local def = ctx.state.defs[target.id] or ctx.state.tokens[target.id]
    local multiplier = def and def.tier == 1 and 2 or 1
    snipe(ctx, pet, target, 4 * level * multiplier)
end

local function chick_attack(pet)
    return math.max(1, pet.attack // 2)
end

local function rooster(ctx, pet, level)
    local attack = chick_attack(pet)
    for _ = 1, level do
        if not ctx:summon("chick", attack, 1) then return end
    end
end

local function shop_rooster(ctx, pet, level)
    local opts = {attack = chick_attack(pet), health = 1}
    for offset = 0, level - 1 do
        if not ctx:summon_shop("chick", pet.slot + offset, opts) then return end
    end
end

local function scorpion(ctx, pet)
    if pet.perk ~= "peanut" then ctx:set_perk(pet, "peanut") end
end

local function shop_scorpion(_, pet)
    pet.perk = "peanut"
end

local function seal(ctx, pet, level)
    for _, ally in ipairs(ctx:random_allies(pet, 3, true)) do
        ctx:buff(ally, level, 0)
    end
end

local function shark(ctx, pet, level)
    ctx:buff(pet, 2 * level, 2 * level)
end

local function turkey(ctx, _, level, summoned)
    ctx:buff(summoned, 3 * level, level)
end

local function shop_turkey(ctx, pet, level, payload)
    turkey(ctx, pet, level, payload.subject)
end

return {
    {
        id = "armadillo", name = "犰狳", en_name = "Armadillo", tier = 5, attack = 4, health = 8,
        trigger = "start_of_battle", fn = armadillo,
        desc = {"双方所有宠物 +8 生命。", "双方所有宠物 +16 生命。", "双方所有宠物 +24 生命。"},
    },
    {
        id = "cow", name = "奶牛", en_name = "Cow", tier = 5, attack = 4, health = 6,
        trigger = {"buy", "eat_food"}, shop_fn = cow,
        desc = {
            "买入时用两份免费牛奶替换食物货架。吃巧克力时改为巧克力牛奶。",
            "买入时用两份免费优质牛奶替换食物货架。吃巧克力时改为优质巧克力牛奶。",
            "买入时用两份免费顶级牛奶替换食物货架。吃巧克力时改为顶级巧克力牛奶。",
        },
    },
    {
        id = "crocodile", name = "鳄鱼", en_name = "Crocodile", tier = 5, attack = 8, health = 4,
        trigger = "start_of_battle", fn = crocodile,
        desc = {
            "对敌方末位造成 8 点伤害。",
            "发射两次，每次对当前敌方末位造成 8 点伤害。",
            "发射三次，每次对当前敌方末位造成 8 点伤害。",
        },
    },
    {
        id = "monkey", name = "猴子", en_name = "Monkey", tier = 5, attack = 1, health = 2,
        trigger = "end_of_turn", shop_fn = monkey,
        desc = {"己方最前宠物 +2/+2。", "己方最前宠物 +4/+4。", "己方最前宠物 +6/+6。"},
    },
    {
        id = "rhino", name = "犀牛", en_name = "Rhino", tier = 5, attack = 6, health = 7,
        trigger = "knock_out", fn = rhino,
        desc = {
            "对敌方最前宠物造成 4 点伤害，对一阶目标翻倍。击倒可连锁。",
            "对敌方最前宠物造成 8 点伤害，对一阶目标翻倍。击倒可连锁。",
            "对敌方最前宠物造成 12 点伤害，对一阶目标翻倍。击倒可连锁。",
        },
    },
    {
        id = "rooster", name = "公鸡", en_name = "Rooster", tier = 5, attack = 6, health = 5,
        trigger = "faint", faint_summon = true, fn = rooster, shop_fn = shop_rooster,
        desc = {
            "原位召唤一只 1 生命的小鸡，攻击为公鸡的一半，向下取整且至少为 1。",
            "原位召唤两只 1 生命的小鸡，攻击为公鸡的一半，向下取整且至少为 1。",
            "原位召唤三只 1 生命的小鸡，攻击为公鸡的一半，向下取整且至少为 1。",
        },
    },
    {
        id = "scorpion", name = "蝎子", en_name = "Scorpion", tier = 5, attack = 1, health = 3,
        trigger = "summoned", fn = scorpion, shop_fn = shop_scorpion, default_perk = "peanut",
        desc = {"自身入场时获得花生。", "自身入场时获得花生。", "自身入场时获得花生。"},
    },
    {
        id = "seal", name = "海豹", en_name = "Seal", tier = 5, attack = 3, health = 8,
        trigger = "eat_food", shop_fn = seal,
        desc = {
            "最多给三名不同的随机其他友军各 +1 攻击。",
            "最多给三名不同的随机其他友军各 +2 攻击。",
            "最多给三名不同的随机其他友军各 +3 攻击。",
        },
    },
    {
        id = "shark", name = "鲨鱼", en_name = "Shark", tier = 5, attack = 2, health = 2,
        trigger = "friend_faints", fn = shark, shop_fn = shark,
        desc = {"每名其他友军阵亡时自身 +2/+2。", "每名其他友军阵亡时自身 +4/+4。", "每名其他友军阵亡时自身 +6/+6。"},
    },
    {
        id = "turkey", name = "火鸡", en_name = "Turkey", tier = 5, attack = 3, health = 4,
        trigger = "friend_summoned", fn = turkey, shop_fn = shop_turkey,
        desc = {"新召唤的友军 +3/+1。", "新召唤的友军 +6/+2。", "新召唤的友军 +9/+3。"},
    },
}
