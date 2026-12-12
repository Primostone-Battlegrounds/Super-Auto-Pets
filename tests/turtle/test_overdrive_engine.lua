package.path = "src/?.lua;src/?/init.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local engine = require("autopets.turtle.engine")

-- A swallow runs faint reactions (including Honey), but is not a hit.
-- The last HP of the Whale, lost to a real attack, still counts.
local function swallow_without_damage()
    local result = engine.resolve({
        {id = "fish", perk = "honey"},
        {id = "whale", attack = 2, health = 3},
        [5] = {id = "wolverine"},
    }, {{id = "fish", attack = 1, health = 30}}, 7, catalog)

    local bee, hits, first = false, 0, nil
    for _, e in ipairs(result.events) do
        if e.type == "summon" and e.id == "bee" and e.strike == 0 then bee = true end
        if e.type == "damage" and e.side == "player" and e.amount > 0 then hits = hits + 1 end
        if e.type == "skill" and e.id == "wolverine" then
            first = e
            break
        end
    end
    assert(bee, "swallowed Honey bearer must still summon its Bee")
    assert(first and first.strike == 4 and hits == 4,
        "Wolverine must wait for four real hits, observed " .. hits)
end

swallow_without_damage()
print("Overdrive battle reactions passed")
