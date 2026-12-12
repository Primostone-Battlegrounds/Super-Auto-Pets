package.path = "src/?.lua;src/?/init.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local engine = require("autopets.turtle.engine")

local function count(result, kind, id, strike)
    local n = 0
    for _, event in ipairs(result.events) do
        if event.type == kind and event.id == id and event.strike == strike then n = n + 1 end
    end
    return n
end

-- The first shot leaves Blowfish at 2 HP. Its immediate retaliation kills
-- Dolphin, so there can be no second shot from that UID, even after revival.
for _, perk in ipairs({false, "mushroom"}) do
    local result = engine.resolve({{id = "dolphin", level = 2, perk = perk or nil}},
        {{id = "blowfish"}}, 1, catalog)
    assert(count(result, "snipe", "dolphin", 0) == 1, "dead Dolphin kept firing")
    assert(count(result, "summon", "dolphin", 0) == (perk and 1 or 0))
    assert(result.outcome == "loss", "dead caster turned a loss into a draw")
end

-- Tiger is alive after Hedgehog's faint reaction, but Dolphin is gone.
local tiger = engine.resolve({{id = "dolphin", health = 2}, {id = "tiger"}},
    {{id = "hedgehog", health = 1}, {id = "fish", health = 20}}, 1, catalog)
assert(count(tiger, "faint", "dolphin", 0) == 1)
assert(count(tiger, "skill", "dolphin", 0) == 1, "Tiger repeated a dead opening caster")

-- Both Blowfish react to the first shot. Elephant dies during after_attack,
-- before its faint is emitted, and must leave its 1 HP friend alone.
local elephant = engine.resolve({{id = "elephant", level = 3, health = 4}, {id = "blowfish", health = 2}},
    {{id = "blowfish", health = 10, attack = 1}}, 1, catalog)
assert(count(elephant, "faint", "elephant", 1) == 1)
assert(count(elephant, "snipe", "elephant", 1) == 1, "pending faint continued its volley")

-- Faint remains eligible for Tiger. A generic live-only check would lose a Ram pair.
local sheep = engine.resolve({{id = "sheep"}, {id = "tiger"}},
    {{id = "fish", attack = 5, health = 10}}, 1, catalog)
assert(count(sheep, "summon", "ram", 1) == 4)
print("Overdrive volley interruptions passed")
