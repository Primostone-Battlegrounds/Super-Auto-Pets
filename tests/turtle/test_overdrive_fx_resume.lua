package.path = "./src/?.lua;./platform/?.lua;" .. package.path
local engine = require("autopets.turtle.engine")
local juice = require("autopets.juice")
local function collision(hp)
    local battle = engine.resolve({{uid = 1, id = "fish", attack = 3, health = hp}},
        {{uid = 2, id = "pig", attack = 3, health = hp}}, 17)
    return juice.compile(battle.events, nil, {pace = "comfortable"})
end

-- Flight anchors already treat a two-second update as a return from background.
-- Expired attacks must not recreate ghosts or overlap the settlement sound.
for speed = 1, 3 do
    local player = juice.player(collision(1))
    player.set_speed(speed)
    local f = player.update(2.5)
    assert(f.result and f.result.outcome == "draw")
    assert(not next(f.ghosts) and #f.impacts == 0 and #f.dusts == 0)
    assert(#player.due_sounds() == 1 and player.due_sounds()[1].result)
    player.update(.016)
    assert(#player.due_sounds() == 0)
end

-- A battle still in progress resumes on the current pose and plays the next hit.
local player = juice.player(collision(15))
player.update(.01)
assert(player.active_sound())
player.update(2)
assert(not player.active_sound() and #player.due_sounds() == 0)
local hit = player.update(.05)
assert(#hit.impacts == 1 and player.active_sound().soundKey == "impact")
print("battle background recovery passed")
