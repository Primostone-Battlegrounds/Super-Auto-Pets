package.path = "src/?.lua;" .. package.path

local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local rng = require("autopets.rng")
local tests, failures = {}, {}

local function eq(actual, expected, label)
    assert(actual == expected, ("%s: expected %s, got %s"):format(
        label or "value", tostring(expected), tostring(actual)))
end

local metadata = {
    {"ant", 2, 2, "faint"}, {"beaver", 3, 2, "sell"}, {"cricket", 1, 3, "faint"},
    {"duck", 2, 2, "sell"}, {"fish", 2, 3, "level_up"}, {"horse", 2, 1, "friend_summoned"},
    {"mosquito", 2, 2, "start_of_battle"}, {"otter", 1, 4, "buy"}, {"pig", 4, 1, "sell"},
    {"pigeon", 3, 2, "sell"}, {"crab", 4, 1, "start_of_battle"}, {"flamingo", 3, 2, "faint"},
    {"hedgehog", 4, 2, "faint"}, {"kangaroo", 2, 2, "friend_ahead_attacks"},
    {"peacock", 2, 5, "hurt"}, {"rat", 3, 6, "faint"}, {"snail", 2, 3, "end_of_turn"},
    {"spider", 2, 2, "faint"}, {"swan", 1, 2, "start_of_turn"}, {"worm", 1, 4, "start_of_turn"},
}
local tiers = {
    require("autopets.turtle.tiers.t1"),
    (require("autopets.turtle.tiers.t2")),
}

local tier3_ids = {"badger", "camel", "dodo", "dog", "dolphin", "elephant", "giraffe", "ox", "rabbit", "sheep"}
local tier3 = {}
local catalog = {pet_by_id = {}, token_by_id = {}, food_by_id = {}}
for _, definitions in ipairs(tiers) do
    for _, def in ipairs(definitions) do catalog.pet_by_id[def.id] = def end
end
for i, id in ipairs(tier3_ids) do
    tier3[i] = {id = id, tier = 3, attack = i, health = i}
    catalog.pet_by_id[id] = tier3[i]
end
for _, id in ipairs({"zombie_cricket", "dirty_rat", "bee"}) do
    catalog.token_by_id[id] = {id = id, attack = 1, health = 1}
end
for _, id in ipairs({"apple", "better_apple", "best_apple", "bread_crumbs", "sleeping_pill"}) do
    catalog.food_by_id[id] = {id = id}
end
function catalog.pets_at_tier(tier) return ({tiers[1], tiers[2], tier3})[tier] or {} end
function catalog.pets_for_tier() return tiers[1] end
function catalog.foods_for_tier() return {catalog.food_by_id.apple} end

local function pet(id, attack, health, level, perk)
    return {id = id, attack = attack, health = health, level = level, perk = perk}
end

local function battle(player, enemy, seed)
    return engine.resolve(player, enemy, seed or 1, catalog)
end

local function events(result, kind, field, value, strike)
    local selected = {}
    for _, event in ipairs(result.events) do
        if event.type == kind and (not field or event[field] == value) and (not strike or event.strike == strike) then
            selected[#selected + 1] = event
        end
    end
    return selected
end

local function stock(store, shelf, slot, id, cost, frozen)
    store[shelf][slot] = {id = id, cost = cost, base_cost = cost, frozen = frozen or false}
end

local function summon(store, id, level)
    return assert(store:summon_shop(id, nil, {level = level}), "missing definition for " .. id)
end

local function advance(store)
    assert(store:finish_turn())
    assert(store:advance_round())
end

local function stats(unit, attack, health)
    eq(unit.attack, attack, unit.id .. " attack")
    eq(unit.health, health, unit.id .. " health")
end

function tests.ant(level)
    local result = battle({pet("ant", nil, nil, level), pet("fish"), pet("fish"), pet("fish")}, {pet("pig", 5, 20)})
    local buffs = events(result, "buff", nil, nil, 1)
    eq(#buffs, 1, "one friend buffed")
    eq(buffs[1].uid, 1 + rng.new(1):int(1, 3), "seeded friend")
    local buff = buffs[1]
    local unit = buff.board.player[buff.slot - 1]
    eq(unit.uid, buff.uid)
    stats(unit, 2 + level, 3 + level)

    local store = shop.new(1, catalog)
    summon(store, "ant", level).perk = "honey"
    local ally = summon(store, "fish", 1)
    stock(store, "foods", 1, "sleeping_pill", 1)
    assert(store:feed(1, 1))
    stats(ally, 2 + level, 3 + level)
    eq(ally.base_hp, 3 + level)
    eq(store.team[1].id, "bee")
end

function tests.beaver(level)
    local store = shop.new(1, catalog)
    summon(store, "beaver", level)
    local random = rng.new(1)
    random.state = store.rng.state
    local slots, chosen = {1, 2, 3, 4}, {}
    for _ = 1, 2 do chosen[table.remove(slots, random:int(1, #slots))] = true end
    for _ = 1, 4 do summon(store, "fish", 1) end
    assert(store:sell(1))
    eq(store.team[1], nil)
    for i = 1, 4 do stats(store.team[i + 1], 2 + (chosen[i] and level or 0), 3) end
end

function tests.cricket(level)
    local result = battle({pet("fish", 1, 1, 1, "honey"), pet("cricket", nil, nil, level), pet("fish")},
        {pet("pig", 4, 50, 1, "chili")})
    local summoned = events(result, "summon", "id", "zombie_cricket", 1)
    eq(#summoned, 1)
    local event = summoned[1]
    eq(event.slot, 2, "original anchor behind bee")
    eq(event.board.player[1].id, "bee")
    local unit = event.board.player[2]
    stats(unit, level, level)
    eq(unit.level, 1)
    eq(unit.xp, 0)
    eq(event.board.player[3].id, "fish")

    local store = shop.new(1, catalog)
    summon(store, "fish", 1)
    local cricket = summon(store, "cricket", level)
    summon(store, "fish", 1)
    stock(store, "foods", 1, "sleeping_pill", 1)
    assert(store:feed(1, cricket.slot))
    eq(store.team[2].id, "zombie_cricket")
    eq(store.team[2].level, 1)
    stats(store.team[2], level, level)
end

function tests.duck(level)
    local store = shop.new(1, catalog)
    summon(store, "duck", level)
    for i = 1, 3 do stock(store, "pets", i, "fish", 3, i == 2) end
    stock(store, "rewards", 1, "fish", 3, true)
    assert(store:sell(1))
    eq(store.shop_buff_hp, 0, "no future bonus")
    assert(store:reroll())
    stock(store, "pets", 1, "fish", 3)
    assert(store:buy(1))
    stats(store.team[1], 2, 3)
    assert(store:buy(2))
    stats(store.team[2], 2, 3 + level)
    assert(store:combine(1, 1, true))
    stats(store.team[1], 3, 4 + level)
    eq(catalog.pet_by_id.fish.health, 3)

    store = shop.new(1, catalog)
    summon(store, "duck", level)
    stock(store, "pets", 1, "fish", 3)
    assert(store:sell(1))
    assert(store:buy(1))
    stats(store.team[1], 2, 3 + level)
end

function tests.fish(level)
    local store = shop.new(1, catalog)
    local fish = summon(store, "fish", level)
    for _ = 1, 3 do summon(store, "pig", 1) end
    local expected = {0, 0, 0}
    if level < 3 then
        local random = rng.new(1)
        random.state = store.rng.state
        random:int(1, #tiers[2])
        local slots = {1, 2, 3}
        for _ = 1, 2 do expected[table.remove(slots, random:int(1, #slots))] = level end
    end
    fish.xp = ({1, 4, 5})[level]
    stock(store, "pets", 1, "fish", 3)
    assert(store:combine(1, 1))
    eq(fish.level, math.min(3, level + 1))
    stats(fish, 3, 4)
    for i, buff in ipairs(expected) do stats(store.team[i + 1], 4 + buff, 1 + buff) end
    eq(#store.rewards, level == 3 and 0 or 1)
end

function tests.horse(level)
    local result = battle({pet("cricket"), pet("horse", nil, nil, level), pet("fish")}, {pet("pig", 4, 12)})
    local buffs = events(result, "buff", nil, nil, 1)
    eq(#buffs, 1)
    eq(buffs[1].id, "zombie_cricket")
    stats(buffs[1].board.player[1], 1 + level, 1)

    local store = shop.new(1, catalog)
    summon(store, "horse", level)
    stock(store, "pets", 1, "fish", 3)
    assert(store:buy(1))
    local fish = store.team[2]
    stats(fish, 2 + level, 3)
    eq(fish.base_atk, 2)
    advance(store)
    stats(fish, 2, 3)
end

function tests.mosquito(level)
    local result = battle({pet("mosquito", nil, nil, level)}, {pet("pig", 4, 8), pet("fish"), pet("fish"), pet("fish")})
    local snipes = events(result, "snipe", nil, nil, 0)
    local hits = events(result, "damage", nil, nil, 0)
    eq(#snipes, level)
    eq(#hits, level)
    local random, candidates, expected = rng.new(1), {2, 3, 4, 5}, {}
    for _ = 1, level do expected[table.remove(candidates, random:int(1, #candidates))] = true end
    for i, snipe in ipairs(snipes) do
        eq(snipe.id, "mosquito")
        eq(snipe.target_uid, hits[i].uid)
        assert(expected[snipe.target_uid], "unique seeded enemy")
        expected[snipe.target_uid] = nil
        eq(hits[i].amount, 1)
        assert(snipe.seq < hits[i].seq)
    end
end

function tests.otter(level)
    local store = shop.new(1, catalog)
    local otter = summon(store, "otter", level)
    for _ = 1, 4 do summon(store, "fish", 1) end
    local random, slots, selected = rng.new(1), {2, 3, 4, 5}, {}
    random.state = store.rng.state
    for _ = 1, level do selected[table.remove(slots, random:int(1, #slots))] = true end
    stock(store, "pets", 1, "otter", 3)
    assert(store:combine(1, 1))
    stats(otter, 2, 5)
    for i = 2, 5 do stats(store.team[i], 2, selected[i] and 4 or 3) end
    if level == 1 then
        store = shop.new(1, catalog)
        local ally = summon(store, "fish", 1)
        stock(store, "pets", 1, "otter", 3)
        assert(store:buy(1))
        stats(ally, 2, 4)
        stats(store.team[2], 1, 4)
    end
end

function tests.pig(level)
    local store = shop.new(1, catalog)
    summon(store, "pig", level)
    assert(store:sell(1))
    eq(store.gold, 10 + 2 * level)
    eq(#store.team, 0)
end

function tests.pigeon(level)
    local store = shop.new(1, catalog)
    summon(store, "pigeon", level)
    stock(store, "foods", 1, "apple", 3, true)
    assert(store:sell(1))
    eq(#store.foods, level + 1)
    eq(store.foods[1].id, "apple")
    assert(store.foods[1].frozen)
    for i = 2, level + 1 do
        eq(store.foods[i].id, "bread_crumbs")
        eq(store.foods[i].cost, 0)
    end

    -- Buying generated food leaves a hole. New sales append behind retained stock.
    store = shop.new(1, catalog)
    summon(store, "pigeon", level)
    local target = summon(store, "fish", 1)
    stock(store, "foods", 1, "apple", 3, true)
    stock(store, "foods", 2, "bread_crumbs", 0)
    stock(store, "foods", 3, "better_apple", 2, true)
    assert(store:feed(2, target.slot))
    assert(store:sell(1))
    eq(store.foods[2], false)
    eq(store.foods[3].id, "better_apple")
    for i = 4, 3 + level do
        eq(store.foods[i].id, "bread_crumbs")
        eq(store.foods[i].cost, 0)
    end
end

function tests.crab(level)
    local result = battle({pet("crab", nil, 30, level), pet("fish", 1, 41), pet("fish", 1, 8)},
        {pet("pig", 50, 8)})
    local buffs = events(result, "buff", "id", "crab", 0)
    eq(#buffs, 1)
    local capped = math.min(50, 30 + (41 * 25 * level) // 100)
    stats(buffs[1].board.player[1], 4, capped)
    eq(buffs[1].board.player[1].max_health, capped)
    local wounded = pet("fish", 1, 41)
    wounded.max_health = 50
    result = battle({pet("crab", nil, nil, level), wounded}, {pet("pig", 50, 8)})
    stats(events(result, "buff", "id", "crab", 0)[1].board.player[1], 4, 1 + (41 * 25 * level) // 100)
    result = battle({pet("crab", nil, nil, level)}, {pet("pig", 9, 8)})
    eq(#events(result, "buff", "id", "crab", 0), 0)
end

function tests.flamingo(level)
    local result = battle({pet("fish", 1, 20), pet("flamingo", nil, nil, level), pet("fish"), pet("fish"), pet("fish")},
        {pet("pig", 4, 30, 1, "chili")})
    local buffs = events(result, "buff", nil, nil, 1)
    eq(#buffs, 2)
    eq(buffs[1].uid, 3)
    eq(buffs[2].uid, 4)
    stats(buffs[2].board.player[1], 1, 16)
    stats(buffs[2].board.player[2], 2 + level, 3 + level)
    stats(buffs[2].board.player[3], 2 + level, 3 + level)
    stats(buffs[2].board.player[4], 2, 3)

    local store = shop.new(1, catalog)
    summon(store, "fish", 1)
    summon(store, "flamingo", level)
    for _ = 1, 3 do summon(store, "fish", 1) end
    stock(store, "foods", 1, "sleeping_pill", 1)
    assert(store:feed(1, 2))
    for i, ally in ipairs(store.team) do
        local buff = (i == 2 or i == 3) and level or 0
        stats(ally, 2 + buff, 3 + buff)
    end
end

function tests.hedgehog(level)
    local result = battle({pet("hedgehog", nil, nil, level), pet("fish", 1, 14), pet("fish", 1, 14)},
        {pet("pig", 3, 20), pet("fish", 1, 14), pet("fish", 1, 14)})
    local hits = events(result, "damage", "source_id", "hedgehog", 1)
    eq(#hits, 6, "one attack plus five targets")
    local seen = {}
    for i = 2, #hits do
        eq(hits[i].amount, 2 * level)
        eq(hits[i].health, (hits[i].id == "pig" and 16 or 14) - 2 * level)
        assert(hits[i].uid ~= 1 and not seen[hits[i].uid])
        seen[hits[i].uid] = true
    end
    eq(#events(result, "faint", "id", "hedgehog"), 1)
end

function tests.kangaroo(level)
    local result = battle({pet("fish", 1, 1), pet("kangaroo", nil, nil, level), pet("kangaroo", nil, nil, level)},
        {pet("pig", 4, 30)})
    local buffs = events(result, "buff", "id", "kangaroo", 1)
    eq(#buffs, 1)
    eq(buffs[1].uid, 2)
    stats(buffs[1].board.player[2], 2 + level, 2 + level)
    stats(buffs[1].board.player[3], 2, 2)
end

function tests.peacock(level)
    local result = battle({pet("peacock", nil, nil, level)}, {pet("fish", 3, 50)})
    local buffs = events(result, "buff", "id", "peacock")
    eq(#buffs, 1, "no buff on fatal damage")
    stats(buffs[1].board.player[1], 2 + 3 * level, 2)
    eq(buffs[1].strike, 1)
    result = battle({pet("peacock", nil, nil, level, "coconut")}, {pet("fish", 3, 50)})
    eq(#events(result, "buff", "id", "peacock", 1), 0, "no buff on blocked hit")
end

function tests.rat(level)
    for enemy_size = 2, 5 do
        local enemies = {pet("pig", 7, 20), pet("horse", nil, nil, 3)}
        while #enemies < enemy_size do enemies[#enemies + 1] = pet("fish") end
        local result = battle({pet("rat", nil, nil, level)}, enemies)
        local summons = events(result, "summon", "id", "dirty_rat", 1)
        eq(#summons, math.min(level, 5 - enemy_size))
        for i, event in ipairs(summons) do
            eq(event.slot, i)
            eq(event.side, "enemy")
            eq(event.source_uid, 1)
            stats(event.board.enemy[i], 1, 1)
            eq(event.board.enemy[i].level, 1)
            eq(event.board.enemy[i + 1].id, "pig")
            eq(event.board.enemy[i + 2].id, "horse")
        end
        eq(#events(result, "buff", "id", "dirty_rat"), 0)
    end
end

function tests.snail(level)
    local recent_battles = {
        loss = battle({pet("fish", 1, 1)}, {pet("pig", 2, 2)}),
        draw = battle({pet("fish", 1, 1)}, {pet("pig", 1, 1)}),
        win = battle({pet("fish", 2, 2)}, {pet("pig", 1, 1)}),
    }
    for _, outcome in ipairs({"first turn", "loss", "draw", "win"}) do
        local store = shop.new(1, catalog)
        if outcome ~= "first turn" then
            advance(store)
            store.last_outcome = recent_battles[outcome].outcome
            eq(store.last_outcome, outcome)
        end
        for _ = 1, 4 do summon(store, "fish", 1) end
        summon(store, "snail", level)
        local locked = assert(store:finish_turn())
        for i = 1, 4 do stats(locked[i], 2 + (outcome == "loss" and i > 1 and level or 0), 3) end
        stats(locked[5], 2, 3)
    end
    local store = shop.new(1, catalog)
    advance(store)
    store.last_outcome = "loss"
    summon(store, "fish", 1)
    summon(store, "snail", level)
    summon(store, "fish", 1)
    local locked = assert(store:finish_turn())
    stats(locked[1], 2 + level, 3)
    stats(locked[3], 2, 3)
end

function tests.spider(level)
    for _, seed in ipairs({1, 2, 7, 42}) do
        local expected = tier3_ids[rng.new(seed):int(1, 10)]
        local result = battle({pet("spider", nil, nil, level, "honey"), pet("fish")}, {pet("pig", 4, 30)}, seed)
        local spawned = events(result, "summon", nil, nil, 1)
        eq(#spawned, 2)
        eq(spawned[1].id, expected)
        eq(spawned[1].slot, 1)
        local unit = spawned[1].board.player[1]
        stats(unit, 2 * level, 2 * level)
        eq(unit.level, level)
        eq(unit.xp, ({0, 2, 5})[level])
        eq(spawned[2].id, "bee")
        eq(spawned[2].slot, 2)
        eq(spawned[2].board.player[3].id, "fish")
    end
    local store = shop.new(1, catalog)
    summon(store, "spider", level)
    local random = rng.new(1)
    random.state = store.rng.state
    stock(store, "foods", 1, "sleeping_pill", 1)
    assert(store:feed(1, 1))
    eq(store.team[1].id, tier3_ids[random:int(1, 10)])
    eq(store.team[1].level, level)
    stats(store.team[1], 2 * level, 2 * level)
end

function tests.swan(level)
    local store = shop.new(1, catalog)
    summon(store, "swan", level)
    eq(store.gold, 10)
    advance(store)
    eq(store.gold, 10 + level)
    assert(store:reroll())
    eq(store.gold, 9 + level)
end

function tests.worm(level)
    local store = shop.new(1, catalog)
    summon(store, "worm", level)
    stock(store, "foods", 1, "apple", 3, true)
    advance(store)
    eq(#store.foods, 2)
    assert(store.foods[1].frozen)
    eq(store.foods[1].cost, 3)
    eq(store.foods[2].id, ({"apple", "better_apple", "best_apple"})[level])
    eq(store.foods[2].cost, 2)
    assert(store:reroll())
    eq(#store.foods, 1)
end

local count = 0
local function check(name, fn)
    count = count + 1
    local ok, err = pcall(fn)
    if not ok then failures[#failures + 1] = name .. " - " .. err end
end
for tier = 1, 2 do
    check("tier " .. tier .. " count", function() eq(#tiers[tier], 10) end)
end
for i, row in ipairs(metadata) do
    local id, attack, health, trigger = table.unpack(row)
    local tier = (i - 1) // 10 + 1
    check(id .. " metadata", function()
        local def = assert(catalog.pet_by_id[id], "missing pet definition")
        eq(def, tiers[tier][(i - 1) % 10 + 1], "registry order")
        eq(def.tier, tier)
        eq(def.trigger, trigger)
        eq(def.attack, attack)
        eq(def.health, health)
        assert(def.name:find("[\128-\255]") and def.en_name:lower() == id)
        eq(#def.desc, 3)
        for _, desc in ipairs(def.desc) do assert(desc:find("[\128-\255]"), "Chinese description required") end
    end)
    for level = 1, 3 do
        check(id .. " Lv" .. level, function()
            assert(catalog.pet_by_id[id], "missing pet definition")
            tests[id](level)
        end)
    end
end
if #failures > 0 then
    for _, failure in ipairs(failures) do print(failure) end
    error(("%d/%d Turtle Tier 1–2 checks failed"):format(#failures, count))
end
print(("%d Turtle Tier 1–2 checks passed"):format(count))
