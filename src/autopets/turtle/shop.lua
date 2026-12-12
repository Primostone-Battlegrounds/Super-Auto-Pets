local rng = require("autopets.rng")
local Board = require("autopets.turtle.board")
local TEAM_SIZE = require("autopets.turtle.constants").TEAM_SIZE
local shop = {}
shop.__index = shop
local min, max = math.min, math.max
local thresholds = {0, 2, 5}
local function clamp(value) return max(1, min(50, value)) end
function shop.copy(value, sources)
    if type(value) ~= "table" then return value end
    local result = {}
    if sources then sources[result] = value end
    for key, field in pairs(value) do result[key] = type(field) == "table" and shop.copy(field, sources) or field end
    return result
end
local function at(list, index) return math.type(index) == "integer" and list[index] or nil end
local function live(self, unit) return unit and self.team[unit.slot] == unit end
local function sync(unit)
    unit.attack = clamp(unit.base_atk + unit.temp_atk)
    unit.health = clamp(unit.base_hp + unit.temp_hp)
    unit.max_health = unit.health
end
local function definition(self, id) return self.catalog.pet_by_id[id] or (self.catalog.token_by_id or {})[id] end
local function unit_from(self, def, opts)
    local level = opts.level or 1
    local unit = {id = def.id, uid = self.next_uid, side = "player", level = level, xp = opts.xp or thresholds[level],
        base_atk = clamp(opts.attack or def.attack), base_hp = clamp(opts.health or def.health),
        temp_atk = 0, temp_hp = 0, triggers_used = opts.triggers_used or 0,
        perk = opts.perk or def.default_perk or def.perk, cake_bonus = opts.cake_bonus or 0}
    self.next_uid = self.next_uid + 1
    sync(unit)
    return unit
end
function shop:allies(unit, include_self)
    local allies = {}
    for slot = 1, TEAM_SIZE do
        local ally = self.team[slot]
        if ally and (include_self or ally ~= unit) then allies[#allies + 1] = ally end
    end
    return allies
end
function shop:ahead(unit, n) return (Board.neighbor(self.team, unit.slot, -1, n)) end
function shop:behind(unit, n) return (Board.neighbor(self.team, unit.slot, 1, n)) end
function shop:random_allies(unit, n, exclude_self)
    local allies, selected = self:allies(unit, not exclude_self), {}
    if n >= #allies then return allies end
    for index = 1, n do selected[index] = table.remove(allies, self.rng:int(1, #allies)) end
    return selected
end
function shop:buff(unit, atk, hp, opts)
    if not live(self, unit) then return end
    if opts and opts.temp then
        unit.temp_atk = clamp(unit.attack + atk) - unit.base_atk
        unit.temp_hp = clamp(unit.health + hp) - unit.base_hp
    else
        unit.base_atk, unit.base_hp = clamp(unit.base_atk + atk), clamp(unit.base_hp + hp)
    end
    sync(unit)
end
function shop:add_gold(n) self.gold = self.gold + n end
function shop:add_shop_buff(atk, hp)
    self.shop_buff_atk, self.shop_buff_hp = self.shop_buff_atk + atk, self.shop_buff_hp + hp
    return true
end
local function offer(id, cost) return {id = id, cost = cost, base_cost = cost, frozen = false} end
local function food_cost(food) return food.cost or (food.id == "sleeping_pill" and 1 or 3) end
function shop:add_food_offer(id, opts)
    local def = self.catalog.food_by_id[id]
    if not def then return end
    local slot = 1
    while self.foods[slot] do slot = slot + 1 end
    self.foods[slot] = offer(id, opts and opts.cost or food_cost(def))
    return self.foods[slot]
end
function shop:discount_foods(amount)
    for _, food in ipairs(self.foods) do
        if food then food.cost = max(0, food.cost - amount) end
    end
end
function shop:emit(kind, payload) self.events[#self.events + 1] = {type = kind, payload = shop.copy(payload)} end
local function listens(trigger, kind)
    if type(trigger) ~= "table" then return trigger == kind end
    for _, name in ipairs(trigger) do if name == kind then return true end end
end
local function trigger(self, kind, candidates, payload, departed)
    local pending = {}
    payload = payload or {}
    payload.trigger = kind
    local attack, health = payload.attack, payload.health
    local limit = candidates and #candidates or TEAM_SIZE
    local units = candidates or self.team
    for index = 1, limit do
        local unit = units[index]
        if unit then
            local def = definition(self, unit.id)
            if def.shop_fn and listens(def.trigger, kind) then pending[#pending + 1] = unit end
        end
    end
    local root = self.trigger_count == nil
    if root then self.trigger_count = 0 end
    while #pending > 0 do
        local highest, tied = 0, {}
        for index, unit in ipairs(pending) do
            if departed or live(self, unit) then
                local ready = definition(self, unit.id).shop_ready
                if not ready or ready(self, unit, payload) then
                    local current = unit.attack
                    if current > highest then highest, tied = current, {} end
                    if current == highest then tied[#tied + 1] = index end
                end
            end
        end
        if #tied == 0 then break end
        local pick = #tied == 1 and tied[1] or tied[self.rng:int(1, #tied)]
        local unit = table.remove(pending, pick)
        self.trigger_count = self.trigger_count + 1
        if self.trigger_count > 256 then
            if root then self.trigger_count = nil end
            error("trigger_limit", 0)
        end
        definition(self, unit.id).shop_fn(self, unit, unit.level, payload)
        if kind == "before_food_apply" and (payload.attack ~= attack or payload.health ~= health) then break end
    end
    if root then self.trigger_count = nil end
end
local function event(unit) return {subject = unit, target = unit} end
function shop:add_xp(unit, amount)
    if not live(self, unit) then return end
    unit.xp = min(5, unit.xp + amount)
    while unit.level < 3 and unit.xp >= thresholds[unit.level + 1] do
        local old_level = unit.level
        unit.level = old_level + 1
        local pool = self.catalog.pets_at_tier(min(6, self.tier + 1))
        if #pool > 0 then
            local def = pool[self.rng:int(1, #pool)]
            self.rewards[#self.rewards + 1] = offer(def.id, self.reward_cost)
        end
        trigger(self, "level_up", {unit},
            {subject = unit, target = unit, old_level = old_level, new_level = unit.level})
    end
end
local function arrival(self, unit)
    trigger(self, "summoned", {unit}, event(unit))
    trigger(self, "friend_summoned", self:allies(unit), event(unit))
    return unit
end
function shop:summon_shop(id, position, opts)
    local def = definition(self, id)
    if not def or not Board.first_empty(self.team) then return end
    local anchor = self._faint_anchor
    if anchor then
        position = max(position or anchor.next_slot, anchor.next_slot)
        if live(self, anchor.before) then position = min(position, anchor.before.slot) end
    elseif not position then
        local _, rear = Board.neighbor(self.team, TEAM_SIZE + 1, -1)
        position = (rear or 0) + 1
    end
    local unit = unit_from(self, def, opts or {})
    local slot = Board.insert(self.team, position, unit)
    if anchor then
        anchor.first = anchor.first or unit
        anchor.next_slot = slot + 1
    end
    return arrival(self, unit)
end
local function discard_unfrozen(shelf, first)
    for slot = #shelf, first, -1 do
        if not shelf[slot] or not shelf[slot].frozen then table.remove(shelf, slot) end
    end
end
local function restock(random, shelf, count, pool, price, rare)
    for slot = 1, count do
        if not shelf[slot] or not shelf[slot].frozen then
            local def = rare and random:int(1, 10000) == 1 and rare or (#pool > 0 and pool[random:int(1, #pool)])
            shelf[slot], rare = def and offer(def.id, price(def)) or false, nil
        end
    end
end
local function pet_cost(pet) return pet.cost or 3 end
local function refresh(self)
    local round = self.round
    local pet_slots = round < 5 and 3 or round < 9 and 4 or 5
    restock(self.rng, self.pets, pet_slots, self.catalog.pets_for_tier(self.tier), pet_cost, self.catalog.pet_by_id.sloth)
    discard_unfrozen(self.foods, self.food_slots + 1)
    if round == 3 and self.food_slots == 1 then table.insert(self.foods, 2, false) end
    self.food_slots = round < 3 and 1 or 2
    restock(self.rng, self.foods, self.food_slots, self.catalog.foods_for_tier(self.tier), food_cost)
end
local function begin(self)
    self.round = self.round + 1
    self.tier = min(6, (self.round + 1) // 2)
    self.gold, self.events = 10, {}
    discard_unfrozen(self.rewards, 1)
    for slot = 1, TEAM_SIZE do
        local unit = self.team[slot]
        if unit then
            unit.temp_atk, unit.temp_hp, unit.triggers_used, unit.copied_id = 0, 0, 0, nil
            sync(unit)
        end
    end
    refresh(self)
    self.phase = "preparation"
    trigger(self, "start_of_turn")
    return true
end
function shop.new(seed, catalog, opts)
    opts = opts or {}
    local self = setmetatable({catalog = catalog or require("autopets.turtle.catalog"), rng = rng.new(seed),
        reward_cost = opts.reward_cost or 3, round = 0, next_uid = 1, food_slots = 0,
        team = {}, pets = {}, foods = {}, rewards = {}, shop_buff_atk = 0, shop_buff_hp = 0}, shop)
    begin(self)
    return self
end
function shop:snapshot(sources)
    local state = {rng_state = self.rng.state}
    for key, value in pairs(self) do
        if key ~= "catalog" and key ~= "rng" then state[key] = shop.copy(value, sources) end
    end
    return state
end
local function restore(value, sources)
    if type(value) ~= "table" then return value end
    local destination = sources[value]
    for key in pairs(destination) do destination[key] = nil end
    for key, field in pairs(value) do destination[key] = restore(field, sources) end
    return destination
end
local actions = {}
local function transact(self, action, ...)
    if self.trigger_count then return nil, "action_in_progress" end
    -- These commands validate before writing and cannot dispatch skills or consume RNG.
    if action == actions.move or action == actions.freeze then
        local result, reason = action(self, ...)
        return result, reason
    end
    local sources, metatable = {}, getmetatable(self)
    local before = self:snapshot(sources)
    self.trigger_count = 0
    local ok, result, reason, slots = pcall(action, self, ...)
    self.trigger_count = nil
    self._faint_anchor = nil
    if ok and result then
        if slots then return result, reason, slots end
        return result, reason
    end
    -- Offer identities back the active UI's stable offer IDs across a rollback.
    for key in pairs(self) do
        if key ~= "catalog" and key ~= "rng" and before[key] == nil then self[key] = nil end
    end
    for key, value in pairs(before) do
        if key ~= "rng_state" then self[key] = restore(value, sources) end
    end
    setmetatable(self, metatable)
    self.rng.state = before.rng_state
    if ok then return result, reason end
    if result == "trigger_limit" then return nil, result end
    error(result, 0)
end
function shop:finish_turn()
    if self.phase ~= "preparation" then return nil, "wrong_phase" end
    return transact(self, function(store)
        trigger(store, "end_of_turn")
        for slot = 1, TEAM_SIZE do
            local unit = store.team[slot]
            if unit then
                if unit.perk == "cake" then unit.cake_bonus = (unit.cake_bonus or 0) + 1
                elseif unit.perk == "bread" then store:buff(unit, 0, 7, {temp = true}) end
            end
        end
        store.phase = "battle"
        local team = shop.copy(store.team)
        for slot = 1, TEAM_SIZE do
            local unit = team[slot]
            if unit then unit.triggers_used = 0 end
        end
        return team
    end)
end
function shop:advance_round()
    if self.phase ~= "battle" then return nil, "wrong_phase" end
    return transact(self, begin)
end
local function grow(self, source, target)
    self:buff(target, max(source.base_atk - target.base_atk, 0) + 1,
        max(source.base_hp - target.base_hp, 0) + 1)
    target.temp_atk = min(50 - target.base_atk, max(source.temp_atk, target.temp_atk))
    target.temp_hp = min(50 - target.base_hp, max(source.temp_hp, target.temp_hp))
    target.perk = target.perk or source.perk
    sync(target)
end
local function offer_health(self, def, item)
    return clamp(def.health + self.shop_buff_hp + (item.health_bonus or 0))
end
local function purchase(self, index, position, reward, combine)
    if reward ~= nil and type(reward) ~= "boolean" then return nil, "invalid_reward" end
    local shelf = reward and self.rewards or self.pets
    local item = at(shelf, index)
    if not item then return nil, "missing_offer" end
    if self.gold < item.cost then return nil, "insufficient_gold" end
    if position == nil and not combine then position = Board.first_empty(self.team) end
    local valid = Board.valid_slot(position)
    local target = valid and self.team[position] or nil
    if combine then
        if not target or target.id ~= item.id then return nil, "invalid_merge" end
    elseif not valid or target then
        return nil, "invalid_position"
    end
    local def = definition(self, item.id)
    local atk = clamp(def.attack + self.shop_buff_atk)
    local hp = offer_health(self, def, item)
    if reward then table.remove(shelf, index) else shelf[index] = false end
    self.gold = self.gold - item.cost
    if combine then
        grow(self, {base_atk = atk, base_hp = hp, temp_atk = 0, temp_hp = 0}, target)
        self:add_xp(target, 1)
    else
        target = unit_from(self, def, {attack = atk, health = hp})
        self.team[position], target.slot = target, position
        arrival(self, target)
    end
    trigger(self, "buy", {target}, event(target))
    trigger(self, "friend_bought", self:allies(target), event(target))
    if def.tier == 1 then trigger(self, "buy_tier1_pet", self:allies(target), event(target)) end
    return true
end
function actions.buy(self, index, position, reward) return purchase(self, index, position, reward, false) end
function actions.combine(self, index, position, reward) return purchase(self, index, position, reward, true) end
function actions.merge(self, from, to)
    local source, target = at(self.team, from), at(self.team, to)
    if not source or not target or source == target or source.id ~= target.id then return nil, "invalid_merge" end
    self.team[from] = nil
    grow(self, source, target)
    self:add_xp(target, source.xp + 1)
    return true
end
function actions.sell(self, position)
    local unit = at(self.team, position)
    if not unit then return nil, "invalid_position" end
    self.team[position] = nil
    self.gold = self.gold + unit.level + (unit.cake_bonus or 0)
    trigger(self, "sell", {unit}, event(unit), true)
    trigger(self, "friend_sold", nil, event(unit))
    return true
end
function actions.move(self, from, to)
    local source = at(self.team, from)
    if not source or not Board.valid_slot(to) then return nil, "invalid_position" end
    if from == to then return true end
    local target = self.team[to]
    self.team[from], self.team[to], source.slot = target, source, to
    if target then target.slot = from end
    return true
end
function actions.freeze(self, kind, index, frozen)
    local shelf = kind == "pet" and self.pets or kind == "food" and self.foods or kind == "reward" and self.rewards
    local item = shelf and at(shelf, index)
    if not item or (frozen ~= nil and type(frozen) ~= "boolean") then return nil, "invalid_freeze" end
    if frozen == nil then frozen = not item.frozen end
    item.frozen = frozen
    return true
end
function actions.reroll(self)
    if self.gold < 1 then return nil, "insufficient_gold" end
    self.gold = self.gold - 1
    refresh(self)
    trigger(self, "roll")
    return true
end
local random_targets = {salad_bowl = 2, sushi = 3, pizza = 2}
local function remove_fainted(self, unit)
    self.team[unit.slot] = nil
    unit.health = 0
end
local function resolve_faint(self, unit, behind, survivors, position)
    local anchor = {next_slot = position or unit.slot}
    local prev_anchor = self._faint_anchor
    self._faint_anchor = anchor
    local summon_ability = definition(self, unit.id).faint_summon
    if not summon_ability then trigger(self, "faint", {unit}, event(unit), true) end
    trigger(self, "friend_ahead_faints", {behind}, event(unit))
    if summon_ability then trigger(self, "faint", {unit}, event(unit), true) end
    if unit.perk == "honey" then self:summon_shop("bee", anchor.next_slot) end
    if unit.perk == "mushroom" then
        self:summon_shop(unit.id, anchor.next_slot, {level = unit.level, xp = unit.xp, attack = 1, health = 1,
            triggers_used = unit.triggers_used})
    end
    local payload = event(unit)
    payload.fly_position = anchor.next_slot
    trigger(self, "friend_faints", survivors, payload)
    self._faint_anchor = prev_anchor
    return anchor
end
function shop:faint(unit)
    if not live(self, unit) then return end
    remove_fainted(self, unit)
    resolve_faint(self, unit, self:behind(unit), self:allies(unit))
end
function shop:damage_neighbors(unit, amount)
    local targets, fainted, followers = {self:ahead(unit), self:behind(unit)}, {}, {}
    -- Lock both neighbors and commit their hits before any faint can summon.
    for index = 1, 2 do
        local target = targets[index]
        if target then
            local remaining = target.health - amount
            if remaining <= 0 then
                -- Front-to-back hits still have the original rear neighbor here.
                -- Resolution rechecks that same listener, even if both hits kill.
                followers[#fainted + 1] = self:behind(target)
                remove_fainted(self, target)
                fainted[#fainted + 1] = target
            else
                target.temp_hp = remaining - target.base_hp
                sync(target)
            end
        end
    end
    local survivors = self:allies(nil)
    local parent, next_slot = self._faint_anchor, 1
    for index, target in ipairs(fainted) do
        local anchor = resolve_faint(self, target, followers[index], survivors, max(target.slot, next_slot))
        next_slot = anchor.next_slot
        -- The initiating pet's own perk follows the front group and precedes the rear group.
        if parent and target == targets[1] then
            parent.next_slot = max(parent.next_slot, next_slot)
        elseif parent and anchor.first then
            parent.before = anchor.first
        end
    end
end
-- Report the actual draw to the caller even when stats are capped. Only slot
-- numbers cross the transaction boundary, never live units or replay state.
local function feed_result(count, targets)
    if not count then return true end
    local slots = {}
    for i, target in ipairs(targets) do slots[i] = target.slot end
    return true, nil, slots
end
function actions.feed(self, index, position)
    local item = at(self.foods, index)
    if not item then return nil, "missing_offer" end
    if self.gold < item.cost then return nil, "insufficient_gold" end
    local food, unit = self.catalog.food_by_id[item.id], at(self.team, position)
    local canned, count = food.id == "canned_food", random_targets[food.id]
    if position ~= nil and not unit or not (canned or unit or count and Board.front(self.team)) then
        return nil, "invalid_position"
    end
    self.foods[index], self.gold = false, self.gold - item.cost
    local payload = {food = food, food_id = food.id, subject = unit, target = unit,
        attack = food.attack or 0, health = food.health or 0}
    if canned then return self:add_shop_buff(payload.attack, payload.health) end
    local targets = count and self:random_allies(nil, count) or {unit}
    if payload.attack ~= 0 or payload.health ~= 0 then trigger(self, "before_food_apply", nil, payload) end
    local xp = food.experience or food.xp or (food.id == "chocolate" and 1)
    for _, target in ipairs(targets) do
        self:buff(target, payload.attack, payload.health, {temp = food.temp})
        if food.perk then target.perk = food.perk end
        if xp then self:add_xp(target, xp) end
    end
    for _, target in ipairs(targets) do
        payload.subject, payload.target = target, target
        trigger(self, "eat_food", {target}, payload)
        trigger(self, "friend_eats_food", nil, payload)
        if food.id == "sleeping_pill" then self:faint(target) end
    end
    return feed_result(count, targets)
end
function shop:apply_action(name, ...)
    local action = actions[name]
    if self.phase ~= "preparation" or not action then return nil, "invalid_action" end
    return transact(self, action, ...)
end
for name in pairs(actions) do shop[name] = function(self, ...) return self:apply_action(name, ...) end end
return shop
