package.path = "src/?.lua;" .. package.path

local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local tier = require("autopets.turtle.tiers.t4")
local failures, checked = {}, 0

local function test(name, fn)
    local ok, err = pcall(fn)
    checked = checked + 1
    if not ok then failures[#failures + 1] = name .. " - " .. tostring(err) end
end

local function eq(actual, expected)
    assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function stats(pet, attack, health)
    eq(pet.attack, attack)
    eq(pet.health, health)
end

local apple = {id = "apple", tier = 1, attack = 1, health = 1}
local pill = {id = "sleeping_pill", tier = 2}
local fish = {id = "fish", tier = 1, attack = 2, health = 3}
local tiger = {id = "tiger", tier = 6, attack = 4, health = 3}
local bus = {id = "bus", attack = 5, health = 3, perk = "chili"}
local catalog = {
    pet_by_id = {fish = fish, tiger = tiger}, token_by_id = {bus = bus},
    food_by_id = {apple = apple, sleeping_pill = pill},
    foods_for_tier = function() return {apple} end,
    pets_at_tier = function() return {} end,
    pets_for_tier = function() return {fish} end,
}
for _, def in ipairs(tier) do catalog.pet_by_id[def.id] = def end

local function pet(id, level, attack, health, perk)
    return {id = id, level = level or 1, attack = attack, health = health, perk = perk}
end

local function resolve(player, enemy, seed)
    local result = engine.resolve(player, enemy, seed or 17, catalog)
    eq(result.status, "resolved")
    return result
end

local function events(result, kind, id, strike)
    local found = {}
    for _, event in ipairs(result.events) do
        if event.type == kind and (not id or event.id == id) and (not strike or event.strike == strike) then
            found[#found + 1] = event
        end
    end
    return found
end

local function advance(store)
    assert(store:finish_turn())
    assert(store:advance_round())
end

local expected = {
    bison = {4, 4}, blowfish = {3, 6}, deer = {2, 2}, hippo = {4, 6}, parrot = {4, 2},
    penguin = {2, 3}, skunk = {3, 5}, squirrel = {3, 5}, turtle = {2, 5}, whale = {3, 7},
}

test("registers exactly ten Tier 4 pets with the specified base stats", function()
    eq(#tier, 10)
    for id, values in pairs(expected) do
        local def = assert(catalog.pet_by_id[id], id)
        eq(def.tier, 4)
        stats(assert(shop.new(17, catalog):summon_shop(id)), values[1], values[2])
    end
end)

for level = 1, 3 do
    local suffix = " Lv" .. level
    test("Bison grows only with a level-three friend" .. suffix, function()
        local store = shop.new(17, catalog)
        assert(store:summon_shop("bison", nil, {level = level}))
        assert(store:summon_shop("fish", nil, {level = 2}))
        stats(assert(store:finish_turn())[1], 4, 4)
        assert(store:advance_round())
        assert(store:summon_shop("fish", nil, {level = 3}))
        stats(assert(store:finish_turn())[1], 4 + 2 * level, 4 + 2 * level)
    end)

    test("Blowfish emits one snipe before its retaliation damage" .. suffix, function()
        local result = resolve({pet("blowfish", level)}, {pet("front", 1, 1, 30), pet("back", 1, 1, 30)})
        local snipes = events(result, "snipe", "blowfish", 1)
        eq(#snipes, 1)
        local snipe = snipes[1]
        local hit = result.events[snipe.seq + 1]
        eq(hit.type, "damage")
        eq(hit.uid, snipe.target_uid)
        eq(hit.source_uid, snipe.uid)
        eq(hit.amount, 3 * level)
    end)

    test("Deer replaces its original slot with a level-one Chili Bus that splashes" .. suffix, function()
        local result = resolve({pet("deer", level)}, {pet("front", 1, 2, 40), pet("back", 1, 1, 20)})
        local spawn = assert(events(result, "summon", "bus", 1)[1])
        local instance = spawn.board.player[1]
        eq(spawn.slot, 1)
        eq(instance.level, 1)
        eq(instance.perk, "chili")
        stats(instance, 5 * level, 3 * level)
        local splash = events(result, "damage", "back", 2)
        eq(#splash, 1)
        eq(splash[1].amount, 5)
        eq(splash[1].source_uid, instance.uid)
    end)

    test("Hippo grows on its first three surviving knockouts" .. suffix, function()
        local enemies = {}
        for i = 1, 4 do enemies[i] = pet("enemy", 1, 1, 1) end
        local result = resolve({pet("hippo", level)}, enemies)
        eq(#events(result, "knock_out", "hippo"), 4)
        local buffs = events(result, "buff", "hippo")
        eq(#buffs, 3)
        for i, buff in ipairs(buffs) do
            stats(buff.board.player[1], 4 + 3 * level * i, 6 + (3 * level - 1) * i)
        end
        local draw = resolve({pet("hippo", level)}, {pet("enemy", 1, 6, 4)})
        eq(draw.outcome, "draw")
        eq(#events(draw, "buff", "hippo"), 0)
    end)

    test("Parrot locks in its front friend's skill and fights at its own level" .. suffix, function()
        local store = shop.new(17, catalog)
        local source = assert(store:summon_shop("skunk", nil, {perk = "melon"}))
        local parrot = assert(store:summon_shop("parrot", nil, {level = level}))
        local locked = assert(store:finish_turn())
        eq(locked[2].copied_id, "skunk")
        eq(locked[2].perk, nil)
        local result = resolve(locked, {pet("front", 1, 2, 50), pet("back", 1, 2, 49)})
        local opening = events(result, "buff", nil, 0)
        eq(#opening, 2)
        eq(events(result, "skill", "parrot", 0)[1].level, level)
        eq(events(result, "skill", "parrot", 0)[1].uid, parrot.uid)
        eq(opening[1].board.enemy[1].health, 50 - (50 * 33 * level // 100))
        eq(opening[2].board.enemy[2].health, 33)
        eq(opening[2].uid, opening[2].board.enemy[2].uid)
        eq(source.perk, "melon")
        assert(store:advance_round())
        eq(store.team[2].copied_id, nil)
    end)

    test("Penguin chooses two distinct eligible friends when the next round starts" .. suffix, function()
        local store = shop.new(17, catalog)
        assert(store:summon_shop("penguin", nil, {level = level}))
        for _, friend_level in ipairs({1, 2, 3, 2}) do
            assert(store:summon_shop("fish", nil, {level = friend_level}))
        end
        local locked = assert(store:finish_turn())
        for slot = 2, 5 do stats(locked[slot], 2, 3) end
        assert(store:advance_round())
        stats(store.team[1], 2, 3)
        stats(store.team[2], 2, 3)
        local grown = 0
        for slot = 3, 5 do
            local unit = store.team[slot]
            if unit.attack > 2 then
                stats(unit, 2 + level, 3 + level)
                grown = grown + 1
            else
                stats(unit, 2, 3)
            end
        end
        eq(grown, 2)
    end)

    test("Skunk directly cuts the highest current HP and leaves Melon intact" .. suffix, function()
        local result = resolve({pet("skunk", level)}, {
            {id = "front", attack = 1, health = 3, max_health = 50},
            pet("blowfish", 1, 1, 12, "melon"),
        })
        local reduced = events(result, "buff", "blowfish", 0)
        eq(#reduced, 1)
        local target = reduced[1].board.enemy[2]
        local hp = 12 - (12 * 33 * level // 100)
        eq(target.health, hp)
        eq(reduced[1].health_delta, hp - 12)
        eq(target.max_health, 12)
        eq(target.perk, "melon")
        eq(reduced[1].board.enemy[1].health, 3)
        eq(#events(result, "damage", nil, 0), 0)
        eq(#events(result, "skill", "blowfish", 0), 0)
    end)

    test("Squirrel discounts both current offers and stacks on frozen food" .. suffix, function()
        local store = shop.new(17, catalog)
        advance(store)
        advance(store)
        assert(store:summon_shop("squirrel", nil, {level = level}))
        assert(store:freeze("food", 1, true))
        advance(store)
        eq(store.foods[1].cost, 3 - level)
        eq(store.foods[2].cost, 3 - level)
        advance(store)
        eq(store.foods[1].base_cost, 3)
        eq(store:snapshot().foods[1].cost, math.max(0, 3 - 2 * level))
        eq(store.foods[2].cost, 3 - level)
        advance(store)
        local gold = store.gold
        eq(store.foods[1].cost, 0)
        assert(store:feed(1, 1))
        eq(store.gold, gold)
        stats(store.team[1], 4, 6)
    end)

    test("Turtle equips the nearest surviving friends behind its faint anchor" .. suffix, function()
        local team = {pet("front", 1, 1, 40, "coconut"), pet("turtle", level)}
        for i = 1, 3 do team[i + 2] = pet("back" .. i, 1, 1, 10, "garlic") end
        local result = resolve(team, {pet("enemy", 1, 10, 40, "chili")})
        local equipped = events(result, "perk", nil, 1)
        local n = 0
        for _, event in ipairs(equipped) do
            if event.perk == "melon" then
                n = n + 1
                eq(event.id, "back" .. n)
            end
        end
        eq(n, level)
    end)

    test("Whale faints its swallowed Deer and releases a fresh base-stat Deer" .. suffix, function()
        local deer = pet("deer", 4 - level, 12, 17, "garlic")
        deer.triggers_used = 2
        local result = resolve({deer, pet("whale", level)}, {pet("enemy", 1, 10, 50)})
        local swallow = assert(events(result, "swallow", nil, 0)[1])
        eq(swallow.release_level, level)
        local swallowed = assert(events(result, "faint", "deer", 0)[1])
        eq(swallow.target_uid, swallowed.uid)
        assert(swallow.seq < swallowed.seq)
        eq(#events(result, "damage", nil, 0), 0)
        local opening_bus = assert(events(result, "summon", "bus", 0)[1])
        stats(opening_bus.board.player[1], 5 * deer.level, 3 * deer.level)
        eq(opening_bus.source_uid, swallowed.uid)
        local released = assert(events(result, "summon", "deer", 2)[1])
        local fresh = released.board.player[1]
        eq(released.slot, 1)
        eq(fresh.level, level)
        eq(fresh.perk, nil)
        eq(fresh.triggers_used, 0)
        assert(fresh.uid ~= swallowed.uid)
        stats(fresh, 2, 2)
        eq(#events(result, "summon", "deer"), 1)
    end)
end

test("Bison's first eligible caster wins the shared limit each round", function()
    local store = shop.new(17, catalog)
    assert(store:summon_shop("bison", nil, {attack = 8}))
    assert(store:summon_shop("bison", nil, {level = 3, attack = 7}))
    assert(store:summon_shop("fish", nil, {level = 3}))
    for round = 1, 2 do
        local locked = assert(store:finish_turn())
        stats(locked[1], 8 + 2 * round, 4 + 2 * round)
        stats(locked[2], 7, 4)
        assert(store:advance_round())
    end
end)

test("Parrot clears noncombat copies and cannot chain a fresh copy through another Parrot", function()
    local store = shop.new(17, catalog)
    assert(store:summon_shop("skunk"))
    assert(store:summon_shop("parrot", nil, {attack = 8}))
    assert(store:summon_shop("parrot", nil, {attack = 2}))
    local locked = assert(store:finish_turn())
    eq(locked[2].copied_id, "skunk")
    eq(locked[3].copied_id, nil)
    assert(store:advance_round())
    assert(store:summon_shop("bison", 2))
    store.team[3].copied_id = "skunk"
    locked = assert(store:finish_turn())
    eq(locked[3].copied_id, nil)
    eq(locked[4].copied_id, "skunk")
end)

test("Sleeping Pill applies Turtle's Melon and Deer summons a permanent Chili Bus", function()
    local store = shop.new(17, catalog)
    assert(store:summon_shop("turtle", nil, {level = 2}))
    assert(store:summon_shop("deer", nil, {level = 2}))
    assert(store:summon_shop("fish"))
    assert(store:add_food_offer("sleeping_pill"))
    assert(store:feed(2, 1))
    eq(store.team[1], nil)
    eq(store.team[2].perk, "melon")
    eq(store.team[3].perk, "melon")
    assert(store:add_food_offer("sleeping_pill"))
    assert(store:feed(2, 2))
    local spawned = store.team[2]
    eq(spawned.id, "bus")
    eq(spawned.level, 1)
    eq(spawned.perk, "chili")
    stats(spawned, 10, 6)
end)

test("Tiger repeats Whale's swallow and both records release in order exactly once", function()
    local result = resolve({
        pet("deer", 3, 12, 17, "garlic"), pet("fish", 1, 1, 2),
        pet("whale", 1, 8, 7), pet("tiger", 2),
    }, {pet("enemy", 1, 9, 50)})
    local swallowed = events(result, "swallow", nil, 0)
    eq(#swallowed, 2)
    local opening_bus = assert(events(result, "summon", "bus", 0)[1])
    stats(opening_bus.board.player[1], 15, 9)
    local releases = events(result, "summon", nil, 2)
    eq(#releases, 2)
    eq(releases[1].id, "fish")
    eq(releases[2].id, "deer")
    eq(releases[2].slot, 2)
    local team = releases[2].board.player
    eq(team[1].level, 1)
    stats(team[1], 2, 3)
    eq(team[2].level, 2)
    eq(team[2].perk, nil)
    stats(team[2], 2, 2)
end)

assert(#failures == 0, table.concat(failures, "\n"))
print(("Tier 4: %d tests passed"):format(checked))
