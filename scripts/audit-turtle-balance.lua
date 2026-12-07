-- Large-scale Turtle Pack gameplay, economy, balance, and 106-node coverage audit.
-- Pure Lua 5.3 / 5.4; zero modifications to src/autopets/turtle/*.
-- Usage:
--   lua5.4 scripts/audit-turtle-balance.lua
--   lua5.3 scripts/audit-turtle-balance.lua
--   lua5.4 scripts/audit-turtle-balance.lua --json
--   lua5.4 scripts/audit-turtle-balance.lua --deterministic
package.path = "src/?.lua;platform/?.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local board = require("autopets.turtle.board")
local team_size = require("autopets.turtle.constants").TEAM_SIZE
local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local bot = require("autopets.turtle.bot")
local run = require("autopets.turtle.run")
local mp = require("autopets.turtle.multiplayer")

local STYLES = {"summon", "scaling", "snipe", "balanced"}
local MILESTONES = {1, 3, 5, 7, 9, 11}

local function next_slot(team, previous)
    local pet, slot = board.neighbor(team, previous, 1, 1, true)
    return slot, pet
end

local CMD_FIELDS = {
    buy = {"offer", "target", "reward"},
    combine = {"offer", "target", "reward"},
    merge = {"from", "to"},
    sell = {"target"},
    move = {"from", "to"},
    feed = {"offer", "target"},
    freeze = {"kind", "offer", "frozen"},
    reroll = {},
}

local function canonical(value)
    local kind = type(value)
    if kind == "table" then
        local keys, map = {}, {}
        for k, v in pairs(value) do map[canonical(k)] = v end
        for k in pairs(map) do keys[#keys + 1] = k end
        table.sort(keys)
        for i, k in ipairs(keys) do keys[i] = k .. canonical(map[k]) end
        return "{" .. table.concat(keys) .. "}"
    elseif kind == "number" then
        if math.type(value) == "integer" then return "i" .. value .. ";" end
        return string.format("n%.6f;", value)
    elseif kind == "boolean" then
        return value and "t" or "f"
    elseif kind == "string" then
        return "s" .. #value .. ":" .. value
    end
    return "nil;"
end

local function fnv1a_update(hash, bytes)
    for i = 1, #bytes do
        hash = ((hash ~ bytes:byte(i)) * 0x01000193) & 0xffffffff
    end
    return hash
end

local function json_encode(value)
    local kind = type(value)
    if kind == "nil" then return "null" end
    if kind == "boolean" then return value and "true" or "false" end
    if kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then return "null" end
        if math.type(value) == "integer" then return tostring(value) end
        return string.format("%.4f", value)
    end
    if kind == "string" then
        return '"' .. value:gsub('[%z\1-\31\\"]', function(c)
            if c == '"' or c == '\\' then return '\\' .. c end
            if c == '\n' then return '\\n' end
            if c == '\r' then return '\\r' end
            if c == '\t' then return '\\t' end
            return string.format("\\u%04x", c:byte())
        end) .. '"'
    end
    assert(kind == "table", "unsupported json type: " .. kind)
    local is_array, n, count = true, #value, 0
    for k in pairs(value) do
        count = count + 1
        if math.type(k) ~= "integer" or k < 1 or k > n then is_array = false end
    end
    if is_array and count == n then
        local out = {}
        for i = 1, n do out[i] = json_encode(value[i]) end
        return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}
    for k in pairs(value) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    local out = {}
    for i, k in ipairs(keys) do
        local v = value[k]
        if v == nil then v = value[tonumber(k)] end
        out[i] = json_encode(k) .. ":" .. json_encode(v)
    end
    return "{" .. table.concat(out, ",") .. "}"
end

local function pct(num, den)
    if not den or den == 0 then return 0.0 end
    return 100.0 * num / den
end

local function avg(sum, count)
    if not count or count == 0 then return 0.0 end
    return sum / count
end

local function inc(map, key, delta)
    if not key then return end
    map[key] = (map[key] or 0) + (delta or 1)
end

local function new_tracker()
    local t = {
        hash = 0x811c9dc5,
        fuses = {trigger_limit = 0, strike_limit = 0, other = 0, room_round_limit = 0},
        invariants = {stat_oob = 0, team_oob = 0, gold_neg = 0, tier_oob = 0, slot_oob = 0},
        illegal_actions = 0,
        actions = {buy = 0, combine = 0, merge = 0, sell = 0, feed = 0, reroll = 0, freeze = 0, move = 0},
        rewards = {generated = 0, bought = 0, combined = 0},
        levels = {lv2 = 0, lv3 = 0},
        economy = {turns = 0, start_gold = 0, end_gold = 0, spent_gold = 0, sold_gold = 0},
        battles = {
            count = 0, sum_ms = 0, max_ms = 0,
            sum_strikes = 0, max_strikes = 0,
            sum_triggers = 0, max_triggers = 0,
            sum_events = 0, max_events = 0,
        },
        milestones = {},
        nodes = {
            offered_pets = {}, bought_pets = {}, battle_pets = {}, winner_pets = {},
            offered_foods = {}, bought_foods = {},
            tokens = {}, perks = {},
        },
        ignored_stores = setmetatable({}, {__mode = "k"}),
        start_gold_by_store = setmetatable({}, {__mode = "k"}),
    }
    for _, r in ipairs(MILESTONES) do
        t.milestones[r] = {
            samples = 0, team_size = 0, stats_sum = 0, tier_sum = 0, units = 0,
            lv2_units = 0, lv3_units = 0, high_tier_units = 0, perk_units = 0,
            start_gold = 0, end_gold = 0,
        }
    end
    return t
end

local function digest_val(tracker, value)
    tracker.hash = fnv1a_update(tracker.hash, canonical(value))
end

local function check_shop_invariants(tracker, store)
    if store.gold < 0 then tracker.invariants.gold_neg = tracker.invariants.gold_neg + 1 end
    for slot, pet in pairs(store.team) do
        if not board.valid_slot(slot) or pet.slot ~= slot then
            tracker.invariants.team_oob = tracker.invariants.team_oob + 1
            break
        end
    end
    local expected_tier = math.min(6, (store.round + 1) // 2)
    local expected_pets = store.round < 5 and 3 or store.round < 9 and 4 or 5
    local expected_foods = store.round < 3 and 1 or 2
    if #store.pets ~= expected_pets then tracker.invariants.slot_oob = tracker.invariants.slot_oob + 1 end
    if store.food_slots ~= expected_foods then tracker.invariants.slot_oob = tracker.invariants.slot_oob + 1 end
    for _, offer in ipairs(store.pets) do
        if offer then
            local def = catalog.pet_by_id[offer.id]
            if def and not def.rare and def.tier > expected_tier then
                tracker.invariants.tier_oob = tracker.invariants.tier_oob + 1
            end
        end
    end
    for i = 1, store.food_slots do
        local offer = store.foods[i]
        if offer then
            local def = catalog.food_by_id[offer.id]
            if def and not def.generated and def.tier > expected_tier then
                tracker.invariants.tier_oob = tracker.invariants.tier_oob + 1
            end
        end
    end
    for _, u in next_slot, store.team, 0 do
        if u.attack < 1 or u.attack > 50 or u.health < 1 or u.health > 50 then
            tracker.invariants.stat_oob = tracker.invariants.stat_oob + 1
        end
    end
end

local function record_unfrozen_offers(tracker, store, include_frozen)
    for _, offer in ipairs(store.pets) do
        if offer and (include_frozen or not offer.frozen) then
            inc(tracker.nodes.offered_pets, offer.id)
        end
    end
    for i = 1, store.food_slots do
        local offer = store.foods[i]
        if offer and (include_frozen or not offer.frozen) then
            inc(tracker.nodes.offered_foods, offer.id)
        end
    end
end

local function record_team_milestone(tracker, round, team, start_gold, end_gold)
    tracker.economy.turns = tracker.economy.turns + 1
    tracker.economy.start_gold = tracker.economy.start_gold + start_gold
    tracker.economy.end_gold = tracker.economy.end_gold + end_gold
    local m = tracker.milestones[round]
    if not m then return end
    m.samples = m.samples + 1
    m.team_size = m.team_size + board.count(team)
    m.start_gold = m.start_gold + start_gold
    m.end_gold = m.end_gold + end_gold
    for _, u in next_slot, team, 0 do
        local def = catalog.pet_by_id[u.id] or catalog.token_by_id[u.id]
        local tier = def and def.tier or 1
        m.units = m.units + 1
        m.stats_sum = m.stats_sum + u.attack + u.health
        m.tier_sum = m.tier_sum + tier
        if u.level >= 2 then m.lv2_units = m.lv2_units + 1 end
        if u.level >= 3 then m.lv3_units = m.lv3_units + 1 end
        if tier >= 4 then m.high_tier_units = m.high_tier_units + 1 end
        if u.perk then m.perk_units = m.perk_units + 1 end
    end
end

local function record_winner_team(tracker, team)
    for _, u in next_slot, team or {}, 0 do
        if catalog.pet_by_id[u.id] then inc(tracker.nodes.winner_pets, u.id) end
        if u.perk then inc(tracker.nodes.perks, u.perk) end
    end
end

local function record_battle(tracker, result, elapsed_ms)
    local b = tracker.battles
    b.count = b.count + 1
    b.sum_ms = b.sum_ms + elapsed_ms
    if elapsed_ms > b.max_ms then b.max_ms = elapsed_ms end
    local strikes = result.strikes or 0
    local triggers = result.triggers or 0
    local ev_n = #(result.events or {})
    b.sum_strikes = b.sum_strikes + strikes
    if strikes > b.max_strikes then b.max_strikes = strikes end
    b.sum_triggers = b.sum_triggers + triggers
    if triggers > b.max_triggers then b.max_triggers = triggers end
    b.sum_events = b.sum_events + ev_n
    if ev_n > b.max_events then b.max_events = ev_n end
    if result.status ~= "resolved" then
        if result.status == "trigger_limit" then tracker.fuses.trigger_limit = tracker.fuses.trigger_limit + 1
        elseif result.status == "strike_limit" then tracker.fuses.strike_limit = tracker.fuses.strike_limit + 1
        else tracker.fuses.other = tracker.fuses.other + 1 end
    end
    local seen_uid = {}
    for _, ev in ipairs(result.events or {}) do
        if ev.board then
            for _, side in ipairs({"player", "enemy"}) do
                local team = ev.board[side] or {}
                if #team > 5 then tracker.invariants.team_oob = tracker.invariants.team_oob + 1 end
                for _, u in ipairs(team) do
                    if u.attack < 1 or u.attack > 50 or u.health < 0 or u.health > 50 then
                        tracker.invariants.stat_oob = tracker.invariants.stat_oob + 1
                    end
                    if not seen_uid[u.uid] then
                        seen_uid[u.uid] = true
                        if catalog.pet_by_id[u.id] then inc(tracker.nodes.battle_pets, u.id)
                        elseif catalog.token_by_id[u.id] then inc(tracker.nodes.tokens, u.id) end
                    end
                    if u.perk then inc(tracker.nodes.perks, u.perk) end
                end
            end
        end
        if ev.type == "perk" and ev.perk then inc(tracker.nodes.perks, ev.perk) end
    end
    digest_val(tracker, {result.outcome, result.status, strikes, triggers, ev_n, result.rng_state})
end

-- Transparent, zero-mutation instrumentation hooks on shop & engine.
local orig_shop_new = shop.new
local orig_advance_round = shop.advance_round
local orig_finish_turn = shop.finish_turn
local orig_add_food_offer = shop.add_food_offer
local orig_apply_action = shop.apply_action
local orig_resolve = engine.resolve

local active_tracker = nil
local track_shop = true

local function tracked_store(store)
    return active_tracker ~= nil and track_shop and not active_tracker.ignored_stores[store]
end

local function with_hooks(tracker, fn)
    active_tracker = tracker
    shop.new = function(...)
        local store = orig_shop_new(...)
        if tracked_store(store) then
            check_shop_invariants(active_tracker, store)
            record_unfrozen_offers(active_tracker, store, true)
            active_tracker.start_gold_by_store[store] = store.gold
        end
        return store
    end
    shop.advance_round = function(store, ...)
        local ok, reason = orig_advance_round(store, ...)
        if ok and tracked_store(store) then
            check_shop_invariants(active_tracker, store)
            record_unfrozen_offers(active_tracker, store, false)
            active_tracker.start_gold_by_store[store] = store.gold
        end
        return ok, reason
    end
    shop.add_food_offer = function(store, id, opts)
        local offer = orig_add_food_offer(store, id, opts)
        if offer and tracked_store(store) then
            inc(active_tracker.nodes.offered_foods, offer.id)
        end
        return offer
    end
    shop.finish_turn = function(store, ...)
        local end_gold = store.gold
        local start_gold = active_tracker and active_tracker.start_gold_by_store[store] or 10
        local team, reason = orig_finish_turn(store, ...)
        if team and tracked_store(store) then
            record_team_milestone(active_tracker, store.round, team, start_gold, end_gold)
        end
        return team, reason
    end
    shop.apply_action = function(store, action, a, b, c, ...)
        if not tracked_store(store) then
            return orig_apply_action(store, action, a, b, c, ...)
        end
        local before_gold = store.gold
        local before_rewards = #store.rewards
        local before_lv = {}
        for _, u in next_slot, store.team, 0 do before_lv[u.uid] = u.level end
        local offer_id, is_reward
        if action == "buy" or action == "combine" then
            is_reward = c == true
            local shelf = is_reward and store.rewards or store.pets
            offer_id = shelf[a] and shelf[a].id or nil
        elseif action == "feed" then
            offer_id = store.foods[a] and store.foods[a].id or nil
        end
        local ok, reason = orig_apply_action(store, action, a, b, c, ...)
        if not ok then
            active_tracker.illegal_actions = active_tracker.illegal_actions + 1
            return ok, reason
        end
        inc(active_tracker.actions, action)
        local delta = store.gold - before_gold
        if delta < 0 then
            active_tracker.economy.spent_gold = active_tracker.economy.spent_gold + (-delta)
        elseif delta > 0 then
            active_tracker.economy.sold_gold = active_tracker.economy.sold_gold + delta
        end
        if action == "buy" or action == "combine" then
            if offer_id then inc(active_tracker.nodes.bought_pets, offer_id) end
            if is_reward then
                if action == "buy" then active_tracker.rewards.bought = active_tracker.rewards.bought + 1
                else active_tracker.rewards.combined = active_tracker.rewards.combined + 1 end
            end
        elseif action == "feed" and offer_id then
            inc(active_tracker.nodes.bought_foods, offer_id)
            local fdef = catalog.food_by_id[offer_id]
            if fdef and fdef.perk then inc(active_tracker.nodes.perks, fdef.perk) end
        elseif action == "reroll" then
            record_unfrozen_offers(active_tracker, store, false)
        end
        if #store.rewards > before_rewards then
            active_tracker.rewards.generated = active_tracker.rewards.generated + (#store.rewards - before_rewards)
            for i = before_rewards + 1, #store.rewards do
                if store.rewards[i] then inc(active_tracker.nodes.offered_pets, store.rewards[i].id) end
            end
        end
        for _, u in next_slot, store.team, 0 do
            local prev = before_lv[u.uid]
            if prev and u.level > prev then
                if u.level == 2 then active_tracker.levels.lv2 = active_tracker.levels.lv2 + 1
                elseif u.level == 3 then active_tracker.levels.lv3 = active_tracker.levels.lv3 + 1 end
            end
            if u.perk then inc(active_tracker.nodes.perks, u.perk) end
        end
        return ok, reason
    end
    engine.resolve = function(...)
        local t0 = os.clock()
        local res = orig_resolve(...)
        local dt_ms = (os.clock() - t0) * 1000.0
        if active_tracker then record_battle(active_tracker, res, dt_ms) end
        return res
    end
    local ok, err = pcall(fn)
    shop.new = orig_shop_new
    shop.advance_round = orig_advance_round
    shop.finish_turn = orig_finish_turn
    shop.add_food_offer = orig_add_food_offer
    shop.apply_action = orig_apply_action
    engine.resolve = orig_resolve
    active_tracker = nil
    assert(ok, err)
end

local function drive_bot_via_room(room, player, style, tracker)
    local seat = room.seats[room.players[player]]
    local store = seat.store
    local seq = seat.sequence
    local function send(action, command)
        seq = seq + 1
        local ok, reason = room:request(player, {
            round = room.round, sequence = seq, action = action, command = command,
        })
        if not ok then
            tracker.illegal_actions = tracker.illegal_actions + 1
            error(("room:request illegal (%s): %s"):format(tostring(action), tostring(reason)))
        end
        return ok
    end
    local proxy = setmetatable({
        apply_action = function(_, action, ...)
            local cmd = {action = action}
            for idx, key in ipairs(CMD_FIELDS[action]) do cmd[key] = select(idx, ...) end
            return send("shop", cmd)
        end,
        freeze = function(_, kind, offer, frozen)
            return send("shop", {action = "freeze", kind = kind, offer = offer, frozen = frozen})
        end,
        move = function(_, from, to)
            return send("shop", {action = "move", from = from, to = to})
        end,
        finish_turn = function() return store.team end,
    }, {__index = store})
    assert(bot.play_turn(proxy, style))
    local team_snap = shop.copy(store.team)
    send("ready")
    return team_snap
end

local function drive_bot_on_run(game, style)
    local store = game.shop
    local proxy = setmetatable({
        apply_action = function(_, action, ...) return game:shop_action(action, ...) end,
        freeze = function(_, ...) return game:shop_action("freeze", ...) end,
        move = function(_, ...) return game:shop_action("move", ...) end,
        finish_turn = function() return store.team end,
    }, {__index = store})
    assert(bot.play_turn(proxy, style))
    return shop.copy(store.team)
end

-- =========================================================================
-- Counterfactual Pivot-Capable Probe Policy (strictly read-only in audit script)
-- =========================================================================
local PILL_TARGETS = {ant = 7, flamingo = 8, spider = 6, turtle = 12, mammoth = 14, sheep = 6}
local PERK_RANK = {
    honey = 2, meat_bone = 4, cake = 3, garlic = 6, bread = 5,
    chili = 7, mushroom = 8, steak = 9, melon = 10, peanut = 11, coconut = 12,
}
local SELL_TRIGGERS = {pig = 4, duck = 3, beaver = 3, pigeon = 4}
local BACKLINE_ROLES = {
    horse = -90, turkey = -95, fly = -95, shark = -80, snake = -70,
    giraffe = -60, monkey = -65, penguin = -65, swan = -55, parrot = -85,
    tiger = -98, kangaroo = -40, badger = -75,
}
local FRONTLINE_ROLES = {
    scorpion = 85, hippo = 35, boar = 45, gorilla = 40, elephant = 30,
    camel = 25, ox = 25, deer = 30, turtle = 25, whale = 20, rhino = 35,
}

local function pivot_play_turn(store, apply_fn)
    local data = store.catalog
    local function act(name, ...)
        local ok, reason = apply_fn(name, ...)
        assert(ok, "pivot_probe illegal action " .. tostring(name) .. ": " .. tostring(reason))
        return true
    end
    for _ = 1, 28 do
        local team = store.team
        local count = board.count(team)
        local best, action, a, b, c = 0
        local function consider(score, name, x, y, z)
            if score > best then best, action, a, b, c = score, name, x, y, z end
        end
        for shelf_i, shelf in ipairs({store.rewards, store.pets}) do
            local is_rw = shelf_i == 1
            for slot, offer in ipairs(shelf) do
                if offer and store.gold >= offer.cost then
                    local def = data.pet_by_id[offer.id]
                    local stat_v = def.attack + def.health + store.shop_buff_atk + store.shop_buff_hp
                    local tier_v = def.tier * 5 + (is_rw and 8 or 0)
                    if count < team_size then
                        consider(42 + stat_v + tier_v, "buy", slot, nil, is_rw)
                    end
                    for idx, pet in next_slot, team, 0 do
                        if pet.id == def.id and pet.level < 3 then
                            local lv_bonus = (pet.xp == 1 or pet.xp == 4) and 14 or 4
                            consider(44 + tier_v + pet.xp * 2 + lv_bonus, "combine", slot, idx, is_rw)
                        end
                    end
                end
            end
        end
        for i, pet in next_slot, team, 0 do
            for j, target in next_slot, team, 0 do
                if i ~= j and pet.id == target.id and target.level < 3 then
                    consider(55 + target.xp, "merge", i, j)
                end
            end
        end
        if count == team_size then
            local worst_i, worst_score = nil, math.huge
            for idx, pet in next_slot, team, 0 do
                local def = data.pet_by_id[pet.id] or data.token_by_id[pet.id]
                local p_tier = def and def.tier or 1
                local keep_score = pet.attack + pet.health + p_tier * 6 + (pet.level - 1) * 14
                    + (pet.perk and (PERK_RANK[pet.perk] or 2) or 0)
                    - (SELL_TRIGGERS[pet.id] or 0) * 3
                if keep_score < worst_score then worst_score, worst_i = keep_score, idx end
            end
            if worst_i then
                local victim = team[worst_i]
                local vdef = data.pet_by_id[victim.id] or data.token_by_id[victim.id]
                local v_tier = vdef and vdef.tier or 1
                local refund = victim.level + (victim.cake_bonus or 0) + (victim.id == "pig" and victim.level or 0)
                local best_cand_score = -1
                for shelf_i, shelf in ipairs({store.rewards, store.pets}) do
                    for _, offer in ipairs(shelf) do
                        if offer and (store.gold + refund) >= offer.cost then
                            local def = data.pet_by_id[offer.id]
                            if def and def.tier >= v_tier + 2 and store.round >= 3 then
                                local c_score = def.attack + def.health + def.tier * 7 + (shelf_i == 1 and 8 or 0)
                                if c_score > best_cand_score then best_cand_score = c_score end
                            end
                        end
                    end
                end
                if best_cand_score > worst_score + 4 then
                    consider(46 + (best_cand_score - worst_score), "sell", worst_i)
                elseif SELL_TRIGGERS[victim.id] and store.round >= 3 and victim.level == 1
                    and victim.attack + victim.health <= 8 and (store.gold + refund) >= 3 then
                    consider(36 + SELL_TRIGGERS[victim.id], "sell", worst_i)
                end
            end
        end
        for slot, offer in ipairs(store.foods) do
            if offer and store.gold >= offer.cost then
                local food = data.food_by_id[offer.id]
                if offer.id == "canned_food" then
                    consider(store.round <= 11 and 35 or 18, "feed", slot)
                elseif offer.id == "salad_bowl" or offer.id == "sushi" or offer.id == "pizza" then
                    if count > 0 then
                        local mult = offer.id == "sushi" and 3 or 2
                        local total_val = mult * ((food.attack or 0) + (food.health or 0))
                        consider(28 + total_val * 2 - offer.cost, "feed", slot)
                    end
                elseif offer.id == "sleeping_pill" then
                    if count >= 2 then
                        for idx, pet in next_slot, team, 0 do
                            local pv = PILL_TARGETS[pet.id]
                            if pv and pet.attack + pet.health <= 14 then
                                consider(34 + pv, "feed", slot, idx)
                            end
                        end
                    end
                else
                    for idx, pet in next_slot, team, 0 do
                        local f_val = 0
                        if food.xp then
                            if pet.level < 3 then
                                f_val = (pet.xp == 1 or pet.xp == 4) and 16 or 9
                            end
                        elseif food.perk then
                            local new_r = PERK_RANK[food.perk] or 2
                            local old_r = pet.perk and (PERK_RANK[pet.perk] or 0) or 0
                            if new_r > old_r + 1 then f_val = (new_r - old_r) * 2.5 end
                        else
                            local raw = (food.attack or 0) + (food.health or 0)
                            f_val = food.temp and (raw * 0.6) or (raw * 2.2)
                        end
                        if f_val > 0 then
                            local unit_bonus = math.min(12, (pet.attack + pet.health) * 0.15)
                            consider(24 + f_val + unit_bonus - offer.cost, "feed", slot, idx)
                        end
                    end
                end
            end
        end
        if not action and store.gold >= (count == 0 and 1 or 4) then action = "reroll" end
        if not action then break end
        act(action, a, b, c)
    end
    for slot, offer in ipairs(store.foods) do
        if offer and not offer.frozen and offer.cost > store.gold then
            if offer.id == "melon" or offer.id == "steak" or offer.id == "chocolate" or offer.id == "pizza" then
                act("freeze", "food", slot, true)
                break
            end
        end
    end
    local team = store.team
    local function pos_score(pet)
        local role = BACKLINE_ROLES[pet.id] or FRONTLINE_ROLES[pet.id] or 0
        return pet.attack + pet.health + role
    end
    for i, pet in next_slot, team, 0 do
        local best_j, best_pet = i, pet
        for j, candidate in next_slot, team, i do
            if pos_score(candidate) > pos_score(best_pet) then best_j, best_pet = j, candidate end
        end
        if best_j ~= i then act("move", i, best_j) end
    end
    return team
end

-- =========================================================================
-- 1. Arena Audit: 64 runs (16 per archetype) using real mp.new_ghost_pool
-- =========================================================================
local function run_arena_audit(runs_count, tracker)
    local per_style = {}
    for _, s in ipairs(STYLES) do
        per_style[s] = {runs = 0, wins = 0, perfect = 0, total_wins = 0, total_rounds = 0, total_lives = 0}
    end
    local total_wins, total_rounds = 0, 0
    for seed = 1, runs_count do
        local style = STYLES[(seed - 1) % #STYLES + 1]
        local ghost_pool = mp.new_ghost_pool(seed + 10000, catalog)
        local orig_match = ghost_pool.match
        ghost_pool.match = function(self, round, rng_or_seed, exclude)
            local prev = track_shop
            track_shop = false
            local team, meta = orig_match(self, round, rng_or_seed, exclude)
            track_shop = prev
            return team, meta
        end
        -- Ignore run.new's unused internal self.bot shop while tracking player's shop
        track_shop = false
        local game = run.new(seed, catalog, engine, {ghosts = ghost_pool, damage_mode = "flat"})
        track_shop = true
        tracker.ignored_stores[game.bot] = true
        check_shop_invariants(tracker, game.shop)
        record_unfrozen_offers(tracker, game.shop, true)
        tracker.start_gold_by_store[game.shop] = game.shop.gold
        local final_team
        while game.phase ~= "ended" do
            assert(game.shop.round <= 60, "Arena exceeded round safety limit")
            final_team = drive_bot_on_run(game, style)
            assert(game:submit() and game:settle())
            if game.phase ~= "ended" then assert(game:advance()) end
        end
        local won = game.wins == 10
        local st = per_style[style]
        st.runs = st.runs + 1
        if won then
            st.wins = st.wins + 1
            total_wins = total_wins + 1
            record_winner_team(tracker, final_team)
            if game.lives == 5 then st.perfect = st.perfect + 1 end
        end
        st.total_wins = st.total_wins + game.wins
        st.total_rounds = st.total_rounds + game.shop.round
        st.total_lives = st.total_lives + game.lives
        total_rounds = total_rounds + game.shop.round
        digest_val(tracker, {"arena", seed, style, game.wins, game.lives, game.shop.round, game.final})
    end
    return {runs = runs_count, wins = total_wins, avg_rounds = avg(total_rounds, runs_count), by_style = per_style}
end

local function run_raw_arena_diagnostic(runs_count)
    local wins, rounds = 0, 0
    for seed = 1, runs_count do
        local style = STYLES[(seed - 1) % #STYLES + 1]
        local game = run.new(seed, catalog, engine)
        while game.phase ~= "ended" do
            drive_bot_on_run(game, style)
            assert(game:submit() and game:settle())
            if game.phase ~= "ended" then assert(game:advance()) end
        end
        if game.wins == 10 then wins = wins + 1 end
        rounds = rounds + game.shop.round
    end
    return {runs = runs_count, wins = wins, win_rate = pct(wins, runs_count), avg_rounds = avg(rounds, runs_count)}
end

-- =========================================================================
-- 2. Friend 1v1 Duel Audit: 32 matches (4x4 full matrix x 2 seeds)
-- =========================================================================
local function run_duel_audit(tracker)
    local matrix, summary = {}, {}
    for _, a in ipairs(STYLES) do
        matrix[a] = {}
        summary[a] = {matches = 0, wins = 0, losses = 0, non_mirror_matches = 0, non_mirror_wins = 0, rounds = 0}
        for _, b in ipairs(STYLES) do matrix[a][b] = {wins = 0, losses = 0, matches = 0} end
    end
    local total_matches, total_rounds, round_limits, seat1_wins = 0, 0, 0, 0
    local seed_base = 2000
    for i, left_style in ipairs(STYLES) do
        for j, right_style in ipairs(STYLES) do
            for rep = 1, 2 do
                local seed = seed_base + (i - 1) * 16 + (j - 1) * 4 + rep
                local room = mp.new_room(seed, {seats = 2, starting_lives = 5, catalog = catalog})
                assert(room:join("p1") == 1)
                assert(room:join("p2") == 2)
                assert(room:start())
                local teams = {}
                while room.phase ~= "ended" do
                    teams[1] = drive_bot_via_room(room, "p1", left_style, tracker)
                    teams[2] = drive_bot_via_room(room, "p2", right_style, tracker)
                    if room.phase ~= "ended" then assert(room:advance()) end
                end
                local pub = room:public_snapshot()
                total_matches = total_matches + 1
                total_rounds = total_rounds + pub.round
                if pub.reason == "round_limit" then
                    round_limits = round_limits + 1
                    tracker.fuses.room_round_limit = tracker.fuses.room_round_limit + 1
                end
                local winner_seat = pub.winner
                if winner_seat == 1 then seat1_wins = seat1_wins + 1 end
                record_winner_team(tracker, teams[winner_seat])
                local left_won = winner_seat == 1
                local is_mirror = left_style == right_style
                matrix[left_style][right_style].matches = matrix[left_style][right_style].matches + 1
                summary[left_style].matches = summary[left_style].matches + 1
                summary[right_style].matches = summary[right_style].matches + 1
                summary[left_style].rounds = summary[left_style].rounds + pub.round
                summary[right_style].rounds = summary[right_style].rounds + pub.round
                if not is_mirror then
                    summary[left_style].non_mirror_matches = summary[left_style].non_mirror_matches + 1
                    summary[right_style].non_mirror_matches = summary[right_style].non_mirror_matches + 1
                end
                if left_won then
                    matrix[left_style][right_style].wins = matrix[left_style][right_style].wins + 1
                    summary[left_style].wins = summary[left_style].wins + 1
                    summary[right_style].losses = summary[right_style].losses + 1
                    if not is_mirror then summary[left_style].non_mirror_wins = summary[left_style].non_mirror_wins + 1 end
                else
                    matrix[left_style][right_style].losses = matrix[left_style][right_style].losses + 1
                    summary[right_style].wins = summary[right_style].wins + 1
                    summary[left_style].losses = summary[left_style].losses + 1
                    if not is_mirror then summary[right_style].non_mirror_wins = summary[right_style].non_mirror_wins + 1 end
                end
                digest_val(tracker, {"duel", seed, left_style, right_style, winner_seat, pub.round, pub.reason})
            end
        end
    end
    return {
        matches = total_matches, avg_rounds = avg(total_rounds, total_matches),
        round_limits = round_limits, seat1_wins = seat1_wins,
        matrix = matrix, by_style = summary,
    }
end

-- =========================================================================
-- 3. 8-Player Battle Royale Audit: 24 rooms (192 seats, 48 per archetype)
-- =========================================================================
local function run_room_audit(rooms_count, tracker)
    local by_style = {}
    for _, s in ipairs(STYLES) do
        by_style[s] = {seats = 0, first = 0, top4 = 0, place_sum = 0, wins_sum = 0, elim_round_sum = 0}
    end
    local total_rounds, round_limits = 0, 0
    for idx = 1, rooms_count do
        local seed = 5000 + idx
        local room = mp.new_room(seed, {seats = 8, starting_lives = 5, catalog = catalog})
        assert(room:join("human_1") == 1)
        assert(room:start())
        local elim_round, last_teams = {}, {}
        while room.phase ~= "ended" do
            for s_i = 2, 8 do
                local seat = room.seats[s_i]
                if seat.active and seat.team then last_teams[s_i] = shop.copy(seat.team) end
            end
            if room.seats[1].active then
                last_teams[1] = drive_bot_via_room(room, "human_1", STYLES[1], tracker)
            end
            local pub = room:public_snapshot()
            for _, s in ipairs(pub.seats) do
                if not s.active and not elim_round[s.seat] then elim_round[s.seat] = pub.round end
            end
            if room.phase ~= "ended" then assert(room:advance()) end
        end
        local pub = room:public_snapshot()
        total_rounds = total_rounds + pub.round
        if pub.reason == "round_limit" then
            round_limits = round_limits + 1
            tracker.fuses.room_round_limit = tracker.fuses.room_round_limit + 1
        end
        record_winner_team(tracker, last_teams[pub.winner])
        local places_seen = {}
        for _, s in ipairs(pub.seats) do
            assert(s.place and s.place >= 1 and s.place <= 8 and not places_seen[s.place], "invalid room ranking")
            places_seen[s.place] = true
            local style = STYLES[(s.seat - 1) % #STYLES + 1]
            local st = by_style[style]
            st.seats = st.seats + 1
            if s.place == 1 then st.first = st.first + 1 end
            if s.place <= 4 then st.top4 = st.top4 + 1 end
            st.place_sum = st.place_sum + s.place
            st.wins_sum = st.wins_sum + s.wins
            st.elim_round_sum = st.elim_round_sum + (elim_round[s.seat] or pub.round)
        end
        digest_val(tracker, {"room", seed, pub.round, pub.winner, pub.reason})
    end
    return {
        rooms = rooms_count, total_seats = rooms_count * 8,
        avg_rounds = avg(total_rounds, rooms_count), round_limits = round_limits,
        by_style = by_style,
    }
end

-- =========================================================================
-- 4. Counterfactual Pivot-Capable Probe (16 Arena + 16 1v1 vs standard bots)
-- =========================================================================
local function run_pivot_probe()
    local probe_tracker = new_tracker()
    local arena_wins, arena_rounds, arena_perfect = 0, 0, 0
    local vs_std = {}
    for _, s in ipairs(STYLES) do vs_std[s] = {matches = 0, wins = 0} end
    with_hooks(probe_tracker, function()
        for seed = 1, 16 do
            local ghost_pool = mp.new_ghost_pool(seed + 30000, catalog)
            local orig_match = ghost_pool.match
            ghost_pool.match = function(self, round, rng_or_seed, exclude)
                local prev = track_shop
                track_shop = false
                local team, meta = orig_match(self, round, rng_or_seed, exclude)
                track_shop = prev
                return team, meta
            end
            track_shop = false
            local game = run.new(seed + 100, catalog, engine, {ghosts = ghost_pool, damage_mode = "flat"})
            track_shop = true
            probe_tracker.ignored_stores[game.bot] = true
            check_shop_invariants(probe_tracker, game.shop)
            record_unfrozen_offers(probe_tracker, game.shop, true)
            probe_tracker.start_gold_by_store[game.shop] = game.shop.gold
            local final_team
            while game.phase ~= "ended" do
                final_team = pivot_play_turn(game.shop, function(...) return game:shop_action(...) end)
                assert(game:submit() and game:settle())
                if game.phase ~= "ended" then assert(game:advance()) end
            end
            if game.wins == 10 then
                arena_wins = arena_wins + 1
                if game.lives == 5 then arena_perfect = arena_perfect + 1 end
                record_winner_team(probe_tracker, final_team)
            end
            arena_rounds = arena_rounds + game.shop.round
        end
        for idx, opp_style in ipairs(STYLES) do
            for rep = 1, 4 do
                local seed = 8000 + idx * 10 + rep
                track_shop = false
                local room = mp.new_room(seed, {seats = 2, starting_lives = 5, catalog = catalog})
                assert(room:join("pivot") == 1)
                assert(room:join("std") == 2)
                assert(room:start())
                track_shop = true
                probe_tracker.ignored_stores[room.seats[2].store] = true
                check_shop_invariants(probe_tracker, room.seats[1].store)
                record_unfrozen_offers(probe_tracker, room.seats[1].store, true)
                probe_tracker.start_gold_by_store[room.seats[1].store] = room.seats[1].store.gold
                while room.phase ~= "ended" do
                    local seat1 = room.seats[1]
                    if seat1.active then
                        local seq = seat1.sequence
                        local function send(action, command)
                            seq = seq + 1
                            return room:request("pivot", {round = room.round, sequence = seq, action = action, command = command})
                        end
                        pivot_play_turn(seat1.store, function(action, ...)
                            local cmd = {action = action}
                            for k_i, key in ipairs(CMD_FIELDS[action]) do cmd[key] = select(k_i, ...) end
                            return send("shop", cmd)
                        end)
                        assert(send("ready"))
                    end
                    drive_bot_via_room(room, "std", opp_style, probe_tracker)
                    if room.phase ~= "ended" then assert(room:advance()) end
                end
                local pub = room:public_snapshot()
                vs_std[opp_style].matches = vs_std[opp_style].matches + 1
                if pub.winner == 1 then vs_std[opp_style].wins = vs_std[opp_style].wins + 1 end
            end
        end
    end)
    return {
        tracker = probe_tracker,
        arena = {runs = 16, wins = arena_wins, perfect = arena_perfect, avg_rounds = avg(arena_rounds, 16)},
        vs_standard_1v1 = vs_std,
    }
end

local function summarize_coverage(tracker)
    local tier_cov = {}
    for t = 1, 6 do tier_cov[t] = {total = 10, offered = 0, bought = 0, battle = 0, winner = 0, zero_bought = {}} end
    local regular_bought, regular_battle, regular_winner = 0, 0, 0
    local pet_ranking = {}
    for _, def in ipairs(catalog.regular_pets) do
        local off = tracker.nodes.offered_pets[def.id] or 0
        local bgt = tracker.nodes.bought_pets[def.id] or 0
        local bat = tracker.nodes.battle_pets[def.id] or 0
        local win = tracker.nodes.winner_pets[def.id] or 0
        local tc = tier_cov[def.tier]
        if off > 0 then tc.offered = tc.offered + 1 end
        if bgt > 0 then tc.bought = tc.bought + 1; regular_bought = regular_bought + 1
        else tc.zero_bought[#tc.zero_bought + 1] = def.id end
        if bat > 0 then tc.battle = tc.battle + 1; regular_battle = regular_battle + 1 end
        if win > 0 then tc.winner = tc.winner + 1; regular_winner = regular_winner + 1 end
        pet_ranking[#pet_ranking + 1] = {
            id = def.id, name = def.name, tier = def.tier,
            offered = off, bought = bgt, battle = bat, winner = win,
        }
    end
    table.sort(pet_ranking, function(a, b)
        if a.battle ~= b.battle then return a.battle > b.battle end
        return a.id < b.id
    end)
    local reg_foods_bought, gen_foods_bought = 0, 0
    local zero_reg_foods, zero_gen_foods = {}, {}
    local food_ranking = {}
    for _, def in ipairs(catalog.foods) do
        local off = tracker.nodes.offered_foods[def.id] or 0
        local bgt = tracker.nodes.bought_foods[def.id] or 0
        if def.generated then
            if bgt > 0 then gen_foods_bought = gen_foods_bought + 1
            else zero_gen_foods[#zero_gen_foods + 1] = def.id end
        else
            if bgt > 0 then reg_foods_bought = reg_foods_bought + 1
            else zero_reg_foods[#zero_reg_foods + 1] = def.id end
        end
        food_ranking[#food_ranking + 1] = {
            id = def.id, name = def.name, tier = def.tier, generated = def.generated == true,
            offered = off, bought = bgt,
        }
    end
    table.sort(food_ranking, function(a, b)
        if a.bought ~= b.bought then return a.bought > b.bought end
        return a.id < b.id
    end)
    local tokens_seen, zero_tokens = 0, {}
    for _, def in ipairs(catalog.tokens) do
        if (tracker.nodes.tokens[def.id] or 0) > 0 then tokens_seen = tokens_seen + 1
        else zero_tokens[#zero_tokens + 1] = def.id end
    end
    local perks_seen, zero_perks = 0, {}
    for _, def in ipairs(catalog.perks) do
        if (tracker.nodes.perks[def.id] or 0) > 0 then perks_seen = perks_seen + 1
        else zero_perks[#zero_perks + 1] = def.id end
    end
    local sloth_offered = tracker.nodes.offered_pets.sloth or 0
    local sloth_bought = tracker.nodes.bought_pets.sloth or 0
    local total_active = regular_battle + (sloth_bought > 0 and 1 or 0) + tokens_seen
        + reg_foods_bought + gen_foods_bought + perks_seen
    return {
        regular_pets = {total = 60, bought = regular_bought, battle = regular_battle, winner = regular_winner},
        sloth = {offered = sloth_offered, bought = sloth_bought},
        tokens = {total = 7, seen = tokens_seen, missing = zero_tokens},
        regular_foods = {total = 18, bought = reg_foods_bought, missing = zero_reg_foods},
        generated_foods = {total = 9, bought = gen_foods_bought, missing = zero_gen_foods},
        perks = {total = 11, seen = perks_seen, missing = zero_perks},
        total_106_real_active = total_active,
        by_tier = tier_cov,
        pet_ranking = pet_ranking,
        food_ranking = food_ranking,
    }
end

-- =========================================================================
-- Execute Full Audit
-- =========================================================================
local mode_json = false
local mode_deterministic = false
for _, a in ipairs(arg) do
    if a == "--json" then mode_json = true
    elseif a == "--deterministic" then mode_deterministic = true end
end

local t_start = os.clock()
local tracker = new_tracker()
local arena_res, duel_res, room_res
with_hooks(tracker, function()
    arena_res = run_arena_audit(64, tracker)
    duel_res = run_duel_audit(tracker)
    room_res = run_room_audit(24, tracker)
end)
local raw_diag = run_raw_arena_diagnostic(16)
local pivot_res = run_pivot_probe()
local wall_sec = os.clock() - t_start

local cov = summarize_coverage(tracker)
local pivot_cov = summarize_coverage(pivot_res.tracker)

digest_val(tracker, {
    tracker.actions, tracker.rewards, tracker.levels, tracker.economy,
    tracker.fuses, tracker.invariants, tracker.illegal_actions,
    cov.total_106_real_active, cov.nodes,
    pivot_res.arena.wins, pivot_cov.total_106_real_active,
})
local digest_hex = string.format("%08x", tracker.hash)

local report = {
    runtime = mode_deterministic and "DETERMINISTIC" or _VERSION,
    digest = digest_hex,
    wall_seconds = mode_deterministic and 0 or wall_sec,
    fuses = tracker.fuses,
    invariants = tracker.invariants,
    illegal_actions = tracker.illegal_actions,
    battles = {
        count = tracker.battles.count,
        avg_ms = mode_deterministic and 0 or avg(tracker.battles.sum_ms, tracker.battles.count),
        max_ms = mode_deterministic and 0 or tracker.battles.max_ms,
        avg_strikes = avg(tracker.battles.sum_strikes, tracker.battles.count),
        max_strikes = tracker.battles.max_strikes,
        avg_triggers = avg(tracker.battles.sum_triggers, tracker.battles.count),
        max_triggers = tracker.battles.max_triggers,
        avg_events = avg(tracker.battles.sum_events, tracker.battles.count),
    },
    arena_64 = arena_res,
    raw_arena_diag_16 = raw_diag,
    duel_32 = duel_res,
    room_24 = room_res,
    economy = {
        turns = tracker.economy.turns,
        avg_start_gold = avg(tracker.economy.start_gold, tracker.economy.turns),
        avg_end_gold = avg(tracker.economy.end_gold, tracker.economy.turns),
        utilization_pct = pct(tracker.economy.start_gold - tracker.economy.end_gold, tracker.economy.start_gold),
        total_spent_gold = tracker.economy.spent_gold,
        total_sold_gold = tracker.economy.sold_gold,
        actions = tracker.actions,
        rewards = tracker.rewards,
        levels = tracker.levels,
        milestones = tracker.milestones,
    },
    coverage_106 = cov,
    pivot_probe = {
        arena_16 = pivot_res.arena,
        vs_standard_1v1 = pivot_res.vs_standard_1v1,
        illegal_actions = pivot_res.tracker.illegal_actions,
        fuses = pivot_res.tracker.fuses,
        actions = pivot_res.tracker.actions,
        rewards = pivot_res.tracker.rewards,
        economy_utilization_pct = pct(pivot_res.tracker.economy.start_gold - pivot_res.tracker.economy.end_gold,
            pivot_res.tracker.economy.start_gold),
        coverage_106 = {
            regular_pets = pivot_cov.regular_pets,
            tokens = pivot_cov.tokens,
            regular_foods = pivot_cov.regular_foods,
            generated_foods = pivot_cov.generated_foods,
            perks = pivot_cov.perks,
            total_106_real_active = pivot_cov.total_106_real_active,
            by_tier = pivot_cov.by_tier,
        },
        milestones = pivot_res.tracker.milestones,
    },
}

if mode_json then
    print(json_encode(report))
    return
end

local function pf(fmt, ...) print(string.format(fmt, ...)) end

pf("=== Turtle Pack Balance & Gameplay Audit (%s) ===", report.runtime)
pf("Digest: %s | IllegalActions: %d | Fuses: trigger=%d strike=%d other=%d room_round_limit=%d",
    digest_hex, tracker.illegal_actions,
    tracker.fuses.trigger_limit, tracker.fuses.strike_limit, tracker.fuses.other, tracker.fuses.room_round_limit)
pf("Invariants: stat_oob=%d team_oob=%d gold_neg=%d tier_oob=%d slot_oob=%d",
    tracker.invariants.stat_oob, tracker.invariants.team_oob, tracker.invariants.gold_neg,
    tracker.invariants.tier_oob, tracker.invariants.slot_oob)
if not mode_deterministic then
    pf("Battles: %d | avg=%.3fms max=%.3fms | avg_strikes=%.2f max=%d | avg_triggers=%.2f max=%d | wall=%.2fs",
        tracker.battles.count, report.battles.avg_ms, report.battles.max_ms,
        report.battles.avg_strikes, report.battles.max_strikes,
        report.battles.avg_triggers, report.battles.max_triggers, wall_sec)
else
    pf("Battles: %d | avg_strikes=%.2f max=%d | avg_triggers=%.2f max=%d",
        tracker.battles.count, report.battles.avg_strikes, report.battles.max_strikes,
        report.battles.avg_triggers, report.battles.max_triggers)
end

print("\n-- 1. Arena (64 runs, real mp.new_ghost_pool) --")
pf("Overall: %d/%d wins (%.1f%%), avg_rounds=%.2f",
    arena_res.wins, arena_res.runs, pct(arena_res.wins, arena_res.runs), arena_res.avg_rounds)
for _, s in ipairs(STYLES) do
    local st = arena_res.by_style[s]
    pf("  %-10s %2d/%2d wins (%5.1f%%) | perfect=%d | avg_wins=%.2f | avg_rounds=%.2f | avg_lives=%.2f",
        s, st.wins, st.runs, pct(st.wins, st.runs), st.perfect,
        avg(st.total_wins, st.runs), avg(st.total_rounds, st.runs), avg(st.total_lives, st.runs))
end
pf("  [Diag] Raw run.new (no ghost_pool, 16 runs): %d/%d wins (%.1f%%), avg_rounds=%.2f",
    raw_diag.wins, raw_diag.runs, raw_diag.win_rate, raw_diag.avg_rounds)

print("\n-- 2. Friend 1v1 Duel (32 matches, 4x4 matrix x 2 seeds) --")
pf("Overall: %d matches, avg_rounds=%.2f, round_limits=%d, seat1_wins=%d/%d (%.1f%%)",
    duel_res.matches, duel_res.avg_rounds, duel_res.round_limits,
    duel_res.seat1_wins, duel_res.matches, pct(duel_res.seat1_wins, duel_res.matches))
for _, s in ipairs(STYLES) do
    local st = duel_res.by_style[s]
    local row = {}
    for _, o in ipairs(STYLES) do
        local cell = duel_res.matrix[s][o]
        row[#row + 1] = string.format("%s:%d/%d", o:sub(1, 3), cell.wins, cell.matches)
    end
    pf("  %-10s all=%2d/%2d (%5.1f%%) non_mirror=%2d/%2d (%5.1f%%) | vs [%s]",
        s, st.wins, st.matches, pct(st.wins, st.matches),
        st.non_mirror_wins, st.non_mirror_matches, pct(st.non_mirror_wins, st.non_mirror_matches),
        table.concat(row, " "))
end

print("\n-- 3. 8-Player Battle Royale (24 rooms, 192 seats, 48 per style) --")
pf("Overall: %d rooms, avg_rounds=%.2f, round_limits=%d", room_res.rooms, room_res.avg_rounds, room_res.round_limits)
for _, s in ipairs(STYLES) do
    local st = room_res.by_style[s]
    pf("  %-10s 1st=%2d/%2d (%5.1f%%) | Top4=%2d/%2d (%5.1f%%) | avg_place=%.2f | avg_wins=%.2f | avg_elim_r=%.2f",
        s, st.first, st.seats, pct(st.first, st.seats), st.top4, st.seats, pct(st.top4, st.seats),
        avg(st.place_sum, st.seats), avg(st.wins_sum, st.seats), avg(st.elim_round_sum, st.seats))
end

print("\n-- 4. Economy & Milestone Progression (All Tracked Seats) --")
pf("Turns=%d | avg_start_gold=%.2f | avg_end_gold=%.2f | utilization=%.1f%% | sold_gold=%d",
    tracker.economy.turns, report.economy.avg_start_gold, report.economy.avg_end_gold,
    report.economy.utilization_pct, tracker.economy.sold_gold)
pf("Actions: buy=%d combine=%d merge=%d sell=%d feed=%d reroll=%d freeze=%d move=%d",
    tracker.actions.buy, tracker.actions.combine, tracker.actions.merge, tracker.actions.sell,
    tracker.actions.feed, tracker.actions.reroll, tracker.actions.freeze, tracker.actions.move)
pf("LevelUps: Lv2=%d Lv3=%d | Rewards: generated=%d bought=%d combined=%d (take_rate=%.1f%%)",
    tracker.levels.lv2, tracker.levels.lv3, tracker.rewards.generated, tracker.rewards.bought,
    tracker.rewards.combined, pct(tracker.rewards.bought + tracker.rewards.combined, tracker.rewards.generated))
for _, r in ipairs(MILESTONES) do
    local m = tracker.milestones[r]
    pf("  R%-2d (n=%3d): size=%.2f | stats=%.1f | avg_tier=%.2f | Lv2+=%4.1f%% | Lv3=%4.1f%% | T4-6=%4.1f%% | perk=%4.1f%% | end_g=%.2f",
        r, m.samples, avg(m.team_size, m.samples), avg(m.stats_sum, m.samples), avg(m.tier_sum, m.units),
        pct(m.lv2_units, m.units), pct(m.lv3_units, m.units), pct(m.high_tier_units, m.units),
        pct(m.perk_units, m.units), avg(m.end_gold, m.samples))
end

print("\n-- 5. 106-Node Real Coverage (Standard Bot Games) --")
pf("Total Active Nodes: %d/106 | RegularPets battle=%d/60 bought=%d/60 winner=%d/60 | Sloth offered=%d bought=%d",
    cov.total_106_real_active, cov.regular_pets.battle, cov.regular_pets.bought, cov.regular_pets.winner,
    cov.sloth.offered, cov.sloth.bought)
pf("Tokens=%d/7 (missing: %s) | Perks=%d/11 (missing: %s)",
    cov.tokens.seen, #cov.tokens.missing > 0 and table.concat(cov.tokens.missing, ",") or "none",
    cov.perks.seen, #cov.perks.missing > 0 and table.concat(cov.perks.missing, ",") or "none")
pf("RegularFoods=%d/18 (missing: %s) | GeneratedFoods=%d/9 (missing: %s)",
    cov.regular_foods.bought, #cov.regular_foods.missing > 0 and table.concat(cov.regular_foods.missing, ",") or "none",
    cov.generated_foods.bought, #cov.generated_foods.missing > 0 and table.concat(cov.generated_foods.missing, ",") or "none")
for t = 1, 6 do
    local tc = cov.by_tier[t]
    pf("  Tier %d: offered=%2d/10 bought=%2d/10 battle=%2d/10 winner=%2d/10 zero_bought=[%s]",
        t, tc.offered, tc.bought, tc.battle, tc.winner, table.concat(tc.zero_bought, ","))
end
print("  Top 10 Most Played Pets (battle instances):")
for i = 1, math.min(10, #cov.pet_ranking) do
    local p = cov.pet_ranking[i]
    pf("    %2d. %-12s (T%d %-6s) battle=%4d bought=%4d offered=%4d winner=%3d",
        i, p.id, p.tier, p.name, p.battle, p.bought, p.offered, p.winner)
end
print("  Top 10 Most Bought Foods:")
for i = 1, math.min(10, #cov.food_ranking) do
    local f = cov.food_ranking[i]
    pf("    %2d. %-16s (T%d %s) bought=%4d offered=%4d (buy_rate=%4.1f%%)",
        i, f.id, f.tier, f.generated and "gen" or "reg", f.bought, f.offered, pct(f.bought, f.offered))
end

print("\n-- 6. Counterfactual Pivot-Capable Probe (Read-Only Diagnostic) --")
pf("Pivot Arena (16 runs vs standard ghost pool): %d/%d wins (%.1f%%), perfect=%d, avg_rounds=%.2f | illegal=%d",
    pivot_res.arena.wins, pivot_res.arena.runs, pct(pivot_res.arena.wins, pivot_res.arena.runs),
    pivot_res.arena.perfect, pivot_res.arena.avg_rounds, pivot_res.tracker.illegal_actions)
local vs_parts = {}
for _, s in ipairs(STYLES) do
    local v = pivot_res.vs_standard_1v1[s]
    vs_parts[#vs_parts + 1] = string.format("%s:%d/%d", s, v.wins, v.matches)
end
pf("Pivot vs Standard 1v1 (16 matches): %s", table.concat(vs_parts, " | "))
pf("Pivot Actions: buy=%d combine=%d merge=%d sell=%d feed=%d reroll=%d freeze=%d | Rewards take=%.1f%%",
    pivot_res.tracker.actions.buy, pivot_res.tracker.actions.combine, pivot_res.tracker.actions.merge,
    pivot_res.tracker.actions.sell, pivot_res.tracker.actions.feed, pivot_res.tracker.actions.reroll,
    pivot_res.tracker.actions.freeze,
    pct(pivot_res.tracker.rewards.bought + pivot_res.tracker.rewards.combined, pivot_res.tracker.rewards.generated))
pf("Pivot Coverage: %d/106 active | RegularPets bought=%d/60 battle=%d/60 | RegFoods=%d/18 | GenFoods=%d/9 | Tokens=%d/7 | Perks=%d/11",
    pivot_cov.total_106_real_active, pivot_cov.regular_pets.bought, pivot_cov.regular_pets.battle,
    pivot_cov.regular_foods.bought, pivot_cov.generated_foods.bought, pivot_cov.tokens.seen, pivot_cov.perks.seen)
for t = 1, 6 do
    local tc = pivot_cov.by_tier[t]
    pf("  Pivot Tier %d: bought=%2d/10 battle=%2d/10 winner=%2d/10", t, tc.bought, tc.battle, tc.winner)
end
local m11 = pivot_res.tracker.milestones[11]
pf("  Pivot R11 (n=%d): stats=%.1f avg_tier=%.2f T4-6=%.1f%% perk=%.1f%% end_g=%.2f",
    m11.samples, avg(m11.stats_sum, m11.samples), avg(m11.tier_sum, m11.units),
    pct(m11.high_tier_units, m11.units), pct(m11.perk_units, m11.units), avg(m11.end_gold, m11.samples))
