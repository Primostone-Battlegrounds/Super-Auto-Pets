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

print("Overdrive battle regressions passed")
