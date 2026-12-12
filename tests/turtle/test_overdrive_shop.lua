package.path = "./src/?.lua;" .. package.path

local Shop = require("autopets.turtle.shop")

-- A pill removes Badger first. Its two neighbors take a single damage batch.
-- Ox can react only to its own immediate predecessor in the pre-hit formation.
for _, front_hp in ipairs({1, 5}) do
    for _, rear_hp in ipairs({1, 5}) do
        local store = Shop.new(25)
        local front = assert(store:summon_shop("fish", 1, {health = front_hp}))
        assert(store:summon_shop("badger", 2, {attack = 8}))
        local rear = assert(store:summon_shop("fish", 4, {health = rear_hp, perk = "mushroom"}))
        local ox = assert(store:summon_shop("ox", 5, {level = 3}))
        store.foods[1] = {id = "sleeping_pill", cost = 1}
        assert(store:feed(1, 2))
        local expected = rear_hp == 1 and 1 or 0
        assert(ox.triggers_used == expected and ox.attack == 1 + expected,
            ("front=%d rear=%d expected %d Ox triggers, got %d"):format(front_hp, rear_hp, expected, ox.triggers_used))
        assert((ox.perk == "melon") == (expected == 1))
        assert((store.team[1] == front) == (front_hp == 5))
        assert((store.team[4] == rear) == (rear_hp == 5))
        assert(store.team[4].health == 1 and store.team[5] == ox)
        assert(not store.team[2] and not store.team[3])
    end
end
print("OK shop simultaneous faint follower matrix")
