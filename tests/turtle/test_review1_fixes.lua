package.path = "src/?.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local arena = require("autopets.turtle.run")
local multiplayer = require("autopets.turtle.multiplayer")
local failures, checked = {}, 0

local function test(name, fn)
    local ok, err = pcall(fn)
    checked = checked + 1
    if ok then print("PASS " .. name)
    else failures[#failures + 1] = ("FAIL %s - %s"):format(name, err) end
end

local function eq(actual, expected)
    assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function pet(id, attack, health, perk, level)
    return {id = id, attack = attack, health = health, perk = perk, level = level}
end

local function resolve(player, enemy, data)
    return engine.resolve(player, enemy, 1, data or catalog)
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

test("P1.1 Chili defeats Kangaroo before its attack reaction", function()
    local result = resolve({pet("fish", 1, 1), pet("kangaroo", 1, 5)}, {pet("pig", 5, 20, "chili")})
    eq(#events(result, "skill", "kangaroo"), 0)
    eq(#events(result, "faint", "kangaroo", 1), 1)
end)

test("P1.1 surviving follower reacts to a fallen attacker after damage", function()
    local result = resolve({pet("fish", 1, 1), pet("kangaroo", 1, 6)}, {pet("pig", 5, 20, "chili")})
    local splash = assert(events(result, "damage", "kangaroo", 1)[1])
    local reaction = assert(events(result, "skill", "kangaroo", 1)[1])
    assert(splash.seq < reaction.seq, "Kangaroo reacted before the splash")
    eq(splash.health, 1)
end)

test("P1.1 a fallen locked front cancels that collision", function()
    local data = {ambusher = {trigger = "before_attack", fn = function(ctx, _, _, enemy) ctx:damage(enemy, 1) end}}
    local result = resolve({pet("ambusher", 2, 5)}, {pet("fish", 1, 1), pet("pig", 1, 5)}, data)
    eq(#events(result, "attack", nil, 1), 0)
    eq(#events(result, "attack", nil, 2), 2)
end)

test("P1.2 first fainted slot gets the first summon vacancy", function()
    local result = resolve({pet("cricket", 1, 1), pet("sheep", 8, 1),
        pet("fish"), pet("fish"), pet("fish")}, {pet("pig", 5, 20, "chili")})
    local summoned = events(result, "summon", nil, 1)
    eq(#summoned, 2)
    eq(summoned[1].id, "zombie_cricket")
    eq(summoned[1].slot, 1)
    eq(summoned[2].id, "ram")
    eq(summoned[2].slot, 2)
end)

test("P1.2 Badger crosses an empty front but cannot retarget its fallen rear neighbor", function()
    local result = resolve({pet("hedgehog", 9, 1), pet("badger", 7, 1),
        pet("cricket", 1, 2), pet("fish")}, {pet("pig", 5, 20, "chili")})
    local opening = result.events[1].board
    local badger, cricket, fish = opening.player[2], opening.player[3], opening.player[4]
    local pig = opening.enemy[1]
    local cricket_faint = assert(events(result, "faint", "cricket", 1)[1])
    local replacements = events(result, "summon", "zombie_cricket", 1)
    eq(#replacements, 1)
    local replacement = replacements[1]
    eq(cricket_faint.uid, cricket.uid)
    eq(replacement.slot, cricket.slot)
    assert(replacement.uid ~= cricket.uid and cricket_faint.seq < replacement.seq)
    local badger_hits = {}
    for _, damage in ipairs(events(result, "damage", nil, 1)) do
        if damage.source_uid == badger.uid then
            assert(damage.uid ~= cricket.uid and damage.uid ~= replacement.uid and damage.uid ~= fish.uid,
                "Badger retargeted a rear UID " .. damage.uid)
            badger_hits[#badger_hits + 1] = damage
        end
    end
    eq(#badger_hits, 1)
    eq(badger_hits[1].uid, pig.uid)
    eq(badger_hits[1].amount, 3)
    assert(replacement.seq < badger_hits[1].seq, "replacement appeared after Badger fired")
end)

test("P1.3 Parrot copies Tiger and provides its passive", function()
    local store = shop.new(1, catalog)
    assert(store:summon_shop("tiger"))
    assert(store:summon_shop("parrot"))
    local locked = assert(store:finish_turn())
    eq(locked[2].copied_id, "tiger")
    local result = resolve({pet("crocodile"), locked[2]}, {pet("fish", 1, 50)})
    local skills = events(result, "skill", "crocodile", 0)
    eq(#skills, 2)
    eq(skills[2].tiger_uid, locked[2].uid)
end)

test("P1.3 opening Tiger relationship is locked before Mosquito eliminates the gap", function()
    local result = resolve({pet("crocodile", 5, 4), pet("fish", 2, 1), pet("tiger")},
        {pet("mosquito", 10, 50, nil, 3)})
    eq(#events(result, "faint", "fish", 0), 1)
    eq(#events(result, "skill", "crocodile", 0), 1)
end)

test("P1.3 Tiger cannot repeat Whale's consumed release", function()
    local result = resolve({pet("fish"), pet("whale", 3, 1), pet("tiger")}, {pet("pig", 5, 30)})
    eq(#events(result, "summon", "fish", 1), 1)
    eq(#events(result, "skill", "whale", 1), 1)
end)

test("P1.3 Tiger cannot repeat Gorilla after its last charge", function()
    local result = resolve({pet("gorilla", 1, 10), pet("tiger")}, {pet("pig", 2, 20)})
    eq(#events(result, "skill", "gorilla"), 1)
end)

test("P1.4 Sleeping Pill places both Rams before the Mushroom revival", function()
    local store = shop.new(1, catalog)
    local sheep = assert(store:summon_shop("sheep", nil, {perk = "mushroom"}))
    store.foods[1] = {id = "sleeping_pill", cost = 1}
    assert(store:apply_action("feed", 1, 1))
    eq(#store.team, 3)
    eq(store.team[1].id, "ram")
    eq(store.team[2].id, "ram")
    local revived = store.team[3]
    eq(revived.id, "sheep")
    eq(revived.attack, 1)
    eq(revived.health, 1)
    assert(revived.uid ~= sheep.uid)
end)

test("P1.5 damage separates raw power, actual HP loss, and blocked damage", function()
    local result = resolve({pet("fish", 50, 1)}, {pet("fish", 1, 1, "melon")})
    local damage = events(result, "damage")[1]
    eq(damage.amount, 1)
    eq(damage.raw, 50)
    eq(damage.absorbed, 20)
    eq(damage.kind, "attack")
end)

test("P1.5 a Peanut skill hit deals ordinary ability damage", function()
    local result = resolve({pet("mosquito", 1, 1, "peanut")}, {pet("fish", 1, 20)})
    local damage = assert(events(result, "damage", "fish", 0)[1])
    eq(damage.health, 19)
    eq(damage.amount, 1)
    eq(damage.kind, "ability")
end)

test("P1.5 collision damage frames agree and attack and skill frames are present", function()
    local result = resolve({pet("mosquito", 2, 8)}, {pet("fish", 1, 15)})
    local damage = events(result, "damage", nil, 1)
    eq(#damage, 2)
    for _, hit in ipairs(damage) do
        eq(hit.board.player[1].health, 7)
        eq(hit.board.enemy[1].health, 12)
    end
    eq(events(result, "attack", "mosquito", 1)[1].board.player[1].health, 8)
    eq(events(result, "skill", "mosquito", 0)[1].board.enemy[1].health, 15)
end)

test("P1.6 each collision gets its own 256-trigger budget", function()
    local data = {fish = {trigger = "before_attack", fn = function(ctx, _, _, enemy) ctx:buff(enemy, 0, 1) end}}
    local result = resolve({pet("fish", 1, 50)}, {pet("fish", 1, 50)}, data)
    eq(result.status, "strike_limit")
    eq(result.strikes, 256)
    eq(result.triggers, 512)
end)

test("P1.7 default Arena losses consume one life in each round", function()
    local ghost = {pet("fish", 50, 50)}
    local run = arena.new(1, catalog, engine, {ghosts = {{ghost}, {ghost}, {ghost}}})
    assert(run.shop:summon_shop("fish"))
    eq(run.lives, 5)
    for round = 1, 3 do
        assert(run:submit())
        assert(run:settle())
        eq(run.lives, 5 - round)
        assert(run:advance())
    end
end)

test("P1.7 room carries win, loss and draw into the shop and enables Snail after loss", function()
    local room = multiplayer.new_room(1, {seats = 2, catalog = catalog})
    assert(room:join(1))
    assert(room:join(2))
    assert(room:start())
    local weak, strong = room.seats[1].store, room.seats[2].store
    assert(weak:summon_shop("fish"))
    assert(weak:summon_shop("snail"))
    assert(strong:summon_shop("fish", nil, {attack = 50, health = 50}))
    local function ready(round)
        for player = 1, 2 do assert(room:request(player, {action = "ready", round = round, sequence = 1})) end
        eq(room.phase, "settlement")
    end
    ready(1)
    assert(room:advance())
    eq(weak.last_outcome, "loss")
    eq(strong.last_outcome, "win")
    local attack = weak.team[1].attack
    ready(2)
    eq(weak.team[1].attack, attack + 1)
    assert(room:advance())
    weak.team, strong.team = {}, {}
    assert(weak:summon_shop("fish"))
    assert(strong:summon_shop("fish"))
    ready(3)
    assert(room:advance())
    eq(weak.last_outcome, "draw")
    eq(strong.last_outcome, "draw")
end)

test("P1.7 a room bye replaces any previous shop outcome", function()
    local room = multiplayer.new_room(1, {seats = 8, catalog = catalog})
    for player = 1, 8 do assert(room:join(player)) end
    assert(room:start())
    assert(room:leave(8))
    for player = 1, 7 do
        local store = room.seats[player].store
        assert(store:summon_shop("fish"))
        store.last_outcome = "loss"
        assert(room:request(player, {action = "ready", round = 1, sequence = 1}))
    end
    local bye
    for _, seat in ipairs(room.seats) do if seat.outcome == "bye" then bye = seat end end
    assert(bye, "expected a bye among seven active seats")
    assert(room:advance())
    eq(bye.store.last_outcome, "bye")
end)

for _, failure in ipairs(failures) do io.stderr:write(failure .. "\n") end
print(("Review 1 regression: %d/%d passed"):format(checked - #failures, checked))
if #failures > 0 then os.exit(1) end
