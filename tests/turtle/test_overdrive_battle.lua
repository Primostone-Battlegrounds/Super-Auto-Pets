package.path = "src/?.lua;" .. package.path

local engine = require("autopets.turtle.engine")
local catalog = require("autopets.turtle.catalog")

local function select_events(result, kind, id)
    local out = {}
    for _, event in ipairs(result.events) do
        if event.type == kind and event.id == id then out[#out + 1] = event end
    end
    return out
end

-- Swallow requests a normal faint without dealing damage. The fourth point
-- of damage kills Whale, so it must count even though the swallow did not.
do
    local result = engine.resolve({
        {id = "fish"}, {id = "whale", attack = 1, health = 4}, {id = "wolverine"},
    }, {{id = "fish", attack = 1, health = 50}}, 1, catalog)
    local releases = select_events(result, "summon", "fish")
    assert(#releases == 1 and releases[1].strike == 4)
    local skills = select_events(result, "skill", "wolverine")
    assert(skills[1].strike == 4, "swallow must not advance Wolverine's friend-hurt counter")
    assert(#skills == 1, "the released Fish takes just three further hits")
end

-- The first shot causes a Hedgehog reaction that kills Dolphin. Neither
-- remaining shots nor Tiger's repeat may use the now-dead caster.
do
    local result = engine.resolve({
        {id = "dolphin", level = 3}, {id = "tiger", health = 9},
    }, {{id = "hedgehog", level = 2}, {id = "fish", health = 50}}, 1, catalog)
    assert(select_events(result, "faint", "dolphin")[1].strike == 0)
    assert(#select_events(result, "snipe", "dolphin") == 1, "Dolphin fired after fainting")
    assert(#select_events(result, "skill", "dolphin") == 1, "Tiger repeated a dead opener")
end

-- Lethal counter-damage during a collision is marked immediately, even
-- though the faint event itself waits for the end of the attack window.
do
    local result = engine.resolve({
        {id = "elephant", level = 3, health = 2}, {id = "blowfish"},
    }, {{id = "blowfish", attack = 1, health = 50}}, 1, catalog)
    assert(select_events(result, "faint", "elephant")[1].strike == 1)
    assert(#select_events(result, "snipe", "elephant") == 1, "zero-HP Elephant continued firing")
end

print("Overdrive battle regressions passed")
