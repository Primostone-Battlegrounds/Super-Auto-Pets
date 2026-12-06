package.path = "src/?.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local engine = require("autopets.turtle.engine")
local juice = require("autopets.juice")
local multiplayer = require("autopets.turtle.multiplayer")
local run = require("autopets.turtle.run")

local failures, checked = {}, 0
local function test(name, fn)
    checked = checked + 1
    local ok, err = pcall(fn)
    if not ok then failures[#failures + 1] = ("%s - %s"):format(name, err) end
end

local function eq(actual, expected)
    assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function same(actual, expected)
    if type(expected) ~= "table" then return eq(actual, expected) end
    assert(type(actual) == "table")
    for key, value in pairs(expected) do same(actual[key], value) end
    for key in pairs(actual) do assert(expected[key] ~= nil, tostring(key)) end
end

local function pet(id, attack, health, perk, level)
    return {id = id, attack = attack, health = health, perk = perk, level = level}
end

local function fight(player, enemy, seed)
    return engine.resolve(player, enemy, seed or 1, catalog)
end

local function events(result, kind, id, strike)
    local found = {}
    for _, event in ipairs(result.events) do
        if event.type == kind and (not id or event.id == id) and (not strike or strike == event.strike) then
            found[#found + 1] = event
        end
    end
    return found
end

test("front Badger cannot hit the Cricket summoned in place of its locked target", function()
    local result = fight({pet("badger", 2, 1), pet("hedgehog", 8, 1)}, {pet("cricket", 4, 4, "chili")})
    eq(result.outcome, "loss")
    eq(#result.remaining.enemy, 1)
    eq(result.remaining.enemy[1].id, "zombie_cricket")
    eq(result.remaining.enemy[1].uid, 4)
    eq(result.remaining.enemy[1].health, 1)
    eq(#events(result, "skill", "badger", 1), 1)
    eq(#events(result, "damage", "zombie_cricket", 1), 0)
end)

test("Peanut reports all HP removed by the attack", function()
    local result = fight({pet("scorpion", 1, 3)}, {pet("fish", 1, 20)})
    local hit = assert(events(result, "damage", "fish", 1)[1])
    eq(hit.kind, "attack")
    eq(hit.raw, 1)
    eq(hit.blocked, 0)
    eq(hit.amount, 20)
    eq(hit.health, 0)
    local ability = fight({pet("mosquito", 1, 1, "peanut")}, {pet("fish", 1, 20)})
    local snipe = assert(events(ability, "damage", "fish", 0)[1])
    eq(snipe.kind, "ability")
    eq(snipe.amount, 1)
    eq(snipe.health, 19)
end)

test("Chili and the second enemy's Melon commit inside the same impact beat", function()
    local result = fight({pet("pig", 5, 10, "chili")}, {pet("fish", 1, 20), pet("fish", 1, 10, "melon")})
    local beat = juice.compile(result.events).beats[2]
    local attacks, hits, splash, melon = 0, 0
    for _, commit in ipairs(beat.commit) do
        local event = commit.event
        eq(event.strike, 1)
        if event.type == "attack" then attacks = attacks + 1 end
        if event.type == "damage" then
            hits = hits + 1
            if event.kind == "splash" then splash = commit end
        end
        if event.type == "perk" and event.previous_perk == "melon" then melon = commit end
    end
    eq(attacks, 2)
    eq(hits, 3)
    eq(assert(melon).event.uid, result.events[1].board.enemy[2].uid)
    eq(melon.event.perk, nil)
    eq(assert(splash).event.uid, melon.event.uid)
    eq(splash.event.blocked, 5)
    assert(melon.atMs <= splash.atMs)
end)

test("both reciprocal fish hits display their own HP loss", function()
    local result = fight({pet("fish", 3, 10)}, {pet("fish", 2, 10)})
    local plan = juice.compile(result.events)
    local player_hit = assert(events(result, "damage", "fish", 1)[2])
    eq(player_hit.amount, 2)
    eq(player_hit.health, 8)
    local popups = juice.sample(plan, plan.beats[2].startMs + 180).popups
    eq(#popups, 2)
    local expected = {[player_hit.uid] = "−2", [result.events[1].board.enemy[1].uid] = "−3"}
    for _, popup in ipairs(popups) do
        eq(popup.text, expected[popup.uid])
        expected[popup.uid] = nil
    end
    eq(next(expected), nil)
end)

test("Elephant and collision deaths share one faint batch", function()
    local result = fight({pet("elephant", nil, nil, nil, 2), pet("ant", nil, nil, nil, 2)},
        {pet("hedgehog", nil, nil, nil, 2)})
    eq(result.outcome, "draw")
    local first, second = table.unpack(events(result, "skill", nil, 1))
    eq(first.id, "elephant")
    eq(second.id, "hedgehog")
    local elephant_hit = assert(events(result, "damage", "elephant", 1)[2])
    eq(elephant_hit.source_id, "hedgehog")
    eq(elephant_hit.raw, 4)
    eq(elephant_hit.amount, 3)
    eq(elephant_hit.health, 0)
    eq(#events(result, "buff", "elephant", 1), 0)
end)

test("Snake and collision deaths share one faint batch", function()
    local result = fight({pet("fish", 1, 5), pet("snake", 1, 1)},
        {pet("hedgehog", 4, 1), pet("ant", 2, 1), pet("fish", 1, 2)}, 1)
    local faint_skills = {}
    for _, event in ipairs(events(result, "skill", nil, 1)) do
        if event.id == "hedgehog" or event.id == "ant" then
            faint_skills[#faint_skills + 1] = event.id
        end
    end
    same(faint_skills, {"hedgehog", "ant"})
    local enemy_fish = result.events[1].board.enemy[3]
    local fainted = {}
    for _, event in ipairs(events(result, "faint", "fish", 1)) do
        fainted[event.uid] = true
    end
    eq(fainted[enemy_fish.uid], true)
    eq(result.outcome, "draw")
    eq(#result.remaining.player, 0)
    eq(#result.remaining.enemy, 0)
end)

test("Flamingo skips its dead target without picking the original fifth slot", function()
    local result = fight({pet("hedgehog", nil, nil, nil, 2), pet("flamingo"),
        pet("fish", 2, 3), pet("fish", 2, 8), pet("fish", 2, 8)}, {pet("leopard", 10, 10, nil, 2)}, 12)
    eq(result.outcome, "loss")
    eq(#result.remaining.enemy, 1)
    eq(result.remaining.enemy[1].id, "leopard")
    eq(result.remaining.enemy[1].health, 1)
    local buffs = events(result, "buff", "fish", 0)
    eq(#buffs, 1)
    eq(buffs[1].uid, result.events[1].board.player[4].uid)
end)

local function start_room(opts)
    local room = multiplayer.new_room(65, opts)
    local first, second = assert(room:join("first")), assert(room:join("second"))
    assert(room:start())
    return room, first, second
end

local function request(room, player, action, command)
    local view = assert(room:snapshot(player))
    return room:request(player, {action = action, command = command, round = view.round, sequence = view.next_sequence})
end

local function buy(room, player)
    assert(request(room, player, "shop", {action = "buy", offer = 1}))
end

test("reconnect preserves private store and sequence before the deadline", function()
    local room, _, second = start_room()
    buy(room, "second")
    assert(request(room, "second", "shop", {action = "freeze", kind = "pet", offer = 2, frozen = true}))
    local before = room:snapshot("second")
    assert(room:disconnect(second, 10))
    assert(room:disconnect(second, 15))
    local public = room:public_state()
    eq(public.seats[second].disconnected, true)
    eq(public.seats[second].reconnect_deadline, 40)
    eq(public.shop, nil)
    local ok, reason = request(room, "second", "shop", {action = "reroll"})
    eq(ok, nil)
    eq(reason, "disconnected")
    assert(room:tick(39))
    local restored = assert(room:reconnect(second, 39))
    eq(restored.seats[second].disconnected, false)
    eq(restored.seats[second].reconnect_deadline, nil)
    same(restored.shop, before.shop)
    eq(restored.next_sequence, before.next_sequence)
    assert(request(room, "second", "shop", {action = "reroll"}))
end)

test("expired recovery lets a bot play legally and resolve a ready peer's round", function()
    for _, capacity in ipairs({2, 8}) do
        local room, _, second = start_room({seats = capacity, grace_seconds = 5})
        buy(room, "first")
        assert(request(room, "first", "ready"))
        assert(room:disconnect(second, 100))
        assert(room:advance_clock(104))
        eq(room:public_state().phase, "preparation")
        eq(room:public_state().seats[second].ready, false)
        eq(room:reconnect(second, 105), nil)
        assert(room:advance_clock(105))
        local public = room:public_state()
        eq(public.phase, "settlement")
        eq(public.seats[second].ready, true)
        eq(public.seats[second].kind, "bot")
        eq(public.seats[second].reconnect_deadline, nil)
        local shop = room:snapshot("second").shop
        assert(#shop.team > 0 and shop.gold >= 0)
        eq(room:reconnect(second, 106), nil)
        assert(room:tick(106))
        same(room:public_state(), public)
        assert(room:advance())
        eq(room:public_state().seats[second].ready, true)
    end
end)

test("forfeit policy drops the disconnected seat at its deadline", function()
    local room, first, second = start_room({on_timeout = "forfeit", grace_seconds = 2})
    assert(room:disconnect(second, 11))
    assert(room:tick(12))
    eq(room:public_state().phase, "preparation")
    assert(room:tick(13))
    local public = room:public_state()
    eq(public.phase, "ended")
    eq(public.winner, first)
    eq(public.seats[second].elimination_reason, "forfeit")
    eq(public.seats[second].reconnect_deadline, nil)
end)

test("practice run accepts a Ghost pool and raw round buckets", function()
    local pool = multiplayer.new_ghost_pool(12, catalog)
    local ghost = {pet("fish", 37, 43, "cake")}
    assert(pool:submit(1, ghost))
    local first = run.new(1, catalog, engine, {ghosts = pool}):snapshot().opponent
    local second = run.new(1, catalog, engine, {ghosts = {{ghost}}}):snapshot().opponent
    same(first, second)
    eq(first[1].id, "fish")
    eq(first[1].attack, 37)
    eq(first[1].health, 43)
    eq(first[1].side, "enemy")
    eq(pool:match(1, 5)[1].side, nil)
end)

test("Ghost snapshots strip cake bookkeeping and keep battle stats", function()
    local pool = multiplayer.new_ghost_pool(13, catalog)
    local ghost = {pet("fish", 17, 20, "cake")}
    ghost[1].cake_bonus, ghost[1].temp_hp = 4, 2
    assert(pool:submit(1, ghost))
    eq(ghost[1].cake_bonus, 4)
    local snapshot = pool:serialize().rounds[1][1].team
    local matched = pool:match(1, 1)
    for _, team in ipairs({snapshot, matched}) do
        eq(team[1].cake_bonus, nil)
        eq(team[1].temp_hp, 2)
        eq(team[1].perk, "cake")
        eq(team[1].health, 20)
    end
end)

test("a capped Boar reports zero actual stat gains", function()
    local result = fight({pet("boar", 50, 50)}, {pet("fish", 1, 10)})
    local buff = assert(events(result, "buff", "boar", 1)[1])
    eq(buff.delta_attack, 0)
    eq(buff.delta_health, 0)
    eq(buff.attack, 50)
    eq(buff.health, 50)
end)

assert(#failures == 0, ("\n%d of %d review-2 cases failed\n%s"):format(#failures, checked, table.concat(failures, "\n")))
print(("review-2 regression suite passed (%d cases)"):format(checked))
