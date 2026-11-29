package.path = "src/?.lua;" .. package.path

local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local definitions = require("autopets.turtle.tiers.t5")
local tests, failures = 0, {}

local function eq(actual, expected, label)
    assert(actual == expected,
        ("%s expected %s, got %s"):format(label, tostring(expected), tostring(actual)))
end

local function test(name, fn)
    tests = tests + 1
    local ok, err = pcall(fn)
    if not ok then failures[#failures + 1] = name .. " - " .. tostring(err) end
end

local function unit(id, level, attack, health, perk)
    return {id = id, level = level, attack = attack, health = health, perk = perk}
end

local function catalog()
    local data = {
        pet_by_id = {
            fish = {id = "fish", tier = 1, attack = 4, health = 4},
            dummy = {id = "dummy", tier = 2, attack = 1, health = 1},
            reward = {id = "reward", tier = 6, attack = 1, health = 1},
        },
        token_by_id = {chick = {id = "chick", tier = 1, attack = 1, health = 1}},
        food_by_id = {
            chocolate = {id = "chocolate", experience = 1},
            pear = {id = "pear", attack = 2, health = 2},
            sleeping_pill = {id = "sleeping_pill", cost = 1},
        },
    }
    for _, def in ipairs(definitions) do data.pet_by_id[def.id] = def end
    for level, prefix in ipairs({"", "better_", "best_"}) do
        local milk, chocolate = prefix .. "milk", prefix .. "chocolate_milk"
        data.food_by_id[milk] = {id = milk, cost = 0, attack = level, health = 2 * level}
        data.food_by_id[chocolate] = {id = chocolate, cost = 0, attack = level}
    end
    function data.pets_for_tier(tier)
        return tier == 5 and {data.pet_by_id.cow} or {data.pet_by_id.fish}
    end
    function data.pets_at_tier(tier)
        return tier == 6 and {data.pet_by_id.reward} or {}
    end
    function data.foods_for_tier()
        return {data.food_by_id.pear}
    end
    return data
end

local function resolve(player, enemy)
    return engine.resolve(player, enemy, 17, catalog())
end

local function events(result, kind, id)
    local matches = {}
    for _, event in ipairs(result.events) do
        if event.type == kind and (not id or event.id == id) then
            matches[#matches + 1] = event
        end
    end
    return matches
end

local function store_at(round)
    local store = shop.new(17, catalog())
    for _ = 2, round do
        assert(store:finish_turn())
        assert(store:advance_round())
    end
    return store
end

local function stats(pet, attack, health)
    eq(pet.attack, attack, pet.id .. " attack")
    eq(pet.health, health, pet.id .. " health")
end

local function milk_shelf(store, id)
    eq(#store.foods, 2, "food shelf size")
    for _, offer in ipairs(store.foods) do
        eq(offer.id, id, "replacement food")
        eq(offer.cost, 0, "milk price")
        eq(offer.base_cost, 0, "milk base price")
        eq(offer.frozen, false, "milk freeze")
    end
end

test("Tier 5 registration", function()
    local expected = {
        armadillo = {4, 8}, cow = {4, 6}, crocodile = {8, 4}, monkey = {1, 2}, rhino = {6, 7},
        rooster = {6, 5}, scorpion = {1, 3}, seal = {3, 8}, shark = {2, 2}, turkey = {3, 4},
    }
    eq(#definitions, 10, "Tier 5 count")
    for _, def in ipairs(definitions) do
        local base = assert(expected[def.id], "unexpected or duplicate " .. def.id)
        eq(def.tier, 5, def.id .. " tier")
        stats(def, base[1], base[2])
        assert(def.name and def.en_name and #def.desc == 3, "incomplete registration for " .. def.id)
        expected[def.id] = nil
    end
end)

for level, prefix in ipairs({"", "better_", "best_"}) do
    local suffix = " Lv" .. level

    test("Armadillo buffs all four pets and caps current and max health" .. suffix, function()
        local result = resolve({unit("armadillo", level), unit("fish", 1, 2, 49)},
            {unit("dummy", 1, 3, 7), unit("fish", 1, 1, 48)})
        local buffs = events(result, "buff")
        eq(#buffs, 4, "Armadillo targets")
        local board = buffs[4].board
        stats(board.player[1], 4, 8 + 8 * level)
        stats(board.player[2], 2, 50)
        stats(board.enemy[1], 3, 7 + 8 * level)
        stats(board.enemy[2], 1, 50)
        eq(board.player[2].max_health, 50, "ally max health cap")
        eq(board.enemy[2].max_health, 50, "enemy max health cap")
    end)

    test("Cow purchases replace all shelves with two free milk offers" .. suffix, function()
        local store = store_at(9)
        assert(store:freeze("food", 1, true))
        assert(store:add_food_offer("pear"))
        if level == 1 then
            assert(store:buy(1))
        else
            assert(store:summon_shop("cow", 1, {level = level}))
            assert(store:combine(1, 1))
        end
        milk_shelf(store, prefix .. "milk")
        eq(store.gold, 7, "purchase price")
        local cow = store.team[1]
        local attack, health = cow.attack, cow.health
        assert(store:feed(1, 1))
        stats(cow, attack + level, health + 2 * level)
        eq(store.gold, 7, "milk feed price")
        eq(store.foods[2].id, prefix .. "milk", "remaining milk")
    end)

    test("Cow chocolate uses the resulting level and preserves the reward shelf" .. suffix, function()
        local store = store_at(9)
        local xp = ({0, 1, 4})[level]
        local cow = assert(store:summon_shop("cow", 1, {level = level == 3 and 2 or 1, xp = xp}))
        store.foods[1] = false
        assert(store:add_food_offer("chocolate"))
        assert(store:freeze("food", 2, true))
        assert(store:feed(1, 1))
        eq(cow.level, level, "Cow level after Chocolate")
        milk_shelf(store, prefix .. "chocolate_milk")
        eq(#store.rewards, level == 1 and 0 or 1, "reward count")
        if level > 1 then
            eq(store.rewards[1].id, "reward", "Tier 6 reward")
            eq(store.rewards[1].cost, 3, "reward price")
        end
        assert(store:feed(1, 1))
        stats(cow, 4 + level, 6)
        eq(store.gold, 7, "Chocolate plus free milk price")
    end)

    test("Crocodile snipes the current last enemy once per level" .. suffix, function()
        local result = resolve({unit("crocodile", level)},
            {unit("dummy", 1, 4, 30), unit("fish", 1, 1, 40), unit("fish", 1, 1, 8)})
        local board = result.events[1].board.enemy
        local snipes = events(result, "snipe", "crocodile")
        eq(#snipes, level, "snipe count")
        for shot, snipe in ipairs(snipes) do
            local target = board[shot == 1 and 3 or 2]
            eq(snipe.strike, 0, "opening shot")
            eq(snipe.target_uid, target.uid, "last enemy UID")
            local damage = result.events[snipe.seq + 1]
            eq(damage.type, "damage", "snipe followed by damage")
            eq(damage.uid, target.uid, "damage target UID")
            eq(damage.amount, 8, "damage per shot")
        end
    end)

    test("Monkey buffs only the front ally and can target itself" .. suffix, function()
        local store = store_at(1)
        assert(store:summon_shop("fish", 1))
        assert(store:summon_shop("monkey", 2, {level = level}))
        local team = assert(store:finish_turn())
        stats(team[1], 4 + 2 * level, 4 + 2 * level)
        stats(team[2], 1, 2)
        assert(store:advance_round())
        assert(store:move(2, 1))
        team = assert(store:finish_turn())
        stats(team[1], 1 + 2 * level, 2 + 2 * level)
        stats(team[2], 4 + 2 * level, 4 + 2 * level)
    end)

    test("Rhino chains through Tier 1 and other front targets" .. suffix, function()
        local result = resolve({unit("rhino", level)}, {
            unit("dummy", 1, 1, 6), unit("fish", 1, 1, 8 * level),
            unit("chick", 1, 1, 8 * level), unit("dummy", 1, 1, 4 * level),
        })
        local snipes = events(result, "snipe", "rhino")
        eq(#snipes, 3, "chain length")
        for index, snipe in ipairs(snipes) do
            local target = result.events[1].board.enemy[index + 1]
            local damage = result.events[snipe.seq + 1]
            eq(snipe.target_uid, target.uid, "current front enemy")
            eq(damage.amount, index <= 2 and 8 * level or 4 * level, "knock-out damage")
            eq(damage.health, 0, "remaining health")
        end
        eq(result.strikes, 1, "chain ends on first strike")
        eq(result.outcome, "win", "chain clears enemies")
    end)

    test("Rooster summons chicks in its slot and Turkey buffs each chick" .. suffix, function()
        local result = resolve({unit("rooster", level, 7), unit("turkey", level)},
            {unit("dummy", 1, 5, 30)})
        local chicks = events(result, "summon", "chick")
        local buffs = events(result, "buff", "chick")
        eq(#chicks, level, "chick count")
        eq(#buffs, level, "Turkey buff count")
        for _, chick in ipairs(chicks) do
            eq(chick.attack, 3, "rounded chick attack")
            eq(chick.health, 1, "unbuffed chick health")
            eq(chick.board.player[chick.slot].level, 1, "chick level")
        end
        local board = buffs[level].board.player
        for slot = 1, level do
            eq(board[slot].id, "chick", "chick occupies Rooster anchor")
            stats(board[slot], 3 + 3 * level, 1 + level)
        end
        eq(board[level + 1].id, "turkey", "Turkey stays behind chicks")
        stats(board[level + 1], 3, 4)
    end)

    test("Scorpion joins from the shop and defeats a high-health target" .. suffix, function()
        local store = store_at(9)
        store.pets[1] = {id = "scorpion", cost = 3}
        assert(store:buy(1, 1))
        local scorpion = store.team[1]
        eq(scorpion.perk, "peanut", "buy grants Peanut")
        store:add_xp(scorpion, ({0, 2, 5})[level])
        local team = assert(store:finish_turn())
        eq(team[1].level, level, "locked Scorpion level")
        local result = resolve(team, {unit("fish", 1, 1, 50)})
        local hit = assert(events(result, "damage", "fish")[1])
        eq(hit.raw, 1, "positive attack hit")
        eq(hit.amount, 50, "actual HP removed by Peanut")
        eq(hit.health, 0, "Peanut defeats target")
        eq(result.strikes, 1, "one-hit knockout")
    end)

    test("Melon blocks a positive Peanut attack until the next collision" .. suffix, function()
        local result = resolve({unit("scorpion", level, nil, nil, "peanut")}, {unit("fish", 1, 1, 50, "melon")})
        local hits = events(result, "damage", "fish")
        eq(#hits, 2, "attacks on the fish")
        eq(hits[1].board.player[1].perk, "peanut", "first attack carries Peanut")
        eq(hits[1].amount, 0, "blocked attack")
        eq(hits[1].health, 50, "health after block")
        eq(hits[1].board.enemy[1].perk, nil, "Melon consumed")
        eq(hits[2].raw, 1, "unblocked attack")
        eq(hits[2].amount, 50, "actual HP removed by Peanut")
        eq(hits[2].health, 0, "health after Peanut knockout")
    end)

    test("Scorpion Mushroom resurrection regains Peanut after Melon blocks" .. suffix, function()
        local result = resolve({unit("scorpion", level, nil, nil, "mushroom")},
            {unit("fish", 1, 4, 30, "melon")})
        local hits = events(result, "damage", "fish")
        eq(#hits, 2, "attacks on the fish")
        eq(hits[1].amount, 0, "Melon absorbs first hit")
        eq(hits[1].health, 30, "fish survives first hit")
        local reborn = assert(events(result, "summon", "scorpion")[1])
        assert(reborn.uid ~= result.events[1].board.player[1].uid, "Mushroom must issue a new UID")
        eq(reborn.board.player[1].level, level, "resurrected level")
        stats(reborn.board.player[1], 1, 1)
        eq(hits[2].board.player[1].perk, "peanut", "resurrected Peanut")
        eq(hits[2].health, 0, "second hit defeats fish")
        eq(result.outcome, "draw", "both pets faint")
    end)

    test("Seal buffs three distinct other friends on eating food" .. suffix, function()
        local store = store_at(1)
        local seal = assert(store:summon_shop("seal", 1, {level = level}))
        for slot = 2, 5 do assert(store:summon_shop("fish", slot)) end
        assert(store:feed(1, 1))
        stats(seal, 5, 10)
        local boosted = 0
        for slot = 2, 5 do
            local friend = store.team[slot]
            assert(friend.attack == 4 or friend.attack == 4 + level, "unexpected Seal buff")
            if friend.attack == 4 + level then boosted = boosted + 1 end
            eq(friend.health, 4, "Seal does not grant health")
        end
        eq(boosted, 3, "unique friends buffed")
    end)

    test("Shark grows once per fainting friend in battle and shop" .. suffix, function()
        local result = resolve({unit("dummy"), unit("dummy"), unit("shark", level)},
            {unit("fish", 1, 5, 30)})
        local buffs = events(result, "buff", "shark")
        eq(#buffs, 2, "friend faint buff count")
        stats(buffs[1].board.player[2], 2 + 2 * level, 2 + 2 * level)
        stats(buffs[2].board.player[1], 2 + 4 * level, 2 + 4 * level)
        local store = store_at(1)
        assert(store:summon_shop("fish", 1))
        local shark = assert(store:summon_shop("shark", 2, {level = level}))
        assert(store:add_food_offer("sleeping_pill"))
        assert(store:feed(2, 1))
        stats(shark, 2 + 2 * level, 2 + 2 * level)
    end)

    test("Sleeping Pill triggers Rooster and Turkey with real shop summons" .. suffix, function()
        local store = store_at(1)
        assert(store:summon_shop("rooster", 1, {level = level, attack = 1}))
        assert(store:summon_shop("turkey", 2, {level = level}))
        assert(store:add_food_offer("sleeping_pill"))
        assert(store:feed(2, 1))
        eq(#store.team, level + 1, "team size after summoning")
        for slot = 1, level do
            eq(store.team[slot].id, "chick", "shop summoned chick")
            stats(store.team[slot], 1 + 3 * level, 1 + level)
        end
    end)
end

test("A starting Scorpion defaults to Peanut", function()
    local result = resolve({unit("scorpion")}, {unit("fish", 1, 1, 50)})
    eq(result.events[1].board.player[1].perk, "peanut", "initial Peanut")
    eq(result.strikes, 1, "one-hit knockout")
end)

test("Crocodile resolves a Mushroom resurrection before the next shot", function()
    local result = resolve({unit("crocodile", 2)},
        {unit("dummy", 1, 4, 30), unit("fish", 1, 1, 8, "mushroom")})
    local snipes = events(result, "snipe", "crocodile")
    local respawn = assert(events(result, "summon", "fish")[1])
    eq(#snipes, 2, "shot count")
    assert(snipes[1].seq < respawn.seq and respawn.seq < snipes[2].seq, "reaction between shots")
    eq(snipes[2].target_uid, respawn.uid, "second shot hits respawn")
end)

test("Rhino chains when it also faints in the opening collision", function()
    local result = resolve({unit("rhino")}, {unit("dummy", 1, 7, 6), unit("fish", 1, 1, 8)})
    eq(#events(result, "snipe", "rhino"), 1, "fainted Rhino snipe")
    eq(result.outcome, "draw", "no survivors")
end)

test("Rooster and Turkey respect full-team summon capacity", function()
    local result = resolve({unit("rooster", 3), unit("turkey", 3), unit("fish"), unit("fish"), unit("fish")},
        {unit("dummy", 1, 5, 30)})
    eq(#events(result, "summon", "chick"), 1, "one freed slot")
    local buffs = events(result, "buff", "chick")
    eq(#buffs, 1, "failed summons do not trigger Turkey")
    stats(buffs[1].board.player[1], 12, 4)
end)

local summary = ("Turtle Tier 5: %d/%d tests passed"):format(tests - #failures, tests)
if #failures > 0 then error(summary .. "\n" .. table.concat(failures, "\n"), 0) end
print(summary)
