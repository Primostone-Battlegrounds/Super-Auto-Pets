package.path = "src/?.lua;platform/?.lua;" .. package.path
local client = require("turtle_client_state")
local c = client.new({seed = 7, friend_duel = false})
assert(c:start_mode("solo_room") and c:buy_pet(1))

local function reject()
    local ses, result = c.session, c.last_settlement
    local phase, round, eliminated = ses.room.phase, ses.room.round, ses.eliminated_round
    local ok, reason = c:fast_forward_room()
    assert(not ok and reason == "wrong_phase", "unexpected fast forward at " .. c.screen)
    assert(ses.room.phase == phase and ses.room.round == round and ses.eliminated_round == eliminated)
    assert(c.last_settlement == result, "a rejected action replaced the player's result")
end

for i = 1, 5 do
    reject() -- shop
    assert(c:submit_turn() and c.screen == "battle")
    reject() -- includes an elimination already resolved but not presented
    assert(c:skip_battle())
    if i < 5 then
        reject() -- still alive
        assert(c:next_round())
    end
end
assert(c.last_settlement.can_fast_forward and c.last_settlement.ended)
assert(c:replay_battle())
reject()
assert(c:skip_battle() and c:fast_forward_room())
assert(c.last_settlement.room_ended and c.last_settlement.round == 5)
assert(c:exit_qualification().rounds == 5 and c.completed_battles == 5)
reject() -- stale click after the room ended
print("SOLO_FAST_FORWARD_OK " .. _VERSION)
