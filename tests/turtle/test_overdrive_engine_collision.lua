package.path = "src/?.lua;src/?/init.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local engine = require("autopets.turtle.engine")

-- Both Chili attacks retain their original back targets even when the first
-- hit is lethal. A blocked splash must not suppress the other attacker.
local result = engine.resolve({
    {id = "fish", attack = 6, health = 1, perk = "chili"},
    [5] = {id = "fish", health = 8, perk = "garlic"},
}, {
    {id = "fish", attack = 4, health = 2, perk = "chili"},
    [3] = {id = "fish", health = 8, perk = "melon"},
}, 31, catalog)
local hits = {}
for _, e in ipairs(result.events) do
    if e.strike == 1 and e.type == "damage" then
        hits[#hits + 1] = table.concat({e.side, e.kind, e.raw, e.amount}, "/")
    end
end
assert(table.concat(hits, ",") ==
    "enemy/attack/6/2,enemy/splash/5/0,player/attack/4/1,player/splash/5/3")
assert(result.outcome == "win" and result.remaining.player[1].health == 1)

-- Reproducible allocation sample, not a timing or platform-memory gate.
local team = {{id = "fish", attack = 1, health = 50}}
local samples = 20
collectgarbage("collect")
collectgarbage("stop")
local before = collectgarbage("count")
for seed = 1, samples do
    local battle = engine.resolve(team, team, seed, catalog)
    assert(battle.strikes == 50 and battle.outcome == "draw")
end
local kib = (collectgarbage("count") - before) / samples
collectgarbage("restart")
print(("Turtle collision: %d x 50 strikes, %.2f KiB allocated per battle"):format(samples, kib))
