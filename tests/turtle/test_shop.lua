package.path = "src/?.lua;" .. package.path

local function load_module(name)
    local ok, module = pcall(require, "autopets.turtle." .. name)
    assert(ok, "Turtle M2 requires a working " .. name .. " module: " .. tostring(module))
    return module
end

local function equal(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return left == right end
    for key, value in pairs(left) do
        if not equal(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

local function by_id(definitions)
    local index = {}
    for _, definition in ipairs(definitions) do index[definition.id] = definition end
    return index
end

local function pet(id, tier, attack, health, trigger, shop_fn)
    return {id = id, tier = tier, attack = attack, health = health, trigger = trigger, shop_fn = shop_fn,
        ability = {trigger = "none"}}
end

local function catalog(pets, foods, tokens)
    local function pool(definitions, min_tier, max_tier)
        local result = {}
        for _, definition in ipairs(definitions) do
            if definition.tier and definition.tier >= min_tier and definition.tier <= max_tier then
                result[#result + 1] = definition
            end
        end
        return result
    end
    return {
        rules = {team_size = 5, max_level = 3},
        pet_by_id = by_id(pets), food_by_id = by_id(foods), token_by_id = by_id(tokens or {}),
        pets_for_tier = function(tier) return pool(pets, 1, tier) end,
        pets_at_tier = function(tier) return pool(pets, tier, tier) end,
        foods_for_tier = function(tier) return pool(foods, 1, tier) end,
    }
end

local apple = {id = "apple", tier = 1, attack = 1, health = 1}
local ant = pet("ant", 1, 2, 1)

local function reject(store, action, ...)
    local before = store:snapshot()
    local ok, reason = store[action](store, ...)
    assert(not ok and type(reason) == "string", action .. " should be rejected")
    assert(equal(store:snapshot(), before), action .. " changed state or RNG on failure")
end

local function advance(store)
    local team = assert(store:finish_turn())
    assert(store:advance_round())
    return team
end

local function find_opening(data, ids, opts)
    local shop = load_module("shop")
    for seed = 1, 300 do
        local store = shop.new(seed, data, opts)
        local match = true
        for index, id in ipairs(ids) do match = match and store.pets[index].id == id end
        if match then return store end
    end
    error("no matching seeded opening")
end

local function feed_id(store, id, target)
    for slot, offer in ipairs(store.foods) do
        if offer and offer.id == id then return assert(store:feed(slot, target)) end
    end
    error("missing food: " .. id)
end

local tests = {}

function tests.fixed_purchases()
    local data = catalog({ant}, {apple})
    for target = 1, 5 do
        local store = load_module("shop").new(25, data)
        assert(store:buy(1, target), "purchase into slot " .. target)
        for slot = 1, 5 do
            local unit = store.team[slot]
            assert((unit ~= nil) == (slot == target), "purchase changed the requested slot")
            if unit then assert(unit.slot == target) end
        end
    end
end

function tests.fixed_departures()
    local pill = {id = "sleeping_pill", tier = 1, cost = 1}
    local store = load_module("shop").new(25, catalog({ant}, {pill}))
    for slot = 1, 3 do assert(store:buy(slot, slot)) end
    local survivor = store.team[3]
    assert(store:sell(1))
    assert(not store.team[1] and store.team[3] == survivor and survivor.slot == 3,
        "selling compressed the surviving pets")
    assert(store:feed(1, 2))
    assert(not store.team[2] and store.team[3] == survivor and survivor.slot == 3,
        "a pill without a summon compressed the surviving pets")
end

function tests.fixed_drag_pairs()
    local other = pet("other", 1, 3, 2)
    local data = catalog({ant, other}, {apple})
    local function store_with(id, slot, to)
        local store = load_module("shop").new(25, data)
        store.pets[1].id = "ant"
        assert(store:buy(1, slot))
        if id then
            store.pets[2].id = id
            assert(store:buy(2, to))
        end
        return store
    end
    for source = 1, 5 do
        for target = 1, 5 do
            local store = store_with(nil, source)
            local unit, before = store.team[source], store:snapshot()
            assert(store:move(source, target))
            if source == target then
                assert(equal(store:snapshot(), before), "dragging to self changed state")
            else
                assert(not store.team[source] and store.team[target] == unit and unit.slot == target)
                store = store_with(other.id, source, target)
                local left, right = store.team[source], store.team[target]
                assert(store:move(source, target))
                assert(store.team[source] == right and right.slot == source)
                assert(store.team[target] == left and left.slot == target)
                store = store_with(ant.id, source, target)
                local receiver = store.team[target]
                assert(store:merge(source, target))
                assert(not store.team[source] and store.team[target] == receiver and receiver.slot == target)
                assert(receiver.xp == 1 and receiver.level == 1)
            end
        end
    end
end

function tests.sparse_snapshot_layouts()
    local pill = {id = "sleeping_pill", tier = 1, cost = 1}
    local data = catalog({ant}, {pill})
    for mask = 0, 31 do
        local store = load_module("shop").new(25, data)
        store:add_gold(15)
        local count = 0
        for slot = 1, 5 do
            if (mask & (1 << (slot - 1))) ~= 0 then
                store.pets[1] = {id = ant.id, cost = 3}
                assert(store:buy(1, slot))
                store.team[slot].triggers_used = slot
                count = count + 1
            end
        end
        local allies, snap = store:allies(nil), store:snapshot()
        assert(#allies == count)
        local battle = assert(store:finish_turn())
        for slot = 1, 5 do
            local unit = store.team[slot]
            if unit then
                assert(unit.slot == slot and snap.team[slot] ~= unit and equal(snap.team[slot], unit))
                assert(battle[slot] ~= unit and battle[slot].uid == unit.uid and battle[slot].slot == slot)
                assert(battle[slot].attack == unit.attack and battle[slot].health == unit.health)
                assert(battle[slot].triggers_used == 0 and unit.triggers_used == slot)
            else
                assert(not snap.team[slot] and not battle[slot])
            end
        end
    end
end

function tests.fixed_merge_state()
    local merge_pet = pet("merge_pet", 1, 4, 4, {"summoned", "buy", "level_up"}, function(ctx, unit, level, payload)
        ctx:emit(payload.trigger, {uid = unit.uid, level = level})
    end)
    local other = pet("other", 1, 3, 2)
    local reward = pet("reward", 2, 3, 3)
    local data = catalog({merge_pet, other, reward}, {apple})
    local store = load_module("shop").new(25, data)
    store:add_gold(20)
    local function stock(id)
        store.pets[1] = {id = id, cost = 3}
    end
    for slot = 1, 5 do
        stock(merge_pet.id)
        assert(store:buy(1, slot))
    end
    local receiver, source = store.team[5], store.team[2]
    receiver.level, receiver.xp, receiver.triggers_used, receiver.cake_bonus = 2, 2, 1, 2
    source.level, source.xp, source.triggers_used, source.cake_bonus, source.perk = 2, 2, 3, 5, "cake"
    store:buff(receiver, 0, 3)
    store:buff(source, 5, 0)
    store:buff(receiver, 1, 5, {temp = true})
    store:buff(source, 6, 1, {temp = true})
    local events = #store.events
    assert(store:merge(2, 5))
    assert(not store.team[2] and store.team[5] == receiver and receiver.slot == 5)
    assert(receiver.base_atk == 10 and receiver.base_hp == 8)
    assert(receiver.temp_atk == 6 and receiver.temp_hp == 5 and receiver.attack == 16 and receiver.health == 13)
    assert(receiver.perk == "cake" and receiver.cake_bonus == 2 and receiver.triggers_used == 1)
    assert(receiver.xp == 5 and receiver.level == 3 and #store.rewards == 1)
    assert(#store.events == events + 1 and store.events[events + 1].type == "level_up")

    stock(other.id)
    assert(store:buy(1)) -- Omitted slot resolves to the first vacancy, here slot 2.
    assert(store.team[2].id == other.id)
    stock(other.id)
    reject(store, "buy", 1, 5)
    reject(store, "buy", 1, 5.0)
    reject(store, "combine", 1, 5)
    reject(store, "merge", 2, 5)
    reject(store, "move", 2, 6)
    stock(merge_pet.id)
    local gold, rng_state = store.gold, store.rng.state
    events = #store.events
    assert(store:combine(1, 5)) -- Full board, including a max-level target.
    assert(store.team[5] == receiver and receiver.slot == 5 and receiver.xp == 5)
    assert(not store.pets[1] and store.gold == gold - 3 and store.rng.state == rng_state)
    assert(#store.events == events + 1 and store.events[events + 1].type == "buy")
    assert(store.events[events + 1].payload.uid == receiver.uid and store.events[events + 1].payload.level == 3)

    local max_source, level_one = store.team[1], store.team[3]
    max_source.level, max_source.xp, max_source.perk = 3, 5, "honey"
    assert(store:merge(1, 3) and store.team[3] == level_one and level_one.level == 3 and level_one.xp == 5)
    assert(store:merge(3, 5) and store.team[5] == receiver and receiver.perk == "cake" and receiver.xp == 5)
    assert(store:merge(4, 5) and store.team[5] == receiver and receiver.xp == 5)
end

function tests.fixed_summon_chain()
    local first = pet("first_token", nil, 1, 1)
    local second = pet("second_token", nil, 2, 2)
    local bee = pet("bee", nil, 1, 1)
    local spawner = pet("spawner", 1, 2, 2, "faint", function(ctx, unit)
        assert(ctx:summon_shop(first.id, unit.slot))
        assert(ctx:summon_shop(second.id, unit.slot + 1))
    end)
    local pill = {id = "sleeping_pill", tier = 1, cost = 1}
    local store = load_module("shop").new(25, catalog({ant, spawner}, {pill}, {first, second, bee}))
    store.pets[1].id, store.pets[2].id, store.pets[3].id = spawner.id, ant.id, ant.id
    for index = 1, 3 do assert(store:buy(index, index + 2)) end
    store.team[3].perk = "honey"
    local fourth, fifth = store.team[4], store.team[5]
    assert(store:feed(1, 3))
    assert(store.team[1].id == first.id and store.team[2].id == second.id and store.team[3].id == bee.id)
    assert(store.team[4] == fourth and store.team[5] == fifth)
    for slot = 1, 5 do assert(store.team[slot].slot == slot) end
end

function tests.fixed_shop_damage_chain()
    local pill = {id = "sleeping_pill", tier = 1, cost = 1}
    local front = pet("front", 1, 2, 2, "faint", function(ctx)
        assert(not ctx.team[5], "both lethal shop hits must settle before the first faint reaction")
    end)
    local attacker = pet("attacker", 1, 2, 2, "faint", function(ctx, unit)
        ctx:damage_neighbors(unit, 3)
    end)
    local bee = pet("bee", nil, 1, 1)
    local store = load_module("shop").new(25, catalog({front, attacker, ant}, {pill}, {bee}))
    store.pets[1].id, store.pets[2].id, store.pets[3].id = front.id, attacker.id, ant.id
    assert(store:buy(1, 1) and store:buy(2, 3) and store:buy(3, 5))
    local old_front, old_rear = store.team[1], store.team[5]
    old_front.perk, old_rear.perk, old_rear.triggers_used = "honey", "mushroom", 1
    assert(store:feed(1, 3))
    assert(store.team[1].id == bee.id and store.team[1].uid ~= old_front.uid)
    assert(store.team[5].id == ant.id and store.team[5].uid ~= old_rear.uid)
    assert(store.team[1].slot == 1 and store.team[5].slot == 5 and store.team[5].triggers_used == 1)
    assert(not store.team[2] and not store.team[3] and not store.team[4])
end

function tests.fixed_shop_batch_anchor_order()
    local store = load_module("shop").new(25)
    assert(store:summon_shop("rooster", 1, {level = 3, health = 1}))
    assert(store:summon_shop("badger", 2, {attack = 8}))
    assert(store:summon_shop("cricket", 3, {health = 1}))
    local survivor = assert(store:summon_shop("fish", 5))
    store.foods[1] = {id = "sleeping_pill", cost = 1}
    assert(store:feed(1, 2))
    for slot = 1, 3 do assert(store.team[slot].id == "chick") end
    assert(store.team[4].id == "zombie_cricket" and store.team[5] == survivor)

    store = load_module("shop").new(25)
    assert(store:summon_shop("rooster", 3, {level = 3, health = 1}))
    assert(store:summon_shop("badger", 4, {attack = 8, perk = "honey"}))
    assert(store:summon_shop("cricket", 5, {health = 1}))
    store.foods[1] = {id = "sleeping_pill", cost = 1}
    assert(store:feed(1, 4))
    for slot = 1, 3 do assert(store.team[slot].id == "chick") end
    assert(store.team[4].id == "bee" and store.team[5].id == "zombie_cricket")
end

function tests.fixed_shop_batch_listeners()
    local store = load_module("shop").new(25)
    local shark = assert(store:summon_shop("shark", 1, {health = 2, perk = "mushroom"}))
    assert(store:summon_shop("badger", 3, {attack = 8}))
    assert(store:summon_shop("fish", 5, {health = 2}))
    store.foods[1] = {id = "sleeping_pill", cost = 1}
    assert(store:feed(1, 3))
    local revived = store.team[1]
    assert(revived.id == "shark" and revived.uid ~= shark.uid)
    assert(revived.attack == 1 and revived.health == 1, "new summon reacted to an earlier simultaneous faint")
    assert(not store.team[3] and not store.team[5])
end

function tests.faint_follower_before_summons()
    local data = load_module("shop").copy(load_module("catalog"))
    local observed = {}
    for _, id in ipairs({"zombie_cricket", "bee"}) do
        local token = data.token_by_id[id]
        token.trigger = "summoned"
        token.shop_fn = function(ctx, unit)
            local ox = ctx.team[5]
            assert(ox.perk == "melon" and ox.triggers_used == 1,
                "Ox must react to the faint before the summons enter")
            observed[#observed + 1] = unit.id
        end
    end
    local store = load_module("shop").new(25, data)
    assert(store:summon_shop("cricket", 2, {perk = "honey"}))
    assert(store:summon_shop("ox", 5))
    store.foods[1] = {id = "sleeping_pill", cost = 1}
    assert(store:feed(1, 2))
    assert(table.concat(observed, ",") == "zombie_cricket,bee")
end

function tests.shop_trigger_rng_eligibility()
    for eligible = 0, 2 do
        local store = load_module("shop").new(25)
        local first = assert(store:summon_shop("cat", 1))
        local second = assert(store:summon_shop("cat", 3))
        local eater = assert(store:summon_shop("fish", 5))
        first.triggers_used = eligible >= 1 and 0 or 2
        second.triggers_used = eligible == 2 and 0 or 2
        store.foods[1] = {id = "apple", cost = 3}
        local expected_rng = require("autopets.rng").new(store.rng.state)
        if eligible == 2 then expected_rng:int(1, 2) end
        local old_attack, old_health = eater.attack, eater.health
        assert(store:feed(1, 5))
        assert(eater.attack == old_attack + 1 + eligible and eater.health == old_health + 1 + eligible)
        assert(store.rng.state == expected_rng.state,
            ("expected one tie draw only for two ready Cats, found %d ready Cats"):format(eligible))
    end
end

function tests.economy()
    local store = load_module("shop").new(25, catalog({ant}, {apple}))
    local opening = store:snapshot()
    assert(opening.round == 1 and opening.tier == 1 and opening.gold == 10)
    assert(#opening.pets == 3 and #opening.foods == 1)
    reject(store, "buy", 0, 1)
    reject(store, "buy", {}, 1)
    reject(store, "buy", 1, 6)
    reject(store, "buy", 1, 1, "true")
    reject(store, "feed", 1, 1)
    reject(store, "freeze", "food", 1, 3)
    reject(store, "freeze", "unknown", 1, true)
    assert(store:freeze("pet", 3, true))
    assert(store:freeze("food", 1, true))
    assert(store:buy(1, 1))
    assert(store:buy(2, 2))
    local before_swap = store:snapshot()
    assert(store:move(1, 2))
    local swapped = store:snapshot()
    assert(swapped.team[1].uid == before_swap.team[2].uid and swapped.team[1].slot == 1)
    assert(swapped.team[2].uid == before_swap.team[1].uid and swapped.team[2].slot == 2)
    assert(store:reroll())
    local rolled = store:snapshot()
    assert(rolled.gold == 3 and rolled.rng_state ~= swapped.rng_state)
    assert(equal(rolled.pets[3], swapped.pets[3]) and equal(rolled.foods[1], swapped.foods[1]))
    assert(store:buy(1))
    for _, action in ipairs({"reroll", "buy", "combine", "feed"}) do reject(store, action, 2, 1) end
    reject(store, "merge", 2, 2)
    assert(store:sell(2))
    local after_sale = store:snapshot()
    assert(after_sale.gold == 1 and not after_sale.team[2] and after_sale.team[3].slot == 3)
    local locked = assert(store:finish_turn())
    reject(store, "reroll")
    reject(store, "sell", 1)
    reject(store, "finish_turn")
    locked[1].base_atk = 50
    assert(store:snapshot().team[1].base_atk == 2)
    assert(store:advance_round())
    local next_round = store:snapshot()
    assert(next_round.gold == 10 and next_round.pets[3].frozen and next_round.foods[1].frozen)
    for round = 2, 12 do
        local state = store:snapshot()
        assert(state.round == round and state.tier == math.min(6, (round + 1) // 2))
        assert(#state.pets == (round < 5 and 3 or round < 9 and 4 or 5))
        assert(#state.foods == (round < 3 and 1 or 2))
        advance(store)
    end
end

function tests.experience()
    local heavy = pet("heavy", 1, 49, 50)
    local reward = pet("reward", 2, 4, 4)
    local store = load_module("shop").new(8, catalog({heavy, reward}, {apple}), {reward_cost = 0})
    assert(store:buy(1))
    assert(store:combine(2, 1))
    assert(store.team[1].xp == 1 and store.team[1].level == 1 and #store.rewards == 0)
    assert(store:buy(3))
    local uid = store.team[1].uid
    assert(store:merge(2, 1))
    local level_two = store:snapshot()
    assert(level_two.team[1].level == 2 and level_two.team[1].xp == 2)
    assert(level_two.team[1].uid == uid and level_two.team[1].base_atk == 50 and level_two.team[1].base_hp == 50)
    assert(level_two.rewards[1].id == reward.id and level_two.rewards[1].cost == 0)
    reject(store, "combine", 1, 1, true)
    assert(store:buy(1, 2, true))
    assert(not store.rewards[1] and store.team[2].id == reward.id and store.gold == 1)
    reject(store, "merge", 1, 2)
    advance(store)
    for slot = 1, 3 do assert(store:combine(slot, 1)) end
    assert(store.team[1].xp == 5 and store.team[1].level == 3 and store.rewards[1].id == reward.id)
    advance(store)
    local heavy_offer
    for _ = 1, 3 do
        for slot, item in ipairs(store.pets) do
            if item.id == "heavy" then heavy_offer = slot end
        end
        if heavy_offer then break end
        assert(store:reroll())
    end
    local gold = store.gold
    assert(store:combine(assert(heavy_offer), 1) and store.team[1].xp == 5 and #store.rewards == 0)
    assert(store:sell(1) and store.gold == gold)
end

function tests.shop_hooks()
    local triggers = {"start_of_turn", "buy", "sell", "level_up", "eat_food", "friend_eats_food",
        "friend_sold", "buy_tier1_pet", "friend_bought", "roll", "end_of_turn"}
    local swan = pet("swan", 1, 3, 3, triggers, function(ctx, unit, level, payload)
        local event = payload.trigger
        ctx:emit(event, {uid = unit.uid, level = level, subject = payload.target and payload.target.uid})
        if event == "start_of_turn" then
            assert(unit.temp_atk == 0 and ctx.rng)
            ctx:add_gold(level)
        elseif event == "buy" then
            ctx:add_food_offer("milk", {cost = 0})
            ctx:add_food_offer("apple", {cost = 0})
            ctx:add_food_offer("bread_crumbs", {cost = 0})
        elseif event == "roll" then
            ctx:discount_foods(level)
        elseif event == "end_of_turn" then
            assert(#ctx:allies(unit, true) == #ctx:allies(unit, false) + 1)
            ctx:buff(unit, 51, 51, {temp = true})
            unit.copied_id = "ant"
        end
    end)
    local milk = {id = "milk", attack = 1, health = 2}
    local crumbs = {id = "bread_crumbs", experience = 1}
    local chocolate = {id = "chocolate", tier = 1}
    local honey = {id = "honey", perk = "honey"}
    local mushroom = {id = "mushroom", perk = "mushroom"}
    local canned = {id = "canned_food", attack = 2, health = 2}
    local cow = pet("cow", 1, 1, 1, {"buy", "sell"}, function(ctx, _, _, payload)
        if payload.trigger == "sell" then
            ctx:emit("sell")
        else
            for _, id in ipairs({"honey", "mushroom", "canned_food"}) do ctx:add_food_offer(id, {cost = 0}) end
        end
    end)
    local rabbit = pet("rabbit", 1, 2, 3, "friend_eats_food", function(ctx, _, level, payload)
        ctx:buff(payload.target, 0, level)
    end)
    local seal = pet("seal", 1, 5, 5, "eat_food", function(ctx, unit, level)
        for _, ally in ipairs(ctx:random_allies(unit, 2, true)) do ctx:buff(ally, level, level) end
    end)
    local second_tier = pet("reward", 2, 1, 1)
    local cat = pet("cat", 1, 1, 1, "before_food_apply", function(_, unit, level, payload)
        if unit.triggers_used < 2 then
            payload.attack, payload.health = payload.attack * (level + 1), payload.health * (level + 1)
            unit.triggers_used = unit.triggers_used + 1
        end
    end)
    local data = catalog({swan, cow, rabbit, seal, cat, second_tier}, {chocolate, milk, apple, crumbs, honey, mushroom, canned})
    local store = find_opening(data, {"swan", "cow", "swan"})
    assert(store:buy(1))
    assert(store:buy(2))
    assert(store:buy(3))
    feed_id(store, "honey", 3)
    feed_id(store, "mushroom", 1)
    feed_id(store, "canned_food")
    local recipient = store.team[1]
    feed_id(store, "milk", 1)
    assert(recipient.base_hp == 5)
    feed_id(store, "bread_crumbs", 1)
    assert(recipient.xp == 1 and store.gold == 1)
    assert(store:merge(3, 1))
    assert(recipient.level == 2 and recipient.perk == "mushroom")
    assert(store.rewards[1].id == "reward" and store.rewards[1].cost == 3)
    assert(store:sell(2))
    local observed = {}
    for _, event in ipairs(store.events) do observed[event.type] = true end
    for _, kind in ipairs({"buy", "sell", "friend_bought", "buy_tier1_pet", "eat_food", "friend_eats_food",
        "level_up", "friend_sold"}) do assert(observed[kind], "missing " .. kind) end
    local closed = advance(store)
    assert(closed[1].attack == 50 and closed[1].health == 50 and closed[1].max_health == 50)
    assert(closed[1].perk == "mushroom" and closed[1].copied_id == "ant")
    assert(store.team[1].temp_atk == 0 and store.team[1].temp_hp == 0 and store.gold == 12)
    assert(store.shop_buff_atk == 2 and store.shop_buff_hp == 2)
    assert(store:freeze("food", 1, true))
    assert(store:reroll() and store.foods[1].cost == 1)
    assert(store:reroll() and store.foods[1].cost == 0)
    assert(store:buy(1))
    local newcomer = store.team[2]
    local new_def = data.pet_by_id[newcomer.id]
    assert(newcomer.base_atk == new_def.attack + 2 and newcomer.base_hp == new_def.health + 2)
    observed = {}
    for _, event in ipairs(store.events) do observed[event.type] = true end
    assert(observed.start_of_turn and observed.roll)
    local feeding = find_opening(catalog({cat, rabbit, seal}, {apple}), {"cat", "rabbit", "seal"})
    for slot = 1, 3 do assert(feeding:buy(slot)) end
    advance(feeding)
    feed_id(feeding, "apple", 3)
    assert(feeding.team[3].base_atk == 7 and feeding.team[3].base_hp == 8)
    assert(feeding.team[1].base_atk == 2 and feeding.team[2].base_atk == 3)
    assert(feeding.team[1].triggers_used == 1)
    assert(advance(feeding)[1].triggers_used == 0 and feeding.team[1].triggers_used == 0)
end

function tests.food_effects()
    local ant_faint = pet("ant", 1, 2, 1, "faint", function(ctx, unit, level)
        local ally = ctx:behind(unit, 1)
        assert(ally and #ctx:allies(unit, false) == 1)
        ctx:buff(ally, level, level)
        ctx:emit("ant_fainted", {uid = unit.uid})
    end)
    local stocker = pet("stocker", 1, 4, 4, {"buy", "friend_faints"}, function(ctx, unit, _, payload)
        if payload.trigger == "buy" then
            for _, id in ipairs({"honey", "mushroom", "chocolate", "salad_bowl", "pizza", "sushi"}) do
                ctx:add_food_offer(id, {cost = 0})
            end
        elseif payload.subject.id == unit.id then
            ctx:buff(unit, 1, 1)
        end
    end)
    local foods = {{id = "sleeping_pill", tier = 1}, {id = "honey", perk = "honey"},
        {id = "mushroom", perk = "mushroom"}, {id = "chocolate"},
        {id = "salad_bowl", attack = 1, health = 1}, {id = "pizza", attack = 2, health = 2},
        {id = "sushi", attack = 1, health = 1}}
    local data = catalog({ant_faint, stocker, pet("reward", 2, 2, 2)}, foods, {pet("bee", nil, 1, 1)})
    local store = find_opening(data, {"ant", "stocker", "ant"})
    for slot = 1, 3 do assert(store:buy(slot)) end
    assert(store:merge(3, 1))
    local old_uid = store.team[1].uid
    feed_id(store, "chocolate", 1)
    assert(store.team[1].level == 2 and store.rewards[1].id == "reward")
    feed_id(store, "honey", 1)
    feed_id(store, "sleeping_pill", 1)
    assert(store.gold == 0 and store.team[1].id == "bee" and store.team[1].uid > old_uid)
    assert(store.team[1].slot == 1 and store.team[2].base_atk == 6 and store.team[2].base_hp == 6)
    feed_id(store, "salad_bowl")
    feed_id(store, "pizza")
    feed_id(store, "sushi")
    assert(store.team[1].base_atk == 5 and store.team[2].base_atk == 10)
    assert(store.events[#store.events].type == "ant_fainted")
    feed_id(store, "mushroom", 2)
    advance(store)
    local uid = store.team[2].uid
    feed_id(store, "sleeping_pill", 2)
    assert(store.team[2].id == "stocker" and store.team[2].uid > uid)
    assert(store.team[2].attack == 1 and store.team[2].health == 1 and not store.team[2].perk)
end

function tests.trigger_limit()
    local recursive = pet("recursive", 1, 1, 1, {"summoned", "faint"}, function(ctx, unit, _, payload)
        if payload.trigger == "summoned" then
            ctx:add_gold(ctx.rng:int(1, 3))
            ctx:discount_foods(1)
            ctx:buff(ctx.team[5], 1, 1)
            ctx:emit("recursive", {uid = unit.uid})
            ctx:faint(unit)
        else
            ctx:summon_shop(unit.id, unit.slot)
        end
    end)
    local store = load_module("shop").new(19, catalog({recursive, ant}, {apple}))
    store.pets[1].id = recursive.id
    local ally = assert(store:summon_shop(ant.id, 5))
    local offer, untouched, food = store.pets[1], store.pets[2], store.foods[1]
    local before = store:snapshot()
    local ok, reason = store:buy(1)
    assert(not ok and reason == "trigger_limit")
    assert(equal(before, store:snapshot()))
    assert(store.pets[1] == offer and store.pets[2] == untouched and store.foods[1] == food,
        "rollback changed stable identity for the active shop offers")
    assert(store.team[5] == ally, "rollback replaced the original teammate")
end

function tests.arena()
    local has_turtle_engine = package.searchpath("autopets.turtle.engine", package.path)
    local engine = not has_turtle_engine and require("autopets.battle") or nil
    local controller = load_module("run")
    local function play(mode, enemy_attack, enemy_health, rounds, opening_wins)
        local enemy = {{id = "enemy", uid = 1, attack = enemy_attack, health = enemy_health, level = 1}}
        local weak = {{id = "enemy", uid = 1, attack = 1, health = 1, level = 1}}
        local ghosts = {}
        for round = 1, 12 do ghosts[round] = {round <= (opening_wins or 0) and weak or enemy} end
        local data = catalog({pet("player", 1, 10, 10), pet("enemy", nil, 1, 1)}, {apple})
        local arena = controller.new(42, data, engine, {damage_mode = mode, ghosts = ghosts})
        assert(arena:snapshot().wins == 0 and arena:snapshot().lives == 5)
        reject(arena, "submit")
        reject(arena, "settle")
        assert(arena:shop_action("buy", 1))
        local trace = {}
        for round = 1, rounds do
            assert(arena:snapshot().round == round)
            assert(arena:submit())
            reject(arena, "submit")
            assert(arena:settle())
            trace[round] = arena:snapshot()
            if round < rounds then assert(arena:advance()) end
        end
        reject(arena, "advance")
        reject(arena, "shop_action", "reroll")
        assert(not enemy[1].side and not weak[1].side)
        return trace
    end
    local wins = play(nil, 1, 1, 10)
    assert(wins[10].wins == 10 and wins[10].lives == 5 and wins[10].final == "win")
    assert(equal(wins, play(nil, 1, 1, 10)))
    local classic = play("classic", 50, 50, 4)
    local flat = play(nil, 50, 50, 5)
    assert(classic[1].lives == 4 and classic[2].lives == 3 and classic[3].lives == 1)
    assert(classic[4].lives == 0 and classic[4].final == "loss")
    local late = play("classic", 50, 50, 6, 4)
    assert(late[4].lives == 5 and late[5].lives == 2 and late[6].lives == 0)
    for round, state in ipairs(flat) do assert(state.lives == 5 - round) end
    assert(flat[5].final == "loss" and flat[5].phase == "ended")
    local roster = catalog({ant}, {apple})
    local first = controller.new(-7, roster, engine)
    local second = controller.new(-7, roster, engine)
    assert(equal(first:snapshot(), second:snapshot()))
    assert(first:shop_action("buy", 1) and second:shop_action("buy", 1))
    assert(first:shop_action("reroll"))
    assert(first:submit() and second:submit())
    assert(equal(first:snapshot().battle, second:snapshot().battle))
    assert(first:settle() and first.wins == 0 and first.lives == 4)
    assert(first:advance() and first:snapshot().round == 2)
    local mirror = {{id = ant.id, level = 1, uid = 1, attack = ant.attack, health = ant.health}}
    local draw = controller.new(25, roster, engine, {ghosts = {[1] = {mirror}}})
    assert(draw:shop_action("buy", 1) and draw:submit() and draw:settle())
    assert(draw.battle.outcome == "draw" and draw.lives == 5 and draw.wins == 0 and draw:advance())
end

local count = 0
local names = {"fixed_purchases", "fixed_departures", "fixed_drag_pairs", "sparse_snapshot_layouts",
    "fixed_merge_state", "fixed_summon_chain", "fixed_shop_damage_chain", "fixed_shop_batch_anchor_order",
    "fixed_shop_batch_listeners", "faint_follower_before_summons", "shop_trigger_rng_eligibility", "economy", "experience", "shop_hooks",
    "food_effects", "trigger_limit", "arena"}
for _, name in ipairs(arg[1] and {arg[1]} or names) do
    tests[name]()
    count = count + 1
end
print("Turtle M2 tests passed (" .. count .. ")")
