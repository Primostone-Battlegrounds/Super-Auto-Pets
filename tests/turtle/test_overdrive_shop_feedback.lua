package.path = "src/?.lua;platform/?.lua;" .. package.path
local Client = require("turtle_client_state")
local Juice = require("turtle_shop_juice")
local RNG = require("autopets.rng")

local function prepare(mode, id)
    local app = Client.new({seed = 7, friend_duel = false})
    assert(app:start_mode(mode))
    app:close_mode_intro()
    local s = app.session
    local shop = s.run and s.run.shop or s.room.seats[s.seat].store
    shop.foods[1] = {id = id, cost = 3}
    app:drain_feedback()
    return app, shop
end

local function sample(app)
    local events = app:drain_feedback()
    assert(#events == 1 and events[1].kind == "feed")
    local juice = Juice.new()
    local sound, count = juice.push_deduped(events, app:view_model().shop)
    assert(count == 1 and sound.soundKey == "feed")
    local tracks = juice.update(0.18).slots
    assert(not juice.update(0.60).active)
    return tracks, events[1]
end

for _, mode in ipairs({"arena", "solo_room"}) do
    for _, id in ipairs({"salad_bowl", "pizza", "sushi"}) do
        local count = id == "sushi" and 3 or 2
        for _, capped in ipairs({false, true}) do
            local app, shop = prepare(mode, id)
            local slots = {1, 2, 4, 5}
            for _, slot in ipairs(slots) do
                local stat = capped and 50 or 10
                assert(shop:summon_shop("fish", slot, {attack = stat, health = stat}))
            end
            local rng = RNG.new(shop.rng.state)
            local expected, selected = {}, {}
            for i = 1, count do
                expected[i] = table.remove(slots, rng:int(1, #slots))
                selected[expected[i]] = true
            end
            if capped then
                -- Dropping on a non-recipient cannot turn random food into targeted food.
                assert(app:drop_shop_item("food", 1, "team", slots[1]))
            else
                assert(app:feed_food(1))
            end
            local tracks, event = sample(app)
            for slot = 1, 5 do
                assert((tracks["team:" .. slot] ~= nil) == (selected[slot] == true),
                    ("%s %s wrong animation at slot %d"):format(mode, id, slot))
                if shop.team[slot] and not capped then
                    assert((shop.team[slot].health > 10) == (selected[slot] == true))
                end
            end
            assert(table.concat(event.team_targets, ",") == table.concat(expected, ","))
            assert(shop.rng.state == rng.state and shop.gold == 7 and not shop.foods[1])
            event.team_targets[1] = 99
            assert(#shop.events == 0 and shop:snapshot().team_targets == nil)
            assert(shop.team[expected[1]].slot == expected[1])
        end
    end
    local app, shop = prepare(mode, "canned_food")
    shop.pets[2] = false
    shop.pets[1].frozen = true
    shop.rewards[1] = {id = "fish", cost = 3, frozen = true}
    assert(shop:summon_shop("fish", 4))
    local rng = shop.rng.state
    assert(app:drop_shop_item("food", 1, "team", 4))
    local tracks = sample(app)
    assert(tracks["pet:1"] and tracks["pet:3"] and tracks["reward:1"])
    assert(not tracks["pet:2"] and not tracks["team:4"])
    assert(shop.shop_buff_atk == 1 and shop.shop_buff_hp == 1 and shop.rng.state == rng)
end
print("OK random and shop-wide food feedback in both solo modes")
