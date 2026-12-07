package.path = "src/?.lua;platform/?.lua;" .. package.path

local bot = require("autopets.turtle.bot")
local board = require("autopets.turtle.board")
local catalog = require("autopets.turtle.catalog")
local ghost = require("autopets.turtle.multiplayer")
local arena = require("autopets.turtle.run")
local shop = require("autopets.turtle.shop")
local bridge = require("turtle_online_bridge")
local juice = require("autopets.juice")
local replay = require("turtle_battle_controller")
local client = require("turtle_client_state")

local function pet(slot, uid)
    return {id = "fish", uid = uid or slot, slot = slot, level = 1, xp = 0,
        attack = slot + 1, health = 10 + slot, perk = "honey"}
end

local function same_layout(expected, actual)
    for slot = 1, 5 do
        local a, b = expected[slot], actual[slot]
        assert(not a == not b, ("different occupancy in slot %d"):format(slot))
        if a then
            assert(a ~= b and a.id == b.id and a.uid == b.uid and a.attack == b.attack
                and a.health == b.health and a.perk == b.perk and a.xp == b.xp,
                ("slot %d lost identity or attributes"):format(slot))
        end
    end
end

local codec = bridge.build_wire_codec(catalog)
for mask = 0, 31 do
    local team, ordered = {}, {}
    for slot = 1, 5 do
        if mask & (1 << (slot - 1)) ~= 0 then
            team[slot] = pet(slot)
            ordered[#ordered + 1] = team[slot]
        end
    end
    assert(board.count(team) == #ordered)
    local copy = shop.copy(team)
    same_layout(team, copy)
    board.compact(copy)
    assert(board.count(copy) == #ordered)
    for slot, original in ipairs(ordered) do
        assert(copy[slot].uid == original.uid and copy[slot].slot == slot,
            "compaction must preserve relative order and update physical positions")
    end
    for _, style in ipairs({"room", "duel"}) do
        local encoded = assert(bridge.encode_formation(team, style, codec))
        same_layout(team, assert(bridge.decode_formation(encoded, style, codec)))
    end
    if mask > 0 then
        local pool = ghost.new_ghost_pool(12, catalog)
        assert(pool:submit(1, team, {player_id = "sparse"}))
        local serialized = pool:serialize()
        local records = serialized.rounds[1][1]
        assert(#records.team == #ordered and #records.slots == #ordered)
        for i, original in ipairs(ordered) do assert(records.slots[i] == original.slot) end
        local restored = ghost.deserialize(serialized, catalog)
        same_layout(team, restored:match(1, 4))
        local opponent = assert(arena.new(17, catalog, nil, {ghosts = restored}):snapshot().opponent)
        same_layout(team, opponent)
        for slot = 1, 5 do
            if opponent[slot] then assert(opponent[slot].side == "enemy") end
        end
    end
end

do
    local legacy = {pet(1), pet(2)}
    local saved = {seed = 12, rounds = {{ {team = legacy, meta = {}} }}}
    same_layout(legacy, ghost.deserialize(saved, catalog):match(1, 4))
    local sparse = {pet(4), pet(5)}
    local encoded = assert(bridge.encode_formation(sparse, "duel", codec))
    same_layout({[4] = sparse[1], [5] = sparse[2]}, assert(bridge.decode_formation(encoded, "duel", codec)))
    assert(not bridge.encode_formation({[6] = pet(6)}, "duel", codec))
end

do
    local store = shop.new(42, catalog)
    store.gold = 0
    store.team[3], store.team[5] = pet(3), pet(5)
    local line = assert(bot.play_turn(store, "balanced"))
    assert(line[3].uid == 5 and line[5].uid == 3,
        "the bot must swap occupied slots without destroying gaps")
    assert(line[3].slot == 3 and line[5].slot == 5)
end

do
    local room = ghost.new_room(42, {seats = 8, catalog = catalog})
    local player = assert(room:join("human"))
    assert(room:start())
    assert(room:request("human", {round = 1, sequence = 1, action = "shop",
        command = {action = "buy", offer = 1, target = 5}}))
    local before = assert(room:snapshot("human")).shop.team
    assert(before[5] and board.count(before) == 1)
    assert(room:request("human", {round = 1, sequence = 2, action = "ready"}))
    local after = assert(room:snapshot("human"))
    same_layout(before, after.shop.team)
    local opening = assert(after.battle.events[1].board)
    local side = after.battle.left == player and "player" or "enemy"
    assert(#opening[side] == 1 and opening[side][1].slot == 5)
end

for _, mode in ipairs({"arena", "solo_room"}) do
    local c = client.new({seed = 31, friend_duel = false})
    assert(c:start_mode(mode))
    assert(c:buy_pet(1, 5))
    local before = c:view_model().shop
    assert(before.team_size == 1 and before.team_slots[1].empty and not before.team_slots[5].empty)
    assert(c:return_to_lobby() and c:continue_match())
    local resumed = c:view_model().shop
    assert(resumed.team_size == 1 and resumed.team_slots[1].empty)
    assert(resumed.team_slots[5].uid == before.team_slots[5].uid)
    assert(c:submit_turn())
    local opening = c:battle_frame_view_model().battle.board.player
    assert(#opening == 1 and opening[1].slot == 5 and opening[1].id == before.team_slots[5].id)
end

do
    local first, last, enemy = pet(4, 41), pet(5, 51), pet(5, 52)
    local moved_first, moved_last, moved_enemy = shop.copy(first), shop.copy(last), shop.copy(enemy)
    moved_first.slot, moved_last.slot, moved_enemy.slot = 1, 2, 1
    local events = {
        {seq = 1, type = "start", board = {player = {first, last}, enemy = {enemy}}},
        {seq = 2, type = "advance", board = {player = {moved_first, moved_last}, enemy = {moved_enemy}}},
    }
    local ctrl = replay.new()
    ctrl:load(events, {})
    local opening = ctrl:view_model().board
    assert(opening.player[1].slot == 4 and opening.player[2].slot == 5 and opening.enemy[1].slot == 5)
    local mirrored = replay.new()
    mirrored:load(events, {mirror = true})
    assert(mirrored:view_model().board.enemy[1].slot == 4)
    local shift = assert(ctrl.plan.beats[2])
    local pose = assert(juice.sample(ctrl.plan, shift.startMs).poses[41])
    assert(pose.dx == -300, "compaction must animate from the original physical slot")
    local moved = ctrl:final_board()
    assert(moved.player[1].uid == 41 and moved.player[1].slot == 1)
    assert(moved.player[2].uid == 51 and moved.player[2].slot == 2)
end

print("sparse board integration passed")
