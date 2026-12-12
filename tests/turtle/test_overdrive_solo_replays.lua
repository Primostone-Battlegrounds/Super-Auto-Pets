-- Verify that filtering retained replays leaves every seat's results, the
-- human's playable replay and all subsequent AI-only rounds unchanged.
package.path = "src/?.lua;platform/?.lua;" .. package.path
local adapter = require("turtle_session_adapter")
local catalog = require("autopets.turtle.catalog")
local mp = require("autopets.turtle.multiplayer")
local function same(a, b)
    if a == b then return end
    assert(type(a) == "table" and type(b) == "table", "mismatched state")
    for k, v in pairs(a) do same(v, b[k]) end
    for k in pairs(b) do assert(a[k] ~= nil) end
end

local function retained_events(room)
    local count, seen = 0, {}
    for _, seat in ipairs(room.seats) do
        local replay = seat.battle
        if replay and not seen[replay] then
            count = count + #replay.events
            seen[replay] = true
        end
    end
    return count
end

local seed, player = 7, "local"
local normal = mp.new_room(seed, {seats = 8, catalog = catalog})
assert(normal:join(player) and normal:start())
local local_room = adapter.create("solo_room", seed, player, catalog).room
local opening_all, opening_kept, unexpected = nil, nil, 0
repeat
    for _, room in ipairs({normal, local_room}) do
        if room.round == 1 then
            assert(room:request(player, {round = 1, sequence = 1, action = "shop",
                command = {action = "buy", offer = 1}}))
        end
        if room.phase == "preparation" then
            assert(room:request(player, {round = room.round, sequence = room.seats[1].sequence + 1, action = "ready"}))
        end
    end
    same(normal:snapshot(player), local_room:snapshot(player))
    if normal.round == 1 then
        opening_all, opening_kept = retained_events(normal), retained_events(local_room)
    end
    for seat = 2, 8 do
        if local_room.seats[seat].battle then unexpected = unexpected + 1 end
    end
    if normal.phase == "ended" then break end
    assert(normal:advance() and local_room:advance())
until false
print(string.format("SOLO_REPLAYS %s rounds=%d winner=%d opening_all=%d opening_kept=%d unwanted_seat_rounds=%d",
    _VERSION, local_room.round, local_room.winner, opening_all, opening_kept, unexpected))
assert(unexpected == 0 and opening_all > opening_kept and opening_kept > 0, "unrelated AI seats retained full replays")
