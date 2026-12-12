package.path = "./src/?.lua;" .. package.path
local Shop = require("autopets.turtle.shop")
local data = Shop.copy((require("autopets.turtle.catalog")))
local store = Shop.new(29, data)
local first = assert(store:summon_shop("fish", 1))
local last = assert(store:summon_shop("pig", 5))
local pet, food = store.pets[1], store.foods[1]
pet.id = "fish"
store:add_xp(first, 2)
local reward = assert(store.rewards[1])
local rng, gold = store.rng.state, store.gold
local snapshots = 0
function store:snapshot(sources)
    snapshots = snapshots + 1
    return Shop.snapshot(self, sources)
end

local function reject(reason, ...)
    local ok, actual = store:apply_action(...)
    assert(not ok and actual == reason, tostring(actual))
end
local function intact()
    assert(store.team[1] == first and first.slot == 1 and not store.team[3])
    assert(store.team[5] == last and last.slot == 5)
    assert(store.pets[1] == pet and store.foods[1] == food and store.rewards[1] == reward)
    assert(not pet.frozen and not food.frozen and not reward.frozen)
    assert(store.gold == gold and store.rng.state == rng)
end

reject("invalid_position", "move", 3, 5)
reject("invalid_position", "move", 1, 6)
reject("invalid_position", "move", 1.5, 3)
reject("invalid_freeze", "freeze", {}, 1)
reject("invalid_freeze", "freeze", "food", 0)
reject("invalid_freeze", "freeze", "pet", 1, 1)
intact()
assert(select("#", store:move(1, 1)) == 2)
assert(store:move(1, 5))
assert(store.team[1] == last and last.slot == 1 and store.team[5] == first and first.slot == 5)
assert(store:move(5, 3) and store:move(1, 5) and store:move(3, 1))
for kind, item in pairs({pet = pet, food = food, reward = reward}) do
    assert(store:freeze(kind, 1, true) and item.frozen)
    assert(store:freeze(kind, 1) and not item.frozen)
end
intact()
assert(snapshots == 0, "move/freeze allocated a full shop snapshot")

-- A skill cannot reenter either command. Its outer purchase must still roll back.
local fish = data.pet_by_id.fish
fish.trigger = "buy"
fish.shop_fn = function(ctx)
    reject("action_in_progress", "move", 1, 5)
    reject("action_in_progress", "freeze", "food", 1)
    ctx.rng:next()
    food.frozen = true
    error("trigger_limit", 0)
end
reject("trigger_limit", "buy", 1, 3)
intact()
assert(store:finish_turn())
reject("invalid_action", "move", 1, 5)
reject("invalid_action", "freeze", "food", 1)
intact()
print("OK shop move/freeze validation, identity, reentry and rollback")
