package.path = "./src/?.lua;" .. package.path

local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local rng = require("autopets.rng")
local tier = require("autopets.turtle.tiers.t3")

local definitions = {
    fish = {id = "fish", tier = 1, attack = 1, health = 10},
}
for _, def in ipairs(tier) do definitions[def.id] = def end
-- Each decoy replaces itself once with the next one, keeping Ox immediately behind it.
for index = 1, 3 do
    definitions["decoy_" .. index] = {
        trigger = "faint",
        fn = function(ctx) ctx:summon("decoy_" .. (index + 1), 1, 1, 1) end,
    }
end

local catalog = {
    pet_by_id = definitions,
    token_by_id = {ram = {id = "ram", attack = 2, health = 2, token = true}},
    food_by_id = {
        apple = {id = "apple", attack = 1, health = 1},
        honey = {id = "honey", perk = "honey"},
        sleeping_pill = {id = "sleeping_pill"},
    },
    pets_for_tier = function() return {definitions.fish} end,
    foods_for_tier = function() return {} end,
    pets_at_tier = function() return {} end,
}

local checked, failures = 0, {}
local function test(name, run)
    checked = checked + 1
    local ok, err = pcall(run)
    if not ok then failures[#failures + 1] = name .. " - " .. err end
end

local function equal(actual, expected, label)
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function stats(unit, attack, health)
    assert(unit, "expected a unit")
    equal(unit.attack, attack, unit.id .. " attack")
    equal(unit.health, health, unit.id .. " health")
end

local function unit(id, level, attack, health, perk)
    return {id = id, level = level, attack = attack, health = health, perk = perk}
end

local function battle(player, enemy, seed)
    return engine.resolve(player, enemy, seed or 17, catalog)
end

local function events(result, kind, strike, id, source)
    local selected = {}
    for _, event in ipairs(result.events) do
        if event.type == kind and event.strike == strike and (not id or event.id == id)
            and (not source or event.source_id == source) then
            selected[#selected + 1] = event
        end
    end
    return selected
end

local function feed(store, id, slot, cost)
    local offer = assert(store:add_food_offer(id, {cost = cost}))
    for index, item in pairs(store.foods) do
        if item == offer then return assert(store:feed(index, slot)) end
    end
    error("missing food offer " .. id)
end

test("exact Tier 3 roster and base stats through the engine", function()
    local expected = {
        badger = {6, 3}, camel = {3, 3}, dodo = {4, 2}, dog = {3, 2}, dolphin = {4, 3},
        elephant = {3, 7}, giraffe = {1, 2}, ox = {1, 3}, rabbit = {1, 2}, sheep = {2, 2},
    }
    equal(#tier, 10, "roster size")
    for id, base in pairs(expected) do
        local def = assert(definitions[id], "missing definition " .. id)
        equal(def.tier, 3, id .. " tier")
        assert(def.name and def.en_name and #def.desc == 3, "missing catalog text for " .. id)
        local start = battle({unit(id)}, {}).events[1]
        stats(start.board.player[1], base[1], base[2])
    end
end)

for level = 1, 3 do
    local suffix = " Lv" .. level

    test("Badger faint hits both teams from the front" .. suffix, function()
        local result = battle({unit("badger", level, 7, 1), unit("fish"), unit("fish")},
            {unit("fish", 1, 8, 30), unit("fish")})
        local hits = events(result, "damage", 1, nil, "badger")
        table.remove(hits, 1) -- Badger's ordinary attack precedes its faint ability.
        equal(#hits, 2, "Badger targets")
        local damage = ({3, 7, 10})[level]
        equal(hits[1].amount, damage, "enemy damage")
        equal(hits[2].amount, damage, "ally damage")
        equal(hits[1].side, "enemy", "front target side")
        equal(hits[2].side, "player", "rear target side")
        equal(hits[1].uid, result.events[1].board.enemy[1].uid, "front enemy UID")
        equal(hits[2].uid, result.events[1].board.player[2].uid, "adjacent ally UID")
    end)

    test("Sleeping Pill Badger hits the nearest shop ally on each side across gaps" .. suffix, function()
        local store = shop.new(17, catalog)
        local front = assert(store:summon_shop("fish", 1, {health = 20}))
        local rear = assert(store:summon_shop("fish", 5, {health = 20}))
        assert(store:summon_shop("badger", 3, {level = level, attack = 7}))
        feed(store, "sleeping_pill", 3)
        local damage = ({3, 7, 10})[level]
        for _, target in ipairs({front, rear}) do
            stats(target, 1, 20 - damage)
            equal(target.base_hp, 20, "Badger damage stays separate from permanent health")
        end
        equal(store.team[1], front, "front ally remains in its slot")
        equal(store.team[5], rear, "rear ally remains in its slot")
        equal(store.team[3], nil, "Badger leaves its slot empty")
        local locked = assert(store:finish_turn())
        stats(locked[1], 1, 20 - damage)
        stats(locked[5], 1, 20 - damage)
        assert(store:advance_round())
        stats(front, 1, 20)
        stats(rear, 1, 20)
    end)

    test("Camel hurt buffs only the closest ally behind" .. suffix, function()
        local result = battle({unit("camel", level), unit("fish"), unit("fish")}, {unit("fish")})
        local buffs = events(result, "buff", 1)
        equal(#buffs, 1, "Camel buff count")
        stats(buffs[1].board.player[2], 1 + level, 10 + 2 * level)
        stats(buffs[1].board.player[3], 1, 10)
    end)

    test("Dodo gives rounded attack to the closest ally ahead" .. suffix, function()
        local result = battle({unit("fish"), unit("fish"), unit("dodo", level, 5)}, {unit("fish")})
        local buffs = events(result, "buff", 0)
        equal(#buffs, 1, "Dodo buff count")
        stats(buffs[1].board.player[1], 1, 10)
        stats(buffs[1].board.player[2], 1 + ({2, 5, 7})[level], 10)
        stats(buffs[1].board.player[3], 5, 2)
    end)

    test("Dog gains stats per Ram summoned in battle" .. suffix, function()
        local result = battle({unit("sheep"), unit("dog", level)}, {unit("fish", 1, 3, 30)})
        local buffs = events(result, "buff", 1, "dog")
        equal(#buffs, 2, "Dog battle buff count")
        for index, buff in ipairs(buffs) do
            stats(buff.board.player[buff.slot], 3 + 2 * level * index, 2 + level * index)
        end
    end)

    test("Dog shop buffs are temporary" .. suffix, function()
        local store = shop.new(17, catalog)
        local dog = assert(store:summon_shop("dog", 1, {level = level}))
        assert(store:buy(1))
        stats(dog, 3 + 2 * level, 2 + level)
        equal(dog.base_atk, 3, "Dog permanent attack")
        equal(dog.base_hp, 2, "Dog permanent health")
        local locked = assert(store:finish_turn())
        stats(locked[1], 3 + 2 * level, 2 + level)
        assert(store:advance_round())
        stats(store.team[1], 3, 2)
    end)

    test("Dolphin fires four damage per shot at the current lowest enemy" .. suffix, function()
        local result = battle({unit("dolphin", level)}, {unit("fish"), unit("fish", 1, 1, 3),
            unit("fish", 1, 1, 9)})
        local shots = events(result, "snipe", 0, "dolphin")
        local hits = events(result, "damage", 0, nil, "dolphin")
        local enemies = result.events[1].board.enemy
        equal(#shots, level, "shot count")
        equal(#hits, level, "hit count")
        for index, shot in ipairs(shots) do
            local target = enemies[index == 1 and 2 or 3]
            equal(shot.target_uid, target.uid, "snipe target")
            equal(hits[index].uid, target.uid, "damage target")
            equal(hits[index].raw, 4, "per-shot raw damage")
            equal(hits[index].amount, index == 1 and 3 or 4, "per-shot damage")
            assert(shot.seq < hits[index].seq, "snipe must precede damage")
        end
    end)

    test("Elephant attack wounds Camel once per shot" .. suffix, function()
        local result = battle({unit("elephant", level), unit("camel", 1, 3, 10), unit("fish")},
            {unit("fish", 1, 1, 30)})
        local shots = events(result, "snipe", 1, "elephant")
        local hits = events(result, "damage", 1, "camel", "elephant")
        local buffs = events(result, "buff", 1, "fish")
        equal(#shots, level, "Elephant shot count")
        equal(#hits, level, "Elephant hit count")
        equal(#buffs, level, "Camel hurt buffs")
        for index, hit in ipairs(hits) do
            equal(hit.amount, 1, "Elephant shot damage")
            equal(shots[index].target_uid, hit.uid, "Elephant snipe target")
            stats(buffs[index].board.player[3], 1 + index, 10 + 2 * index)
        end
    end)

    test("Giraffe buffs the closest allies at start of turn" .. suffix, function()
        local store = shop.new(17, catalog)
        for _ = 1, 3 do assert(store:summon_shop("fish")) end
        assert(store:summon_shop("giraffe", 4, {level = level}))
        assert(store:summon_shop("fish"))
        for slot = 1, 3 do stats(store.team[slot], 1, 10) end
        local team = assert(store:finish_turn())
        for slot = 1, 3 do stats(team[slot], 1, 10) end
        assert(store:advance_round())
        for slot = 1, 3 do
            local delta = slot >= 4 - level and 1 or 0
            stats(store.team[slot], 1 + delta, 10 + delta)
        end
        stats(store.team[4], 1, 2)
        stats(store.team[5], 1, 10)
    end)

    test("Ox gains and consumes Melon and observes its battle limit" .. suffix, function()
        local player = {unit("decoy_1", 1, 1, 1), unit("ox", level, nil, 20, "honey")}
        local result = battle(player, {unit("fish", 1, 5, 50)})
        local buffs, melon = 0, 0
        for strike = 1, 4 do
            buffs = buffs + #events(result, "buff", strike, "ox")
            for _, event in ipairs(events(result, "perk", strike, "ox")) do
                if event.perk == "melon" then melon = melon + 1 end
            end
        end
        equal(buffs, level, "Ox battle buff limit")
        equal(melon, level, "Ox Melon grants")
        local hits = events(result, "damage", 5, "ox")
        equal(#hits, 1, "first hit to Ox")
        equal(hits[1].amount, 0, "Melon blocks the attack")
        equal(hits[1].absorbed, 5, "Melon absorption")
        stats(hits[1].board.player[1], 1 + level, 20)
        equal(hits[1].board.player[1].perk, nil, "Melon consumed")
    end)

    test("Ox shop limits reset each round" .. suffix, function()
        local store = shop.new(17, catalog)
        local ox = assert(store:summon_shop("ox", 1, {level = level, perk = "honey"}))
        for i = 1, level + 1 do
            assert(store:summon_shop("fish", 1))
            feed(store, "sleeping_pill", 1)
            stats(ox, 1 + math.min(i, level), 3)
            equal(ox.perk, "melon", "Ox equips Melon")
        end
        local team = assert(store:finish_turn())
        equal(team[ox.slot].triggers_used, 0, "battle counter starts fresh")
        assert(store:advance_round())
        assert(store:summon_shop("fish", 1))
        feed(store, "sleeping_pill", 1)
        stats(ox, 1 + level + 1, 3)
    end)

    test("Rabbit buffs the eater including itself, up to three times per round" .. suffix, function()
        local store = shop.new(17, catalog)
        local rabbit = assert(store:summon_shop("rabbit", 1, {level = level}))
        local fish = assert(store:summon_shop("fish"))
        feed(store, "apple", 2)
        stats(fish, 2, 11 + level)
        feed(store, "honey", 1)
        stats(rabbit, 1, 2 + level)
        equal(rabbit.perk, "honey", "equipment counts as food")
        feed(store, "apple", 2)
        feed(store, "apple", 2, 1)
        stats(fish, 4, 13 + 2 * level)
        assert(store:finish_turn())
        assert(store:advance_round())
        feed(store, "apple", 1)
        stats(rabbit, 2, 3 + 2 * level)
    end)

    test("Sheep spawns two level-one Rams in its original position" .. suffix, function()
        local result = battle({unit("fish", 1, 1, 30), unit("sheep", level), unit("fish")},
            {unit("fish", 1, 1, 30, "chili")})
        local summons = events(result, "summon", 1, "ram")
        equal(#summons, 2, "Ram count")
        local team = summons[2].board.player
        equal(team[1].id, "fish", "front ally stays first")
        equal(team[4].id, "fish", "rear ally shifts back")
        for slot = 2, 3 do
            equal(team[slot].id, "ram", "Ram at original position")
            equal(team[slot].level, 1, "Ram level")
            stats(team[slot], 2 * level, 2 * level)
        end
    end)

    test("Sleeping Pill Sheep spawns permanent Rams in shop" .. suffix, function()
        local store = shop.new(17, catalog)
        assert(store:summon_shop("fish"))
        assert(store:summon_shop("sheep", 2, {level = level}))
        assert(store:summon_shop("fish"))
        feed(store, "sleeping_pill", 2)
        equal(#store.team, 4, "team size after Sheep faints")
        for slot = 2, 3 do
            local ram = store.team[slot]
            equal(ram.id, "ram", "shop Ram")
            equal(ram.level, 1, "shop Ram level")
            equal(ram.base_atk, 2 * level, "permanent Ram attack")
            equal(ram.base_hp, 2 * level, "permanent Ram health")
        end
    end)
end

test("Badger in the middle kills both adjacent allies in one batch", function()
    local result = battle({unit("fish", 1, 1, 3), unit("badger"), unit("fish", 1, 1, 1)},
        {unit("fish", 1, 1, 50, "chili")})
    local hits = events(result, "damage", 1, nil, "badger")
    local faints = events(result, "faint", 1, "fish")
    equal(#hits, 2, "middle Badger hit count")
    equal(#faints, 2, "adjacent ally faints")
    assert(hits[2].seq < faints[1].seq, "both hits must precede faint reactions")
    for _, hit in ipairs(hits) do equal(hit.side, "player", "hit side") end
end)

test("Sleeping Pill Badger removes both lethal targets before their shop reactions", function()
    local store = shop.new(17, catalog)
    assert(store:summon_shop("sheep", 1))
    assert(store:summon_shop("badger", 3))
    local ox = assert(store:summon_shop("ox", 5))
    feed(store, "sleeping_pill", 3)
    equal(store.team[1].id, "ram", "Sheep's first Ram uses its original slot")
    equal(store.team[2].id, "ram", "Sheep's second Ram uses the next slot")
    equal(store.team[3], nil, "Badger's slot stays empty")
    equal(store.team[5], nil, "the rear casualty stays off the board")
    equal(ox.triggers_used, 0, "Ox cannot react to another casualty in its own faint batch")
end)

test("Rear Badger only hits its front neighbor and deals at least one damage", function()
    local result = battle({unit("fish", 1, 1, 30), unit("badger", 1, 1)},
        {unit("fish", 1, 1, 50, "chili")})
    local hits = events(result, "damage", 1, nil, "badger")
    equal(#hits, 1, "rear Badger hit count")
    equal(hits[1].uid, result.events[1].board.player[1].uid, "rear Badger target")
    equal(hits[1].amount, 1, "minimum Badger damage")
end)

test("Dodo attack transfer caps at 50", function()
    local result = battle({unit("fish", 1, 49), unit("dodo", 3, 50)}, {unit("fish")})
    local buffs = events(result, "buff", 0)
    equal(#buffs, 1, "Dodo buff count")
    stats(buffs[1].board.player[1], 50, 10)
    stats(buffs[1].board.player[2], 50, 2)
end)

test("Dolphin lowest-health tie is broken by seeded RNG", function()
    local function target(seed)
        local result = battle({unit("dolphin")}, {unit("fish"), unit("fish", 1, 1, 8),
            unit("fish", 1, 1, 8)}, seed)
        local shot = assert(events(result, "snipe", 0, "dolphin")[1], "missing Dolphin shot")
        local candidates = result.events[1].board.enemy
        equal(shot.target_uid, candidates[1 + rng.new(seed):int(1, 2)].uid, "seeded tie target")
        return shot.target_uid
    end
    equal(target(1), target(1), "same-seed target")
    assert(target(1) ~= target(2), "both tied targets must be reachable")
end)

test("Elephant reselects the next ally after a lethal shot", function()
    local result = battle({unit("elephant", 3), unit("fish", 1, 1, 1), unit("fish")},
        {unit("fish", 1, 1, 30)})
    local shots = events(result, "snipe", 1, "elephant")
    equal(#shots, 3, "Elephant keeps firing")
    local team = result.events[1].board.player
    equal(shots[1].target_uid, team[2].uid, "first target")
    equal(shots[2].target_uid, team[3].uid, "successor target")
    equal(shots[3].target_uid, team[3].uid, "successor remains nearest")
end)

test("Full team Sheep with Honey has room for exactly one Ram", function()
    local result = battle({unit("sheep", 3, nil, nil, "honey"),
        unit("fish"), unit("fish"), unit("fish"), unit("fish")}, {unit("fish", 1, 2)})
    local summons = events(result, "summon", 1)
    equal(#summons, 1, "only the first summon fits")
    equal(summons[1].id, "ram", "Ram arrives before Bee")
    equal(summons[1].slot, 1, "Ram occupies Sheep's slot")
    equal(#summons[1].board.player, 5, "team capacity")
    stats(summons[1].board.player[1], 6, 6)
end)

if #failures > 0 then error(table.concat(failures, "\n"), 0) end
print(("Turtle Tier 3: %d tests passed"):format(checked))
