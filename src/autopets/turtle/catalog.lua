local C = require("autopets.turtle.constants")
local t1 = require("autopets.turtle.tiers.t1")
local t2 = require("autopets.turtle.tiers.t2")
local t3 = require("autopets.turtle.tiers.t3")
local t4 = require("autopets.turtle.tiers.t4")
local t5 = require("autopets.turtle.tiers.t5")
local t6 = require("autopets.turtle.tiers.t6")
local raw_tokens = require("autopets.turtle.tokens")
local raw_foods = require("autopets.turtle.foods")

local function clone(def, extra)
    local out = {}
    for k, v in pairs(def) do
        if type(v) == "table" then
            local t = {}
            for ik, iv in pairs(v) do t[ik] = iv end
            out[k] = t
        else
            out[k] = v
        end
    end
    if extra then
        for k, v in pairs(extra) do out[k] = v end
    end
    return out
end

local function repeat3(text)
    return {text, text, text}
end

local t4_meta = {
    bison = {
        name = "野牛", en_name = "Bison",
        desc = {
            "回合结束：若有至少一名 Lv3 友军，自身获得 +2/+2（每侧每轮限一只野牛触发）。",
            "回合结束：若有至少一名 Lv3 友军，自身获得 +4/+4（每侧每轮限一只野牛触发）。",
            "回合结束：若有至少一名 Lv3 友军，自身获得 +6/+6（每侧每轮限一只野牛触发）。",
        },
    },
    blowfish = {
        name = "河豚", en_name = "Blowfish",
        desc = {
            "受伤：对一名随机敌人造成 3 点伤害。",
            "受伤：对一名随机敌人造成 6 点伤害。",
            "受伤：对一名随机敌人造成 9 点伤害。",
        },
    },
    deer = {
        name = "鹿", en_name = "Deer",
        desc = {
            "阵亡：原位召唤一只携带辣椒的 Lv1 5/3 巴士。",
            "阵亡：原位召唤一只携带辣椒的 Lv1 10/6 巴士。",
            "阵亡：原位召唤一只携带辣椒的 Lv1 15/9 巴士。",
        },
    },
    hippo = {
        name = "河马", en_name = "Hippo",
        desc = {
            "击倒：自身存活时获得 +3/+3，每战限 3 次。",
            "击倒：自身存活时获得 +6/+6，每战限 3 次。",
            "击倒：自身存活时获得 +9/+9，每战限 3 次。",
        },
    },
    parrot = {
        name = "鹦鹉", en_name = "Parrot",
        desc = {
            "回合结束：复制紧邻身前友军的战斗技能，战斗中按 Lv1 执行。",
            "回合结束：复制紧邻身前友军的战斗技能，战斗中按 Lv2 执行。",
            "回合结束：复制紧邻身前友军的战斗技能，战斗中按 Lv3 执行。",
        },
    },
    penguin = {
        name = "企鹅", en_name = "Penguin",
        desc = {
            "回合开始：使最多两名随机 Lv2 及以上友军各获得 +1/+1。",
            "回合开始：使最多两名随机 Lv2 及以上友军各获得 +2/+2。",
            "回合开始：使最多两名随机 Lv2 及以上友军各获得 +3/+3。",
        },
    },
    skunk = {
        name = "臭鼬", en_name = "Skunk",
        desc = {
            "战斗开始：使生命最高的敌人失去 33% 当前生命，最低留 1。",
            "战斗开始：使生命最高的敌人失去 66% 当前生命，最低留 1。",
            "战斗开始：使生命最高的敌人失去 99% 当前生命，最低留 1。",
        },
    },
    squirrel = {
        name = "松鼠", en_name = "Squirrel",
        desc = {
            "回合开始：当前所有在售食物降价 1 金，最低 0 金。",
            "回合开始：当前所有在售食物降价 2 金，最低 0 金。",
            "回合开始：当前所有在售食物降价 3 金，最低 0 金。",
        },
    },
    turtle = {
        name = "乌龟", en_name = "Turtle",
        desc = {
            "阵亡：使原位身后最近的 1 名友军获得西瓜。",
            "阵亡：使原位身后最近的 2 名友军各获得西瓜。",
            "阵亡：使原位身后最近的 3 名友军各获得西瓜。",
        },
    },
    whale = {
        name = "鲸鱼", en_name = "Whale",
        desc = {
            "战斗开始吞噬前方最近的友军，阵亡时原位释放为 Lv1 基础属性新实例。",
            "战斗开始吞噬前方最近的友军，阵亡时原位释放为 Lv2 基础属性新实例。",
            "战斗开始吞噬前方最近的友军，阵亡时原位释放为 Lv3 基础属性新实例。",
        },
    },
}

local token_desc = {
    bee = {
        "由蜂蜜在原位召唤的 1/1 蜜蜂。",
        "由蜂蜜在原位召唤的 1/1 蜜蜂。",
        "由蜂蜜在原位召唤的 1/1 蜜蜂。",
    },
    bus = {
        "由 Lv1 鹿召唤的 5/3 巴士，自带辣椒。",
        "由 Lv2 鹿召唤的 10/6 巴士，自带辣椒。",
        "由 Lv3 鹿召唤的 15/9 巴士，自带辣椒。",
    },
    chick = {
        "由 Lv1 公鸡召唤的 1 血小鸡，攻击为公鸡的 50%。",
        "由 Lv2 公鸡召唤两只 1 血小鸡，攻击为公鸡的 50%。",
        "由 Lv3 公鸡召唤三只 1 血小鸡，攻击为公鸡的 50%。",
    },
    dirty_rat = {
        "由 Lv1 大鼠在敌方最前方静默召唤 1 只 1/1 脏老鼠。",
        "由 Lv2 大鼠在敌方最前方静默召唤 2 只 1/1 脏老鼠。",
        "由 Lv3 大鼠在敌方最前方静默召唤 3 只 1/1 脏老鼠。",
    },
    ram = {
        "由 Lv1 绵羊召唤两只 2/2 公羊。",
        "由 Lv2 绵羊召唤两只 4/4 公羊。",
        "由 Lv3 绵羊召唤两只 6/6 公羊。",
    },
    zombie_cricket = {
        "由 Lv1 蟋蟀召唤的 1/1 僵尸蟋蟀。",
        "由 Lv2 蟋蟀召唤的 2/2 僵尸蟋蟀。",
        "由 Lv3 蟋蟀召唤的 3/3 僵尸蟋蟀。",
    },
    zombie_fly = {
        "由 Lv1 苍蝇召唤的 4/4 僵尸苍蝇。",
        "由 Lv2 苍蝇召唤的 8/8 僵尸苍蝇。",
        "由 Lv3 苍蝇召唤的 12/12 僵尸苍蝇。",
    },
}

local food_desc = {
    apple = "使一只友方动物永久获得 +1/+1。",
    honey = "使一只友方动物获得蜂蜜装备。",
    cupcake = "使一只友方动物临时获得 +3/+3，持续至下轮开始。",
    meat_bone = "使一只友方动物获得带肉骨头装备。",
    sleeping_pill = "使一只友方动物在商店主动阵亡，触发阵亡与友军监听效果。",
    cake = "使一只友方动物获得蛋糕装备。",
    garlic = "使一只友方动物获得大蒜装备。",
    salad_bowl = "使两只不同的随机友方动物各永久获得 +1/+1。",
    bread = "使一只友方动物获得面包装备。",
    canned_food = "使当前及未来在售宠物永久获得 +1/+1，可叠加。",
    pear = "使一只友方动物永久获得 +2/+2。",
    chili = "使一只友方动物获得辣椒装备。",
    chocolate = "使一只友方动物获得 +1 经验，上限为 5。",
    sushi = "使三只不同的随机友方动物各永久获得 +1/+1。",
    melon = "使一只友方动物获得西瓜装备。",
    mushroom = "使一只友方动物获得蘑菇装备。",
    pizza = "使两只不同的随机友方动物各永久获得 +2/+2。",
    steak = "使一只友方动物获得牛排装备。",
    better_apple = "由 Lv2 蠕虫生成，使一只友方动物永久获得 +2/+2。",
    best_apple = "由 Lv3 蠕虫生成，使一只友方动物永久获得 +3/+3。",
    bread_crumbs = "由鸽子出售生成，免费使一只友方动物永久获得 +1 攻击。",
    chocolate_milk = "由 Lv1 奶牛吃巧克力生成，免费使一只友方动物永久获得 +1 攻击。",
    better_chocolate_milk = "由 Lv2 奶牛吃巧克力生成，免费使一只友方动物永久获得 +2 攻击。",
    best_chocolate_milk = "由 Lv3 奶牛吃巧克力生成，免费使一只友方动物永久获得 +3 攻击。",
    milk = "由 Lv1 奶牛买入生成，免费使一只友方动物永久获得 +1/+2。",
    better_milk = "由 Lv2 奶牛买入生成，免费使一只友方动物永久获得 +2/+4。",
    best_milk = "由 Lv3 奶牛买入生成，免费使一只友方动物永久获得 +3/+6。",
}

local function perk(id, name, en_name, phase, text)
    return {id = id, name = name, en_name = en_name, phase = phase, desc = repeat3(text)}
end

local perks = {
    perk("honey", "蜂蜜", "Honey", "both", "阵亡后在原位召唤一只 Lv1 1/1 蜜蜂，阵亡时消耗。"),
    perk("meat_bone", "带肉骨头", "Meat Bone", "battle", "战斗中每次普攻主命中额外造成 3 点伤害。"),
    perk("garlic", "大蒜", "Garlic", "battle", "战斗中受到的任何正伤害减少 2 点，最低为 1 点。"),
    perk("cake", "蛋糕", "Cake", "shop", "商店回合结束时为持有者累计 +1 金出售价值，持续生效。"),
    perk("bread", "面包", "Bread", "shop", "商店回合结束时使持有者临时获得 +7 生命，持续至下轮开始。"),
    perk("chili", "辣椒", "Chili", "battle", "战斗中攻击时对敌方第二槽额外造成 5 点溅射伤害。"),
    perk("melon", "西瓜", "Melon", "battle", "战斗中减免下一次受到的正伤害最多 20 点，触发后消耗。"),
    perk("mushroom", "蘑菇", "Mushroom", "both", "阵亡后在原位复活为同等级 1/1 新实例并继承经验与已用次数，阵亡时消耗。"),
    perk("steak", "牛排", "Steak", "battle", "战斗中下一次普攻主命中额外造成 20 点伤害，发出攻击时消耗。"),
    perk("peanut", "花生", "Peanut", "battle", "战斗中普攻主命中经格挡后若仍大于 0，使目标立即阵亡。"),
    perk("coconut", "椰子", "Coconut", "battle", "战斗中完全格挡下一次受到的正伤害，格挡后消耗。"),
}

local catalog = {}
local pets, regular_pets, pet_by_id, by_tier = {}, {}, {}, {{}, {}, {}, {}, {}, {}}
local rare_pets = {}

local function register_pet(def)
    local copy = clone(def, def.tier == 4 and t4_meta[def.id] or nil)
    pets[#pets + 1] = copy
    pet_by_id[copy.id] = copy
    if copy.rare then
        rare_pets[#rare_pets + 1] = copy
    else
        regular_pets[#regular_pets + 1] = copy
        local bucket = by_tier[copy.tier]
        bucket[#bucket + 1] = copy
    end
end

for _, tier_list in ipairs({t1, t2, t3, t4, t5, t6}) do
    for _, def in ipairs(tier_list) do
        register_pet(def)
    end
end

local tokens, token_by_id = {}, {}
for _, def in ipairs(raw_tokens) do
    local copy = clone(def, {desc = token_desc[def.id]})
    tokens[#tokens + 1] = copy
    token_by_id[copy.id] = copy
end

local foods, regular_foods, generated_foods, food_by_id = {}, {}, {}, {}
for _, def in ipairs(raw_foods) do
    local copy = clone(def, {desc = repeat3(food_desc[def.id])})
    foods[#foods + 1] = copy
    food_by_id[copy.id] = copy
    if copy.generated then
        generated_foods[#generated_foods + 1] = copy
    else
        regular_foods[#regular_foods + 1] = copy
    end
end

local perk_by_id = {}
for _, def in ipairs(perks) do perk_by_id[def.id] = def end

catalog.pets = pets
catalog.regular_pets = regular_pets
catalog.pet_by_id = pet_by_id
catalog.tokens = tokens
catalog.token_by_id = token_by_id
catalog.foods = foods
catalog.regular_foods = regular_foods
catalog.generated_foods = generated_foods
catalog.food_by_id = food_by_id
catalog.perks = perks
catalog.perk_by_id = perk_by_id
catalog.rules = clone(C)

function catalog.tier_for_round(round)
    return math.min(6, math.max(1, (round + 1) // 2))
end

function catalog.pets_at_tier(tier)
    local result = {}
    for _, def in ipairs(by_tier[tier] or {}) do
        result[#result + 1] = def
    end
    return result
end

function catalog.pets_for_tier(max_tier)
    local result = {}
    local limit = math.min(6, max_tier or 1)
    for tier = 1, limit do
        for _, def in ipairs(by_tier[tier]) do
            result[#result + 1] = def
        end
    end
    return result
end

function catalog.foods_for_tier(max_tier)
    local result = {}
    local limit = math.min(6, max_tier or 1)
    for _, def in ipairs(regular_foods) do
        if def.tier <= limit then result[#result + 1] = def end
    end
    return result
end

function catalog.counts()
    return {
        regular_pets = #regular_pets,
        rare_pets = #rare_pets,
        tokens = #tokens,
        regular_foods = #regular_foods,
        generated_foods = #generated_foods,
        perks = #perks,
        total = #regular_pets + #rare_pets + #tokens + #regular_foods + #generated_foods + #perks,
    }
end

return catalog
