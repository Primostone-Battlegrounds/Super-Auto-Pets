-- A score read must not walk every board in a settled replay.
package.path = "src/?.lua;platform/?.lua;" .. package.path
local client = require("turtle_client_state")
local adapter = require("turtle_session_adapter")

local function exercise(mode)
    local c = client.new({seed = 7, friend_duel = false, solo_compendium = true})
    assert(c:start_mode(mode))
    for slot = 1, 3 do assert(c:buy_pet(slot)) end
    assert(c:submit_turn() and c.screen == "battle")
    local ses = c.session
    local battle = ses.run and ses.run.battle or ses.room.seats[ses.seat].battle
    local traversals = 0
    setmetatable(battle.events, {__pairs = function(events)
        traversals = traversals + 1
        return next, events, nil
    end})

    local frames, views = 120, 12
    collectgarbage("collect")
    collectgarbage("stop")
    local initial, start = collectgarbage("count"), os.clock()
    for _ = 1, frames do
        local frame = c:battle_frame_view_model()
        assert(frame.hud.lives == 5 and frame.hud.wins == 0 and frame.hud.round == 1)
    end
    local frame_ms, frame_kb = (os.clock() - start) * 1000, collectgarbage("count") - initial
    collectgarbage("restart")
    local frame_reads = traversals
    for _ = 1, views do
        local view = c:view_model()
        assert(view.hud.lives == 5 and view.hud.wins == 0)
        assert(view.exit_qualification.rounds == 1)
        if ses.room then assert(#view.standings == 8) end
    end
    local view_reads = traversals - frame_reads
    assert(c:skip_battle())
    local result = c.last_settlement
    local seat = ses.run or ses.room.seats[ses.seat]
    assert(result.lives == seat.lives and result.wins == seat.wins and result.round == 1)
    assert(result.lives_delta == seat.lives - 5 and result.wins_delta == seat.wins)
    print(string.format("SOLO_VIEWS %s %s events=%d frames=%d frame_ms=%.3f allocated_kb=%.1f frame_reads=%d views=%d view_reads=%d settlement_reads=%d",
        _VERSION, mode, #battle.events, frames, frame_ms, frame_kb, frame_reads, views, view_reads, traversals - frame_reads - view_reads))

    -- Public snapshots must still return a complete, defensive copy of the replay.
    local reads = traversals
    local snap = ses.run and ses.run:snapshot() or adapter.room_snapshot(ses)
    assert(#snap.battle.events == #battle.events and traversals > reads)
    snap.battle.events[1].type = "changed"
    assert(battle.events[1].type == "start")
    return reads
end

local arena, room = exercise("arena"), exercise("solo_room")
assert(arena == 0 and room == 0, "score reads copied battle events")
