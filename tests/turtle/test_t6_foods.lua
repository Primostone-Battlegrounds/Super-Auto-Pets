package.path = "src/?.lua;" .. package.path

local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local board = require("autopets.turtle.board")
local rng = require("autopets.rng")

local function eq(actual, expected, label)
    assert(actual == expected, ("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)))
end

local function load(name, count)
    local ok, defs = pcall(require, "autopets.turtle." .. name)
    assert(ok, name .. " directory is missing or invalid: " .. tostring(defs))
    eq(#defs, count, name .. " definition count")
    local index = {}
    for _, def in ipairs(defs) do
        assert(not index[def.id] and def.name and def.en_name, def.id)
        index[def.id] = def
    end
    return defs, index
end

local function matches(events, kind, id)
    local selected = {}
    for _, event in ipairs(events) do
        if event.type == kind and (not id or event.id == id) then selected[#selected + 1] = event end
    end
    return selected
end

local function unit(id, level, attack, health, perk)
    return {id = id, level = level, attack = attack, health = health, perk = perk}
end

local failures = {}
local function check(name, run)
    local ok, reason = pcall(run)
    if not ok then failures[#failures + 1] = name .. ": " .. tostring(reason) end
end

local pets, pet_by_id, tokens, foods, food_by_id
check("pets", function() pets, pet_by_id = load("tiers.t6", 11) end)
check("tokens", function() tokens = select(2, load("tokens", 7)) end)
check("foods", function() foods, food_by_id = load("foods", 27) end)

local grunt = {id = "grunt", name = "Grunt", tier = 1, attack = 1, health = 1}
local function catalog()
    local defs = {grunt = grunt}
    local normal, tier_six = {grunt}, {}
    for _, def in ipairs(pets) do
        defs[def.id] = def
        if not def.rare then
            normal[#normal + 1] = def
            tier_six[#tier_six + 1] = def
        end
    end
    return {
        pet_by_id = defs, token_by_id = tokens, food_by_id = food_by_id,
        pets_for_tier = function(tier)
            return tier < 6 and {grunt} or normal
        end,
        pets_at_tier = function(tier) return tier == 6 and tier_six or {} end,
        foods_for_tier = function(tier)
            local eligible = {}
            for _, def in ipairs(foods) do
                if not def.generated and def.tier <= tier then eligible[#eligible + 1] = def end
            end
            return eligible
        end,
    }
end

local function battle(player, enemy, defs)
    local result = engine.resolve(player, enemy, 111, defs or catalog())
    eq(result.status, "resolved", "battle status")
    return result.events
end

local function store()
    return shop.new(111, catalog())
end

local function feed(s, id, slot)
    s.foods = {}
    local before = s.gold
    local offer = assert(s:add_food_offer(id))
    assert(s:feed(1, slot))
    eq(s.gold, before - offer.cost, id .. " purchase")
end

local function new_round(s)
    assert(s:finish_turn())
    assert(s:advance_round())
end

local function check_pet_rows()
    local expected = {
        boar = {10, 6, "before_attack"}, cat = {4, 5, "before_food_apply"},
        dragon = {3, 8, "buy_tier1_pet"}, fly = {4, 4, "friend_faints"},
        gorilla = {7, 10, "hurt"}, leopard = {10, 4, "start_of_battle"},
        mammoth = {4, 12, "faint"}, snake = {8, 3, "friend_ahead_attacks"},
        tiger = {6, 4, "friend_ability_repeated"}, wolverine = {5, 7, "friend_hurt"},
        sloth = {1, 1},
    }
    for id, row in pairs(expected) do
        local def = assert(pet_by_id[id], id)
        eq(def.attack, row[1], id .. " attack")
        eq(def.health, row[2], id .. " health")
        eq(def.trigger, row[3], id .. " trigger")
        eq(def.tier, id == "sloth" and 1 or 6, id .. " tier")
        for level = 1, 3 do assert(#def.desc[level] > 0, id .. " description") end
    end
    eq(pet_by_id.sloth.rare, true, "Sloth rarity")
    eq(pet_by_id.sloth.desc[1], "它真心相信你！", "Sloth description")
    -- This seed's first draw hits the rare replacement; 111 does not.
    local seed = 1
    while rng.new(seed):int(1, 10000) ~= 1 do seed = seed + 1 end
    eq(shop.new(seed, catalog()).pets[1].id, "sloth", "rare shop replacement")
    eq(store().pets[1].id, "grunt", "ordinary shop offer")
end

local function check_tokens()
    local expected = {
        bee = {1, 1}, bus = {5, 3, "chili"}, chick = {1, 1}, dirty_rat = {1, 1},
        ram = {2, 2}, zombie_cricket = {1, 1}, zombie_fly = {4, 4},
    }
    for id, row in pairs(expected) do
        local def = assert(tokens[id], id)
        eq(def.token, true, id .. " template")
        eq(def.tier, 1, id .. " tier")
        eq(def.trigger, nil, id .. " trigger")
        eq(def.perk, row[3], id .. " template perk")
        local defs = catalog()
        defs.pet_by_id.grunt = {id = "grunt", trigger = "faint", fn = function(ctx)
            -- The current summon entry point accepts starting equipment on the spawn spec.
            ctx:summon({id = id, perk = def.perk})
        end}
        local events = battle({unit("grunt")}, {unit("target", 1, 2, 20)}, defs)
        local spawned = assert(matches(events, "summon", id)[1], id)
        eq(spawned.attack, row[1], id .. " template attack")
        eq(spawned.health, row[2], id .. " template health")
        eq(spawned.board.player[1].perk, row[3], id .. " starting perk")
        local s = store()
        local recruit = assert(s:summon_shop(id))
        eq(recruit.attack, row[1], id .. " shop attack")
        eq(recruit.health, row[2], id .. " shop health")
    end
end

local function check_battle_pets(level)
    local events = battle({unit("boar", level)}, {unit("target", 1, 1, 1)})
    local first = assert(matches(events, "buff", "boar")[1])
    eq(first.attack_amount, 4 * level, "Boar attack buff")
    eq(first.health_amount, 2 * level, "Boar health buff")

    events = battle({unit("boar"), unit("tiger", level)}, {unit("target", 1, 1, 1)})
    local buffs = matches(events, "buff", "boar")
    eq(#buffs, 2, "Tiger adds one use")
    eq(buffs[2].attack_amount, 4 * level, "Tiger uses own level")
    eq(#matches(events, "skill", "tiger"), 0, "Tiger is passive")
    events = battle({unit("boar"), unit("tiger", level), unit("tiger", 3)}, {unit("target", 1, 1, 1)})
    eq(#matches(events, "buff", "boar"), 2, "Tiger cannot repeat Tiger")

    events = battle({unit("mammoth", level, 1, 1), unit("grunt"), unit("grunt")}, {unit("target", 1, 5, 40)})
    buffs = matches(events, "buff")
    eq(#buffs, 2, "Mammoth buffs both survivors")
    for _, buff in ipairs(buffs) do
        eq(buff.id, "grunt", "Mammoth target")
        eq(buff.attack_amount, 2 * level, "Mammoth attack")
        eq(buff.health_amount, 2 * level, "Mammoth health")
    end

    events = battle({unit("gorilla", level, 1, 50)}, {unit("target", 1, 4, 50)})
    local grants = 0
    for _, event in ipairs(matches(events, "perk", "gorilla")) do
        if event.perk == "coconut" then grants = grants + 1 end
    end
    eq(grants, level, "Gorilla Coconut limit")

    events = battle({unit("leopard", level, 11, 4)}, {
        unit("target", 1, 1, 30), unit("target", 1, 1, 30), unit("target", 1, 1, 30),
    })
    local seen = {}
    local snipes = matches(events, "snipe", "leopard")
    eq(#snipes, level, "Leopard target count")
    for _, shot in ipairs(snipes) do
        eq(shot.strike, 0, "Leopard opening")
        assert(not seen[shot.target_uid], "Leopard selects distinct targets")
        seen[shot.target_uid] = true
        local hit = events[shot.seq + 1]
        eq(hit.type, "damage", "Leopard damage follows snipe")
        eq(hit.uid, shot.target_uid, "Leopard hit target")
        eq(hit.amount, 5, "Leopard floors 50 percent of attack")
    end
    if level == 3 then
        for slot, snipe in ipairs(snipes) do
            eq(events[snipe.seq + 1].slot, slot, "Leopard preserves slot order when targeting every enemy")
        end
    end
    events = battle({unit("leopard", level, 1, 4)}, {unit("target", 1, 2, 10)})
    local shot = assert(matches(events, "snipe", "leopard")[1])
    eq(events[shot.seq + 1].amount, 1, "Leopard minimum damage")
    local isolated = engine.resolve({unit("leopard", level)}, {unit("target", 1, 1, 1)}, 111, catalog())
    eq(isolated.rng_state, 111, "Leopard spends no RNG when only one target is available")

    events = battle({unit("grunt", 1, 1, 40), unit("snake", level)}, {
        unit("target", 1, 1, 50), unit("target", 1, 1, 50), unit("target", 1, 1, 50),
        unit("target", 1, 1, 50), unit("target", 1, 1, 50),
    })
    snipes = matches(events, "snipe", "snake")
    eq(#snipes, 5, "Snake's five-shot limit")
    for _, snipe in ipairs(snipes) do
        eq(events[snipe.seq + 1].amount, 5 * level, "Snake shot damage")
    end

    events = battle({unit("grunt"), unit("grunt"), unit("grunt"), unit("grunt"), unit("fly", level)},
        {unit("target", 1, 50, 50), unit("target", 1, 50, 50)})
    local summons = matches(events, "summon", "zombie_fly")
    eq(#summons, 3, "Fly limit")
    for _, summon in ipairs(summons) do
        eq(summon.slot, 1, "Fly uses the fainted ally's slot")
        eq(summon.attack, 4 * level, "Zombie Fly attack")
        eq(summon.health, 4 * level, "Zombie Fly health")
    end
    local faints = matches(events, "faint")
    eq(faints[1].id, "grunt", "first faint")
    eq(faints[2].id, "zombie_fly", "Zombie Fly dies before the next ordinary ally")
    eq(faints[3].id, "grunt", "Zombie Fly faint does not start a loop")

    events = battle({unit("sloth", level)}, {unit("target", 1, 1, 1)})
    eq(#matches(events, "skill", "sloth"), 0, "Sloth has no active ability")
end

local function check_wolverine(level)
    local defs = catalog()
    -- The M1 engine does not dispatch friend_hurt. Drive the registered handler with
    -- a real battle context, including the engine's native Tiger echo.
    local wolverine = shop.copy(defs.pet_by_id.wolverine)
    wolverine.trigger = "before_attack"
    defs.pet_by_id.wolverine = wolverine
    local events = battle({unit("wolverine", level, 1, 50), unit("tiger", 2)},
        {unit("target", 1, 1, 50), unit("rear", 1, 1, 2, "melon")}, defs)
    local losses = matches(events, "buff", "rear")
    eq(#losses, 1, "Wolverine clamp prevents redundant removals after the first cycle")
    eq(losses[1].strike, 4, "Wolverine waits for four calls")
    eq(losses[1].board.enemy[2].health, 1, "Wolverine leaves at least one health")
    eq(losses[1].board.enemy[2].perk, "melon", "Wolverine bypasses equipment")
    local front = matches(events, "buff", "target")
    eq(front[1].health_delta, -3 * level, "Wolverine level")
    eq(front[2].health_delta, -6, "Wolverine Tiger echo")
    eq(front[3].strike, 8, "Wolverine resumes counting after the fourth call")
end

local function check_shop_pets(level)
    local s = store()
    local cat = s:summon_shop("cat", 1, {level = level})
    local eater = s:summon_shop("grunt")
    for _ = 1, 3 do feed(s, "apple", 2) end
    eq(cat.triggers_used, 2, "Cat twice per round")
    eq(eater.attack, 4 + 2 * level, "Cat scales direct food stats twice")
    new_round(s)
    feed(s, "cupcake", 2)
    eq(eater.temp_atk, 3 * (level + 1), "Cat applies to temporary stats")

    s = store()
    local dragon = s:summon_shop("dragon", 1, {level = level})
    eater = s:summon_shop("grunt")
    for purchase = 1, 5 do
        s.gold, s.pets[1] = 10, {id = "grunt", cost = 3}
        assert(s:buy(1))
        eq(s.team[3].attack, purchase <= 4 and level + 1 or 1, "Dragon includes the new purchase")
        assert(s:sell(3))
    end
    eq(dragon.attack, 3, "Dragon excludes itself")
    eq(eater.attack, 1 + 4 * level, "Dragon stops after four purchases")
    new_round(s)
    s.pets[1] = {id = "grunt", cost = 3}
    assert(s:buy(1))
    eq(eater.attack, 1 + 5 * level, "Dragon resets next round")
    assert(s:sell(3))
    s.gold, s.pets[1] = 10, {id = "tiger", cost = 3}
    assert(s:buy(1))
    eq(eater.attack, 1 + 5 * level, "Dragon ignores higher-tier purchases")

    s = store()
    local blocked_fly = s:summon_shop("fly", 1, {level = level})
    s:summon_shop("grunt", 2, {perk = "honey"})
    for _ = 1, 3 do s:summon_shop("grunt") end
    feed(s, "sleeping_pill", 2)
    eq(board.count(s.team), 5, "Honey fills the only open slot")
    eq(blocked_fly.triggers_used, 0, "Fly retains its use when the team is full")

    s = store()
    s:summon_shop("mammoth", 1, {level = level, perk = "honey"})
    local fly = s:summon_shop("fly", 2, {level = level})
    feed(s, "sleeping_pill", 1)
    eq(fly.attack, 4 + 2 * level, "Mammoth buffs the shop survivor")
    eq(fly.health, 4 + 2 * level, "Mammoth shop health buff")
    eq(s.team[1].id, "bee", "Honey summons first at the departed slot")
    eq(s.team[2].id, "zombie_fly", "Fly summons next at the departed slot")
    eq(s.team[2].attack, 4 * level, "shop Zombie Fly attack")
    feed(s, "sleeping_pill", 2)
    eq(board.count(s.team), 2, "Zombie Fly does not summon another in the shop")
    eq(s.team[2], nil, "Zombie Fly's slot stays open")
    for _ = 1, 3 do
        s:summon_shop("grunt", 1)
        feed(s, "sleeping_pill", 1)
    end
    eq(fly.triggers_used, 3, "shop Fly limit")
    new_round(s)
    s:summon_shop("grunt", 1)
    feed(s, "sleeping_pill", 1)
    eq(fly.triggers_used, 1, "shop Fly resets next round")

    s = store()
    local sloth = s:summon_shop("sloth", 1, {level = level})
    feed(s, "apple", 1)
    eq(sloth.attack, 2, "Sloth can eat")
    eq(sloth.level, level, "Sloth uses normal level state")
end

local food_rows = {
    apple = {1, 3, 1, 1}, honey = {1, 3, 0, 0, "honey"},
    cupcake = {2, 3, 3, 3}, meat_bone = {2, 3, 0, 0, "meat_bone"}, sleeping_pill = {2, 1, 0, 0},
    cake = {3, 3, 0, 0, "cake"}, garlic = {3, 3, 0, 0, "garlic"}, salad_bowl = {3, 3, 1, 1, nil, 2},
    bread = {4, 3, 0, 0, "bread"}, canned_food = {4, 3, 1, 1}, pear = {4, 3, 2, 2},
    chili = {5, 3, 0, 0, "chili"}, chocolate = {5, 3, 0, 0}, sushi = {5, 3, 1, 1, nil, 3},
    melon = {6, 3, 0, 0, "melon"}, mushroom = {6, 3, 0, 0, "mushroom"},
    pizza = {6, 3, 2, 2, nil, 2}, steak = {6, 3, 0, 0, "steak"},
    better_apple = {1, 2, 2, 2}, best_apple = {1, 2, 3, 3}, bread_crumbs = {1, 0, 1, 0},
    chocolate_milk = {1, 0, 1, 0}, better_chocolate_milk = {1, 0, 2, 0}, best_chocolate_milk = {1, 0, 3, 0},
    milk = {1, 0, 1, 2}, better_milk = {1, 0, 2, 4}, best_milk = {1, 0, 3, 6},
}

local function check_food(id, row)
    local def = assert(food_by_id[id], id)
    eq(def.tier, row[1], id .. " tier")
    eq(def.cost, row[2], id .. " price")
    eq(def.generated == true, row[2] < 3 and id ~= "sleeping_pill", id .. " generated flag")
    local s = store()
    if id == "canned_food" then
        feed(s, id)
        feed(s, id)
        assert(s:buy(1))
        eq(s.team[1].attack, 3, "Canned Food updates an existing offer")
        eq(s.team[1].health, 3, "Canned Food health stacks")
        new_round(s)
        assert(s:buy(1))
        eq(s.team[2].attack, 3, "Canned Food persists on future stock")
        return
    end
    for _ = 1, 4 do s:summon_shop("grunt", nil, {perk = "garlic"}) end
    if row[6] then
        feed(s, id)
        local changed = 0
        for _, target in ipairs(s.team) do
            if target.attack > 1 then
                eq(target.attack, 1 + row[3], id .. " attack")
                eq(target.health, 1 + row[4], id .. " health")
                changed = changed + 1
            end
        end
        eq(changed, row[6], id .. " distinct recipients")
        for slot = 2, 4 do assert(s:sell(slot)) end
        local attack = s.team[1].attack
        feed(s, id)
        eq(s.team[1].attack, attack + row[3], id .. " works with fewer teammates")
        return
    end
    local target = s.team[1]
    if id == "chocolate" then
        s.tier, target.xp = 5, 1
        feed(s, id, 1)
        eq(target.xp, 2, "Chocolate grants experience")
        eq(target.level, 2, "Chocolate levels up")
        eq(#s.rewards, 1, "Chocolate generates reward")
        for _ = 1, 4 do
            s.gold = 10
            feed(s, id, 1)
        end
        eq(target.xp, 5, "Chocolate respects XP cap")
        eq(target.level, 3, "Chocolate can reach level three")
        eq(#s.rewards, 2, "Chocolate rewards only at thresholds")
    else
        feed(s, id, 1)
    end
    if id == "sleeping_pill" then
        eq(board.count(s.team), 3, "Sleeping Pill removes the target")
        eq(s.team[1], nil, "Sleeping Pill leaves the target's slot open")
        eq(target.health, 0, "Sleeping Pill faints the target")
        return
    end
    eq(target.attack, 1 + row[3], id .. " attack")
    eq(target.health, 1 + row[4], id .. " health")
    eq(target.perk, row[5] or "garlic", id .. " equipment")
    eq(s.team[2].attack, 1, id .. " leaves other pets alone")
    new_round(s)
    eq(target.attack, id == "cupcake" and 1 or (1 + row[3]), id .. " attack duration")
    eq(target.health, id == "cupcake" and 1 or (1 + row[4]), id .. " health duration")
end

local function check_cat_stack()
    local s = store()
    local low = s:summon_shop("cat")
    local high = s:summon_shop("cat", 2, {level = 3})
    local target = s:summon_shop("grunt")
    s.gold = 30
    feed(s, "canned_food")
    feed(s, "honey", 3)
    feed(s, "chocolate", 3)
    eq(low.triggers_used, 0, "Cat ignores equipment, experience and Canned Food")
    eq(high.triggers_used, 0, "second Cat ignores non-stat foods")
    feed(s, "milk", 3)
    eq(target.attack, 6, "Cat levels add in the multiplier")
    eq(target.health, 11, "Cat multiplies generated food health")
    feed(s, "pizza")
    eq(low.triggers_used, 2, "multi-target food costs one Cat use")
    eq(high.triggers_used, 2, "both Cats are exhausted")
    local attack = target.attack
    feed(s, "apple", 3)
    eq(target.attack, attack + 1, "exhausted Cats do not multiply")

    s = store()
    low = s:summon_shop("cat")
    target = s:summon_shop("grunt")
    feed(s, "apple", 2)
    feed(s, "apple", 2)
    high = s:summon_shop("cat", 1, {level = 3})
    feed(s, "apple", 3)
    eq(target.attack, 9, "only a Cat with uses remaining contributes")
    eq(low.triggers_used, 2, "exhausted Cat stays exhausted")
    eq(high.triggers_used, 1, "new Cat uses one charge")
end

if pet_by_id and tokens and food_by_id then
    check("pet directory", check_pet_rows)
    check("token directory and summons", check_tokens)
    for level = 1, 3 do
        check("battle level " .. level, function() check_battle_pets(level) end)
        check("shop level " .. level, function() check_shop_pets(level) end)
        check("Wolverine level " .. level, function() check_wolverine(level) end)
    end
    for id, row in pairs(food_rows) do check(id, function() check_food(id, row) end) end
    check("Cat stacking", check_cat_stack)
end

assert(#failures == 0, table.concat(failures, "\n"))
print("Turtle Tier 6, Sloth, tokens and foods passed")
