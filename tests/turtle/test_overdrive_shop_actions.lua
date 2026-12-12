package.path = "src/?.lua;" .. package.path
local shop = require("autopets.turtle.shop")
local store = shop.new(28)
local ant = assert(store:summon_shop("ant", 5))
local fish = assert(store:summon_shop("fish", 2))
local rng, gold = store.rng.state, store.gold
local snapshots = 0
function store:snapshot(...)
    snapshots = snapshots + 1
    return shop.snapshot(self, ...)
end

assert(store:move(2, 5))
assert(store:move(2, 3))
assert(not store:move(3, 0))
assert(not store:freeze("foo", 1))
assert(store:freeze("pet", 1))
assert(store:freeze("food", 1, true))
store.trigger_count = 0
local ok, reason = store:move(3, 1)
assert(not ok and reason == "action_in_progress")
ok, reason = store:freeze("food", 1)
assert(not ok and reason == "action_in_progress")
store.trigger_count = nil
assert(ant.slot == 3 and fish.slot == 5 and not store.team[2])
assert(store.team[3] == ant and store.team[5] == fish)
assert(store.foods[1].frozen and store.pets[1].frozen)
assert(store.gold == gold and store.rng.state == rng and snapshots == 0)

-- Skill-bearing commands must retain the rollback path.
assert(store:reroll())
assert(snapshots > 0)
assert(store:finish_turn())
assert(not store:move(3, 1) and not store:freeze("pet", 1))
print("Shop move/freeze atomic validation passed")
