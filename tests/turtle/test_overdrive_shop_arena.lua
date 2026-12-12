package.path = "src/?.lua;" .. package.path
local run = require("autopets.turtle.run")
local shop = require("autopets.turtle.shop")

local engine = {resolve = function() return {outcome = "draw"} end}
local ghost = {[5] = {id = "fish", health = 7, attack = 8}}
local function next_round(arena)
    assert(arena:submit())
    assert(arena:settle())
    assert(arena:advance())
end

-- A supplied opponent must not cause a second AI shop or extra trigger calls.
local new, count = shop.new, 0
function shop.new(...)
    count = count + 1
    return new(...)
end
local matched = run.new(90, nil, engine, {ghosts = {match = function() return ghost end}})
assert(matched:shop_action("buy", 1))
for _ = 1, 12 do
    assert(matched.opponent[5].side == "enemy" and ghost[5].side == nil)
    next_round(matched)
end
shop.new = new
assert(count == 1, "unused fallback shop allocated")

-- After gaps, fallback must reach the same round with the same private RNG stream.
for seed = 1, 16 do
    local buckets = {{ghost}, {ghost}, nil, {ghost}, {ghost}}
    local sparse = run.new(seed, nil, engine, {ghosts = buckets})
    local baseline = run.new(seed, nil, engine)
    assert(sparse:shop_action("buy", 1) and baseline:shop_action("buy", 1))
    for round = 2, 7 do
        next_round(sparse)
        next_round(baseline)
        if not buckets[round] then
            for slot, pet in pairs(baseline.opponent) do
                local actual = sparse.opponent[slot]
                for key, value in pairs(pet) do assert(actual[key] == value) end
            end
            assert(sparse.bot.rng.state == baseline.bot.rng.state)
        end
    end
end
print("Arena ghost matching and fallback parity passed")
