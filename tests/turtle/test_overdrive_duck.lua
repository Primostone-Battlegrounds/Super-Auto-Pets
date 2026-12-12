package.path = "src/?.lua;" .. package.path

local shop = require("autopets.turtle.shop")

-- A command recorder (as used by the bot tests) forwards to the base dispatcher.
-- Duck's HP belongs to the offer, independent of the command entry point.
for _, recorded in ipairs({true, false}) do
    local store = shop.new(170)
    if recorded then
        function store:apply_action(name, ...) return shop.apply_action(self, name, ...) end
    end
    local function fish() return {id = "fish", cost = 3, frozen = true} end
    store.pets[1], store.rewards[1] = fish(), fish()
    store:add_shop_buff(1, 1)
    assert(store:summon_shop("duck", 3, {level = 2}))
    assert(store:sell(3))
    assert(store:reroll())
    assert(store:buy(1, 4))
    assert(store.team[4].base_hp == 6)
    local reward = store.rewards[1]
    assert(not store:combine(1, 5, true))
    assert(store.rewards[1] == reward and reward.health_bonus == 2)
    assert(store:combine(1, 4, true))
    assert(store.team[4].base_hp == 7)
    assert(store.catalog.pet_by_id.fish.health == 3)
    assert(store:summon_shop("fish", 1).base_hp == 3)
end
print("Duck checkout and recorded command parity passed")
