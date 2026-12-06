package.path = "src/?.lua;src/?/init.lua;" .. package.path

local available, catalog = pcall(require, "autopets.turtle.catalog")
assert(available, "106-node catalog must be loadable: " .. tostring(catalog))
local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local run = require("autopets.turtle.run")

local function eq(actual, expected, label)
    assert(actual == expected, (label or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function pet(id, attack, health, level, perk)
    return {id = id, attack = attack, health = health, level = level, perk = perk}
end
local function stats(unit, attack, health)
    eq(unit.attack, attack, unit.id .. " attack")
    eq(unit.health, health, unit.id .. " health")
end
local function fight(player, enemy, seed)
    local result = engine.resolve(player, enemy, seed or 1, catalog)
    eq(result.status, "resolved")
    return result
end
local function events(result, kind, strike, id)
    local found = {}
    for _, e in ipairs(result.events) do
        if e.type == kind and (strike == nil or e.strike == strike) and (id == nil or e.id == id) then
            found[#found + 1] = e
        end
    end
    return found
end
local function offer(id, cost, frozen)
    return {id = id, cost = cost, base_cost = cost, frozen = frozen or false}
end
local function store_at(round)
    local store = shop.new(17)
    while store.round < round do
        assert(store:finish_turn())
        assert(store:advance_round())
    end
    return store
end
local function add(store, id, opts)
    return assert(store:summon_shop(id, nil, opts))
end
local function ids(units)
    local list = {}
    for i, unit in ipairs(units) do list[i] = unit.id end
    return table.concat(list, " ")
end
local function bytes(value)
    if type(value) == "string" then return string.format("%q", value) end
    if type(value) ~= "table" then return tostring(value) end
    local fields = {}
    for key, item in pairs(value) do fields[#fields + 1] = bytes(key) .. "=" .. bytes(item) end
    table.sort(fields)
    return "{" .. table.concat(fields, ",") .. "}"
end

local cases = {}
function cases.catalog()
    local pet_ids = {
        "ant beaver cricket duck fish horse mosquito otter pig pigeon",
        "crab flamingo hedgehog kangaroo peacock rat snail spider swan worm",
        "badger camel dodo dog dolphin elephant giraffe ox rabbit sheep",
        "bison blowfish deer hippo parrot penguin skunk squirrel turtle whale",
        "armadillo cow crocodile monkey rhino rooster scorpion seal shark turkey",
        "boar cat dragon fly gorilla leopard mammoth snake tiger wolverine",
    }
    local function roster(list, index, expected)
        local seen, count = {}, 0
        for id in expected:gmatch("%S+") do seen[id], count = true, count + 1 end
        eq(#list, count)
        for _, def in ipairs(list) do
            assert(seen[def.id], "unexpected or duplicate ID " .. def.id)
            seen[def.id] = nil
            eq(index[def.id], def, def.id .. " lookup")
            assert(def.name and def.en_name, def.id .. " names")
            eq(#def.desc, 3, def.id .. " description count")
            for level = 1, 3 do
                local line = def.desc[level]
                assert(type(line) == "string" and line:find("%S"), def.id .. " blank description")
                for _, placeholder in ipairs({"todo", "tbd", "placeholder", "待补", "占位", "待实现", "???"}) do
                    assert(not line:lower():find(placeholder, 1, true), def.id .. " contains " .. placeholder)
                end
            end
        end
        for id, def in pairs(index) do eq(id, def.id) end
    end
    roster(catalog.pets, catalog.pet_by_id, table.concat(pet_ids, " ") .. " sloth")
    roster(catalog.tokens, catalog.token_by_id, "bee bus chick dirty_rat ram zombie_cricket zombie_fly")
    roster(catalog.foods, catalog.food_by_id, "apple honey cupcake meat_bone sleeping_pill cake garlic salad_bowl "
        .. "bread canned_food pear chili chocolate sushi melon mushroom pizza steak better_apple best_apple bread_crumbs "
        .. "chocolate_milk better_chocolate_milk best_chocolate_milk milk better_milk best_milk")
    roster(catalog.perks, catalog.perk_by_id, "honey meat_bone garlic cake bread chili melon mushroom steak peanut coconut")
    for tier, expected in ipairs(pet_ids) do
        eq(ids(catalog.pets_at_tier(tier)), expected)
        eq(ids(catalog.pets_for_tier(tier)), table.concat(pet_ids, " ", 1, tier))
        eq(catalog.tier_for_round(2 * tier - 1), tier)
        eq(catalog.tier_for_round(2 * tier), tier)
        for _, food in ipairs(catalog.foods_for_tier(tier)) do assert(food.tier <= tier and not food.generated) end
    end
    eq(catalog.tier_for_round(100), 6)
    eq(#catalog.regular_pets, 60)
    eq(#catalog.regular_foods, 18)
    eq(#catalog.generated_foods, 9)
    eq(#catalog.foods_for_tier(6), 18)
    local counts = catalog.counts()
    eq(counts.regular_pets, 60)
    eq(counts.rare_pets, 1)
    eq(counts.tokens, 7)
    eq(counts.regular_foods, 18)
    eq(counts.generated_foods, 9)
    eq(counts.perks, 11)
    eq(counts.total, 106)
    eq(catalog.rules.MAX_STAT, 50)
    eq(shop.new(1).catalog, catalog)
end

function cases.G01()
    for seed = 1, 2 do
        for enemy_attack = 2, 3 do
            local a, b = {pet("mosquito", 2, 5)}, {pet("mosquito", enemy_attack, 5)}
            local result = fight(a, b, seed)
            local opening = events(result, "skill", 0)
            eq(#opening, 2)
            eq(opening[1].side, (enemy_attack == 3 or seed == 2) and "enemy" or "player")
            local board = events(result, "damage", 0)[2].board
            eq(board.player[1].health, 4)
            eq(board.enemy[1].health, 4)
            eq(bytes(fight(a, b, seed)), bytes(result))
        end
    end
end

function cases.G02()
    local a, b = {pet("sheep", 2, 2, 1, "honey")}, {pet("cricket", 3, 2, 1, "honey")}
    for i = 2, 5 do a[i], b[i] = pet("fish", 1, 10), pet("fish", 1, 10) end
    local result = fight(a, b)
    local faints, summons = events(result, "faint", 1), events(result, "summon", 1)
    eq(#faints, 2)
    eq(#summons, 2)
    assert(faints[2].seq < summons[1].seq)
    eq(summons[1].side, "enemy")
    eq(summons[1].slot, 1)
    eq(summons[1].id, "zombie_cricket")
    eq(summons[2].side, "player")
    eq(summons[2].slot, 1)
    eq(summons[2].id, "ram")
    local board = summons[2].board
    eq(#board.player, 5)
    eq(#board.enemy, 5)
    stats(board.player[1], 2, 2)
    stats(board.enemy[1], 1, 1)
end

function cases.G03()
    local result = fight({pet("badger", 7, 1), pet("fish", 1, 8), pet("fish", 1, 8)},
        {pet("pig", 8, 10), pet("fish", 1, 8)})
    local pig = events(result, "damage", 1, "pig")
    eq(pig[1].health, 3)
    eq(pig[2].amount, 3)
    eq(pig[2].health, 0)
    local fish = events(result, "damage", 1, "fish")
    eq(#fish, 1)
    eq(fish[1].amount, 3)
    eq(fish[1].side, "player")
    eq(#events(result, "faint", 1, "pig"), 1)
    local board = fish[1].board
    eq(board.player[1].health, 5)
    eq(board.player[2].health, 8)
    eq(board.enemy[2].health, 8)
end

function cases.G04()
    local result = fight({pet("hedgehog"), pet("blowfish")}, {pet("fish", 2, 12)})
    local hits = events(result, "damage", 1, "fish")
    eq(#hits, 3)
    eq(hits[1].health, 8)
    eq(hits[2].health, 6)
    eq(hits[3].health, 3)
    eq(hits[3].board.player[1].health, 4)
    eq(#events(result, "faint", nil, "hedgehog"), 1)
end

function cases.G05()
    local function volley(rear)
        table.insert(rear, 1, pet("elephant", nil, nil, 3))
        local result = fight(rear, {pet("fish", 1, 14)})
        eq(#events(result, "snipe", 1, "elephant"), 3)
        local hits = events(result, "damage", 1)
        local board = hits[#hits].board
        eq(board.player[1].health, 6)
        return result, board
    end
    local peacock = volley({pet("peacock")})
    local buffs = events(peacock, "buff", 1, "peacock")
    eq(#buffs, 3)
    stats(buffs[3].board.player[2], 11, 2)
    local camel = volley({pet("camel"), pet("blowfish")})
    local camel_buffs = events(camel, "buff", 1, "blowfish")
    eq(#camel_buffs, 2)
    stats(camel_buffs[2].board.player[3], 5, 10)
    eq(#events(camel, "faint", 1, "camel"), 1)
    local blowfish, board = volley({pet("blowfish")})
    local hits = events(blowfish, "damage", 1, "fish")
    eq(#hits, 4)
    for i = 2, 4 do eq(hits[i].amount, 3) end
    eq(board.enemy[1].health, 2)
    eq(board.player[2].health, 3)
end

function cases.G06()
    local result = fight({pet("deer", 12, 17, 3, "garlic"), pet("fish", 1, 2),
        pet("whale", 8, 7), pet("tiger", nil, nil, 2)}, {pet("pig", 9, 50)})
    local opening = result.events[1].board.player
    local swallowed = events(result, "swallow", 0, "whale")
    eq(#swallowed, 2)
    eq(swallowed[1].target_uid, opening[2].uid)
    eq(swallowed[2].target_uid, opening[1].uid)
    local bus = events(result, "summon", 0, "bus")[1]
    stats(bus.board.player[1], 15, 9)
    eq(bus.board.player[1].perk, "chili")
    eq(#events(result, "faint", 1, "bus"), 1)
    eq(#events(result, "faint", 2, "whale"), 1)
    local released = events(result, "summon", 2)
    eq(#released, 2)
    eq(ids(released), "fish deer")
    local fish, deer = table.unpack(released[2].board.player)
    stats(fish, 2, 3)
    stats(deer, 2, 2)
    eq(fish.level, 1)
    eq(deer.level, 2)
    eq(deer.perk, nil)
    assert(fish.uid ~= opening[2].uid and deer.uid ~= opening[1].uid)
end

function cases.G07()
    local store = store_at(11)
    add(store, "crocodile")
    local parrot = add(store, "parrot", {level = 2})
    add(store, "tiger", {level = 3})
    local team = assert(store:finish_turn())
    eq(team[2].copied_id, "crocodile")
    local result = fight(team, {pet("fish", 2, 30), pet("fish", 2, 40)})
    local shots, hits = events(result, "snipe", 0), events(result, "damage", 0)
    eq(#shots, 6)
    eq(shots[1].id, "crocodile")
    local rear_uid = result.events[1].board.enemy[2].uid
    for i = 1, 5 do eq(shots[i].target_uid, rear_uid) end
    for i = 2, 6 do eq(shots[i].uid, parrot.uid) end
    for _, hit in ipairs(hits) do eq(hit.amount, 8) end
    eq(hits[5].health, 0)
    eq(hits[6].health, 22)
    local echo = events(result, "skill", 0, "parrot")[2]
    assert(echo.copied and echo.level == 3 and echo.uid == parrot.uid)
end

function cases.G08()
    local result = fight({pet("rooster", 11, 5, 2), pet("turkey"), pet("fly"), pet("fish", 1, 9)},
        {pet("pig", 6, 30)})
    local chicks = events(result, "summon", 1)
    eq(ids(chicks), "chick chick")
    for _, chick in ipairs(chicks) do stats(chick, 5, 1) end
    local board = events(result, "buff", 1, "chick")[2].board
    eq(#board.player, 5)
    for i = 1, 2 do stats(board.player[i], 8, 2) end
    eq(board.player[4].triggers_used, 0)
    local zombie = events(result, "summon", 2)[1]
    eq(zombie.id, "zombie_fly")
    eq(zombie.slot, 1)
    stats(zombie, 4, 4)
    stats(events(result, "buff", 2, "zombie_fly")[1].board.player[1], 7, 5)
    eq(events(result, "damage", 3)[1].board.player[4].triggers_used, 1)
    eq(#events(result, "faint", 3, "zombie_fly"), 1)
    eq(#events(result, "summon", 3, "zombie_fly"), 0)
end

function cases.G09()
    local result = fight({pet("scorpion", nil, nil, 1, "mushroom")}, {pet("fish", 4, 30, 1, "melon")})
    local blocked = events(result, "damage", 1, "fish")[1]
    eq(blocked.absorbed, 1)
    eq(blocked.health, 30)
    eq(blocked.board.enemy[1].perk, nil)
    local reborn = events(result, "summon", 1, "scorpion")[1].board.player[1]
    stats(reborn, 1, 1)
    eq(reborn.level, 1)
    eq(reborn.perk, "peanut")
    assert(reborn.uid ~= result.events[1].board.player[1].uid)
    eq(#events(result, "faint", 2), 2)
    eq(result.outcome, "draw")
end

function cases.G10()
    for _, fixture in ipairs({{"ant", 1, "honey", "bee", 3, 4},
        {"ant", 1, "mushroom", "ant", 3, 4}, {"turtle", 2, "honey", "bee", 2, 3}}) do
        local id, level, perk, replacement, attack, health = table.unpack(fixture)
        local store = store_at(3)
        local original = add(store, id, {level = level, perk = perk, xp = id == "ant" and 1 or nil})
        local ox = add(store, "ox")
        store.foods[1] = offer("sleeping_pill", 1)
        assert(store:feed(1, 1))
        eq(store.gold, 9)
        eq(ox.perk, "melon")
        eq(ox.triggers_used, 1)
        stats(ox, attack, health)
        local fresh = store.team[1]
        eq(fresh.id, replacement)
        eq(fresh.level, 1)
        eq(fresh.perk, nil)
        stats(fresh, 1, 1)
        assert(fresh.uid ~= original.uid)
        if perk == "mushroom" then eq(fresh.xp, 1) end
        eq(#events(store, "damage"), 0)
        eq(#events(store, "sell"), 0)
    end
end

function cases.G11()
    local result = fight({pet("rhino")}, {pet("pig", 7, 1), pet("fish", 1, 8), pet("camel", 1, 5)})
    eq(#events(result, "faint", 1), 3)
    local shots = events(result, "snipe", 1, "rhino")
    eq(#shots, 2)
    assert(events(result, "faint", 1, "rhino")[1].seq < shots[1].seq)
    eq(events(result, "damage", 1, "fish")[1].amount, 8)
    eq(events(result, "damage", 1, "camel")[1].amount, 4)
    eq(#events(result, "buff", 1), 0)
    eq(result.remaining.enemy[1].health, 1)
    eq(result.outcome, "loss")
end

function cases.G12()
    for level = 1, 3 do
        local result = fight({pet("gorilla", 2, 30, level)}, {pet("pig", 2, 50)})
        for strike = 1, 2 * level + 1 do
            local hit = events(result, "damage", strike, "gorilla")[1]
            eq(hit.amount, strike % 2 == 1 and 2 or 0)
            local perks = events(result, "perk", strike, "gorilla")
            if strike == 2 * level + 1 then
                eq(#perks, 0)
                eq(hit.board.player[1].perk, nil)
                eq(hit.board.player[1].triggers_used, level)
                eq(hit.health, 30 - 2 * (level + 1))
            else
                eq(#perks, 1)
                eq(perks[1].perk, strike % 2 == 1 and "coconut" or nil)
            end
        end
    end
end

function cases.G13()
    for _, upgrade in ipairs({true, false}) do
        local store = store_at(9)
        store.foods = {offer("chocolate", 3), offer("pear", 3, true)}
        if upgrade then
            add(store, "cow", {xp = 1})
            assert(store:feed(1, 1))
            eq(store.team[1].level, 2)
            eq(#store.rewards, 1)
            eq(store.rewards[1].cost, 3)
            eq(catalog.pet_by_id[store.rewards[1].id].tier, 6)
        else
            store.pets[1] = offer("cow", 3)
            assert(store:buy(1, 1))
        end
        eq(store.gold, 7)
        local cow = store.team[1]
        eq(#store.foods, 2)
        for i = 1, 2 do
            local milk = store.foods[i]
            eq(milk.id, upgrade and "better_chocolate_milk" or "milk")
            eq(milk.cost, 0)
            eq(milk.frozen, false)
            local attack, health = cow.attack, cow.health
            assert(store:feed(i, 1))
            stats(cow, attack + (upgrade and 2 or 1), health + (upgrade and 0 or 2))
            eq(store.gold, 7)
        end
        if upgrade then
            assert(store:buy(1, 2, true))
            eq(store.gold, 4)
        end
    end
end

function cases.G14()
    local store = store_at(8)
    local apple, honey = offer("apple", 3, true), offer("honey", 3, true)
    store.foods = {apple, honey}
    add(store, "squirrel", {level = 2, attack = 5, health = 5})
    add(store, "worm", {level = 2})
    add(store, "pigeon", {level = 3})
    assert(store:finish_turn())
    assert(store:advance_round())
    eq(store.round, 9)
    eq(apple.cost, 1)
    eq(honey.cost, 1)
    eq(store.foods[3].id, "better_apple")
    eq(store.foods[3].cost, 2)
    assert(store:sell(3))
    eq(store.gold, 13)
    eq(store.foods[1], apple)
    eq(store.foods[2], honey)
    assert(apple.frozen and honey.frozen)
    eq(#store.foods, 6)
    for i = 4, 6 do
        eq(store.foods[i].id, "bread_crumbs")
        eq(store.foods[i].cost, 0)
    end
end

function cases.G15()
    local result = fight({pet("rat", nil, nil, 2)},
        {pet("pig", 7, 10), pet("horse"), pet("dog"), pet("turkey")})
    eq(#events(result, "faint", 1, "rat"), 1)
    local summons = events(result, "summon", 1)
    eq(#summons, 1)
    eq(summons[1].id, "dirty_rat")
    local board = summons[1].board.enemy
    eq(ids(board), "dirty_rat pig horse dog turkey")
    stats(board[1], 1, 1)
    stats(board[2], 7, 7)
    stats(board[4], 3, 2)
    eq(#events(result, "buff", 1), 0)
    eq(result.outcome, "loss")
end

function cases.intrinsic_and_mushroom()
    local result = fight({pet("scorpion"), pet("bus")}, {pet("fish", 1, 10)})
    eq(result.events[1].board.player[1].perk, "peanut")
    eq(result.events[1].board.player[2].perk, "chili")
    local unit = pet("hippo", 4, 6, 2, "mushroom")
    unit.xp = 4
    result = fight({unit, pet("turkey")},
        {pet("fish", 1, 1), pet("fish", 1, 1), pet("fish", 1, 1), pet("pig", 50, 1), pet("fish", 1, 1)})
    local fresh = events(result, "summon", 4, "hippo")[1].board.player[1]
    eq(fresh.level, 2)
    eq(fresh.xp, 4)
    eq(fresh.perk, nil)
    eq(fresh.triggers_used, 3)
    eq(#events(result, "knock_out", 5, "hippo"), 1)
    eq(#events(result, "buff", 5, "hippo"), 0)
end

function cases.dolphin_flush()
    local result = fight({pet("dolphin", nil, nil, 3)},
        {pet("fish", 1, 2, 1, "mushroom"), pet("fish", 1, 10)})
    local shots, reborn = events(result, "snipe", 0), events(result, "summon", 0)[1]
    eq(#shots, 3)
    assert(shots[1].seq < reborn.seq and reborn.seq < shots[2].seq)
    eq(shots[2].target_uid, reborn.uid)
    eq(events(result, "damage", 0)[3].health, 6)
end

function cases.wolverine()
    local result = fight({pet("fish", 1, 2, 1, "melon"), pet("fish", 1, 6), pet("wolverine"),
        pet("tiger", nil, nil, 2)}, {pet("pig", 2, 50), pet("fish", 2, 10, 1, "melon")})
    local effects = events(result, "buff", 5)
    eq(#effects, 4)
    eq(effects[1].health_delta, -3)
    eq(effects[3].health_delta, -6)
    eq(effects[4].board.enemy[2].health, 1)
    eq(effects[4].board.enemy[2].perk, "melon")
    eq(#events(result, "buff", 4), 0)
    eq(#events(result, "skill", 4, "wolverine"), 0)
    eq(#events(result, "skill", 5, "wolverine"), 2)
end

function cases.snail()
    local arena = run.new(9, nil, nil, {ghosts = {
        [1] = {{pet("fish", 50, 50)}}, [2] = {{pet("fish", 50, 50)}},
    }})
    local ally = add(arena.shop, "fish")
    add(arena.shop, "snail", {level = 2})
    assert(arena:submit())
    eq(ally.attack, 2)
    eq(arena.battle.outcome, "loss")
    assert(arena:settle())
    eq(arena.shop.last_outcome, "loss")
    assert(arena:advance())
    assert(arena:submit())
    eq(ally.attack, 4)
end

function cases.cake()
    local store = store_at(5)
    local target = add(store, "pig")
    store.foods[1] = offer("cake", 3)
    assert(store:feed(1, 1))
    for _ = 1, 2 do
        local locked = assert(store:finish_turn())
        eq(locked[1].perk, "cake")
        local result = fight(locked, {pet("fish", 1, 1)})
        eq(events(result, "attack", 1, "pig")[1].attack, target.attack)
        eq(#events(result, "perk", 0, "pig"), 0)
        assert(store:advance_round())
    end
    add(store, "pig", {cake_bonus = 7})
    assert(store:merge(2, 1))
    store.foods[1] = offer("honey", 3)
    assert(store:feed(1, 1))
    eq(target.perk, "honey")
    assert(store:sell(1))
    eq(store.gold, 11)
end

local longest = 0
function cases.determinism()
    local function replay()
        local arena = run.new(731)
        assert(arena:shop_action("buy", 1))
        assert(arena:submit())
        assert(arena:settle())
        local frames = {arena:snapshot()}
        for tier = 1, 6 do
            local pool, left, right = catalog.pets_at_tier(tier), {}, {}
            for slot = 1, 5 do
                left[slot], right[slot] = pet(pool[slot].id, nil, nil, 3), pet(pool[slot + 5].id, nil, nil, 3)
            end
            local start = os.clock()
            frames[#frames + 1] = engine.resolve(left, right, 731, catalog)
            local elapsed = (os.clock() - start) * 1000
            longest = math.max(longest, elapsed)
            assert(elapsed < 50, ("Tier %d battle took %.2f ms"):format(tier, elapsed))
        end
        return bytes(frames)
    end
    local expected = replay()
    for _ = 2, 10 do eq(replay() == expected, true, "full-pool replay bytes") end
end

local names = {}
for name in pairs(cases) do names[#names + 1] = name end
table.sort(names)
local passed, failures = 0, {}
for _, name in ipairs(names) do
    local ok, reason = pcall(cases[name])
    if ok then passed = passed + 1 else failures[#failures + 1] = name .. " - " .. tostring(reason) end
end
assert(#failures == 0, table.concat(failures, "\n"))
print(("Turtle matrix: %d/%d passed, 106 nodes, G01-G15, 10/10 byte-identical replays, max %.2f ms/battle")
    :format(passed, #names, longest))
