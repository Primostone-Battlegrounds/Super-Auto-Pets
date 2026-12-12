local C = require("autopets.turtle.constants")
local B = require("autopets.turtle.board")
local S = require("autopets.turtle.state")
local P = require("autopets.turtle.perks")
local Q = require("autopets.turtle.queue")
local rng = require("autopets.rng")
local engine, ctx = {}, {}
ctx.__index = ctx
local settle

local function context(s, pet)
    return setmetatable({state = s, pet = pet, rng = s.rng}, ctx)
end

local function select_team(self, side, excluded)
    local selected, team = {}, self.state.teams[side]
    for i = 1, C.TEAM_SIZE do
        local unit = team[i]
        if unit and unit ~= excluded and unit.health > 0 then selected[#selected + 1] = unit end
    end
    return selected
end

function ctx:allies() return select_team(self, self.pet.side, self.pet) end
function ctx:enemies() return select_team(self, C.OPPONENT[self.pet.side]) end
function ctx:ahead(distance) return S.neighbor(self.state, self.pet, -1, distance) end
function ctx:behind(distance) return S.neighbor(self.state, self.pet, 1, distance) end
function ctx:first_enemy() return (B.front(self.state.teams[C.OPPONENT[self.pet.side]])) end
function ctx:last_enemy() return (B.neighbor(self.state.teams[C.OPPONENT[self.pet.side]], C.TEAM_SIZE + 1, -1)) end
function ctx:live_pet(uid)
    if not uid then return end
    local s = self.state
    for _, side in ipairs(C.SIDES) do
        for slot = 1, C.TEAM_SIZE do
            local pet = s.teams[side][slot]
            if pet and pet.uid == uid and S.live(s, pet) then return pet end
        end
    end
end

local function sample(self, units, count)
    count = math.min(count or 1, #units)
    for i = 1, count do
        local index = self.rng:int(i, #units)
        units[i], units[index] = units[index], units[i]
    end
    return {table.unpack(units, 1, count)}
end
function ctx:random_allies(count) return sample(self, self:allies(), count) end
function ctx:random_enemies(count) return sample(self, self:enemies(), count) end
function ctx:deal_random_enemy(amount) return self:damage(self:random_enemies(1)[1], amount) end
local function extreme(enemies, direction)
    local best
    for _, pet in ipairs(enemies) do
        if not best or direction * pet.health > direction * best.health then best = pet end
    end
    return best
end
function ctx:lowest_hp_enemy() return extreme(self:enemies(), -1) end
function ctx:highest_hp_enemy() return extreme(self:enemies(), 1) end
function ctx:emit(kind, pet, data)
    return S.emit(self.state, kind, pet, S.copy(data))
end
function ctx:buff(pet, attack, health)
    if not S.live(self.state, pet) then return end
    local before_atk, before_hp = pet.attack, pet.health
    pet.attack = S.clamp_stat(pet.attack + 0.0 + attack)
    pet.health = S.clamp_stat(pet.health + 0.0 + health)
    pet.max_health = S.clamp_stat(pet.max_health + 0.0 + health)
    S.emit(self.state, "buff", pet, {attack_amount = attack, health_amount = health,
        attack = pet.attack, health = pet.health,
        delta_attack = pet.attack - before_atk, delta_health = pet.health - before_hp})
end
function ctx:set_perk(pet, perk)
    if not pet then return end
    local previous = pet.perk
    pet.perk = perk
    S.emit(self.state, "perk", pet, {perk = perk, previous_perk = previous})
end
local function prepare_hit(s, source, target, amount, kind)
    if not S.live(s, target) or amount <= 0 then return nil end
    local perk = target.perk
    local after_block = (perk == "garlic" or perk == "melon" or perk == "coconut")
        and P.incoming(context(s, source), target, amount) or amount
    local before_hp = target.health
    local health = math.max(0, before_hp - after_block)
    if kind == "attack" and source.perk == "peanut" and after_block > 0 then health = 0 end
    return {source = source, target = target, raw = amount, blocked = amount - after_block,
        amount = before_hp - health, kind = kind, health = health}
end
local function commit_hit(s, rec)
    rec.target.health = rec.health
    if rec.amount <= 0 then return end
    local fatal, pending = rec.health == 0, s.hits
    if fatal and s.collision_hits then
        pending = s.collision_hits
        s.deferred_dead[rec.target] = true
    end
    rec.fatal = fatal
    pending[#pending + 1] = rec
end
local function emit_hit(s, rec, mode)
    local source, target = rec.source, rec.target
    S.emit(s, "damage", target, {source_uid = source.uid, source_side = source.side,
        source_slot = source.slot, source_id = source.id, amount = rec.amount,
        raw = rec.raw, blocked = rec.blocked, absorbed = rec.blocked,
        kind = rec.kind, health = rec.health}, mode)
end
function ctx:damage(target, amount, kind)
    local rec = prepare_hit(self.state, self.pet, target, amount, kind or "ability")
    if not rec then return end
    commit_hit(self.state, rec)
    emit_hit(self.state, rec, "side")
    return rec.amount
end
function ctx:flush() settle(self.state) end
local function template(id, attack, health, level)
    if type(id) == "table" then return id end
    return {id = id, attack = attack, health = health, level = level}
end

-- A fainted caster retains an anchor until its entire reaction window closes.
function ctx:summon(id, attack, health, level)
    local s, source = self.state, self.pet
    local team, line = s.teams[source.side], s.lines[source.side]
    if not B.first_empty(team) or s.status then return end
    local index = S.index(line, source) or #line + 1
    local slot = source.slot
    if S.live(s, source) then
        index = (S.index(line, self.last_summon) or index) + 1
        slot = source.slot + 1
    end
    local pet = S.pet(s, template(id, attack, health, level), source.side, S.uid(s))
    S.place(s, source.side, index, slot, pet)
    self.last_summon = pet
    S.emit(s, "summon", pet, {source_uid = source.uid, attack = pet.attack, health = pet.health})
    local arrival = Q.add(s, nil, pet, "summoned", pet)
    local friends, opponents
    for i = 1, C.TEAM_SIZE do
        local ally = team[i]
        if ally ~= pet then friends = Q.add(s, friends, ally, "friend_summoned", pet) end
    end
    local enemies = s.teams[C.OPPONENT[pet.side]]
    for i = 1, C.TEAM_SIZE do opponents = Q.add(s, opponents, enemies[i], "enemy_summoned", pet) end
    if arrival then Q.run(s, arrival) end
    if friends then Q.run(s, friends) end
    if opponents then Q.run(s, opponents) end
    return pet
end
function ctx:swallow(target)
    local s, pet = self.state, self.pet
    if not S.live(s, target) or target == pet or target.side ~= pet.side then return end
    pet.swallowed = {id = target.id, level = target.level, attack = target.attack, health = target.health}
    local team = s.teams[target.side]
    team[target.slot] = nil
    S.erase(s, target)
    S.emit(s, "swallow", target, {source_uid = pet.uid})
    return pet.swallowed
end
function ctx:transform(pet, id, attack, health, level)
    if not S.live(self.state, pet) then return end
    local transformed = S.pet(self.state, template(id, attack, health, level), pet.side, pet.uid)
    transformed.slot = pet.slot
    local previous = pet.id
    for key in pairs(pet) do pet[key] = nil end
    for key, value in pairs(transformed) do pet[key] = value end
    self.state.snaps[pet] = nil
    S.emit(self.state, "transform", pet, {previous_id = previous})
    return pet
end

local function queue_hurt(s, hit, hurt, friend_hurt)
    -- Whale queues a faint without damage. Only committed HP losses notify listeners.
    if not hit.amount then return hurt, friend_hurt end
    local target = hit.target
    if not hit.fatal and S.live(s, target) then
        hurt = Q.add(s, hurt, target, "hurt", hit.source)
    end
    for slot = 1, C.TEAM_SIZE do
        local ally = s.teams[target.side][slot]
        if ally and ally ~= target and ally.health > 0 then
            friend_hurt = Q.add(s, friend_hurt, ally, "friend_hurt", target)
        end
    end
    return hurt, friend_hurt
end

settle = function(s)
    local hits = s.hits
    if #hits == 0 then return end
    s.hits = {}
    local deferred = s.deferred_dead
    local hurt, friend_hurt, marked
    for _, hit in ipairs(hits) do
        local target = hit.target
        if hit.fatal and target.health <= 0 and not deferred[target] then
            deferred[target] = true
            marked = marked or {}
            marked[#marked + 1] = target
        end
        hurt, friend_hurt = queue_hurt(s, hit, hurt, friend_hurt)
    end
    if hurt then Q.run(s, hurt) end
    if friend_hurt then Q.run(s, friend_hurt) end
    -- Nested reactions settle their own deaths. Other deferred casualties
    -- belong to the enclosing batch, so a nonlethal batch has no cleanup.
    if not marked then return end
    for i = 1, #marked do deferred[marked[i]] = nil end
    local dead = {}
    local player_front, enemy_front = B.front(s.teams.player), B.front(s.teams.enemy)
    local enemy_front_uids = {player = enemy_front and enemy_front.uid, enemy = player_front and player_front.uid}
    for side_i = 1, 2 do
        local side = C.SIDES[side_i]
        local team = s.teams[side]
        local live_before, ahead_uid = 0, nil
        for slot = 1, C.TEAM_SIZE do
            local pet = team[slot]
            if pet then
                if pet.health <= 0 and not deferred[pet] then
                    local follower = B.neighbor(team, slot, 1, 1, true)
                    local first, second = B.neighbor(team, slot, 1), B.neighbor(team, slot, 1, 2)
                    local behind_uids = {first and first.uid, second and second.uid}
                    s.faint_followers[pet] = follower
                    dead[#dead + 1] = {pet = pet, orig_slot = pet.slot, follower = follower, before = live_before,
                        neighbors = {ahead_uid = ahead_uid, behind_uids = behind_uids,
                            enemy_front_uid = not ahead_uid and enemy_front_uids[side] or nil}}
                    team[slot] = nil
                elseif pet.health > 0 then
                    live_before, ahead_uid = live_before + 1, pet.uid
                end
            end
        end
    end
    if #dead == 0 then return end
    local faint_effect, ahead_faints, faint_summon, friend_faints, knockout
    for i = 1, #dead do
        local entry = dead[i]
        local pet = entry.pet
        S.emit(s, "faint", pet, {surviving_before = entry.before})
        local id = pet.copied_id or pet.id
        local def = s.defs[id] or s.tokens[id]
        local is_summon = def and def.faint_summon == true
        local perk_action = (pet.perk == "honey" or pet.perk == "mushroom") and P.faint or nil
        local payload = {neighbors = entry.neighbors}
        if is_summon then
            faint_summon = Q.add(s, faint_summon, pet, "faint", payload, perk_action, entry.follower or false, entry.orig_slot)
        else
            faint_effect = Q.add(s, faint_effect, pet, "faint", payload, nil, entry.follower or false, entry.orig_slot)
            if perk_action then
                faint_summon = Q.add(s, faint_summon, pet, "faint_perk", payload, perk_action, entry.follower or false, entry.orig_slot)
            end
        end
        local follower = entry.follower
        if S.live(s, follower) then
            ahead_faints = Q.add(s, ahead_faints, follower, "friend_ahead_faints", pet)
        end
        local allies = s.teams[pet.side]
        for slot = 1, C.TEAM_SIZE do
            local ally = allies[slot]
            if ally and ally.health > 0 then
                friend_faints = Q.add(s, friend_faints, ally, "friend_faints", pet)
            end
        end
    end
    for _, hit in ipairs(hits) do
        if hit.amount and hit.fatal and hit.source.side ~= hit.target.side then
            local src = hit.source
            local follower = S.live(s, src) and S.neighbor(s, src, 1) or s.faint_followers[src]
            knockout = Q.add(s, knockout, src, "knock_out", hit.target, nil, follower or false)
        end
    end
    if faint_effect then Q.run(s, faint_effect) end
    if ahead_faints then Q.run(s, ahead_faints) end
    if faint_summon then Q.run_summons(s, faint_summon) end
    if friend_faints then Q.run(s, friend_faints) end
    for i = 1, #dead do S.erase(s, dead[i].pet) end
    if knockout then Q.run(s, knockout) end
end

local function invoke_skill(s, skill, entry, level, copied, tiger)
    if not Q.take(s) then return end
    local pet = entry.pet
    S.emit(s, "skill", pet, {trigger = entry.trigger, level = level, copied = copied, tiger_uid = copied and tiger.uid or nil})
    entry.fn(skill, pet, level, entry.target)
    settle(s)
end

local function can_echo(s, entry)
    local tiger, pet = entry.follower, entry.pet
    return S.live(s, tiger) and (tiger.copied_id or tiger.id) == "tiger"
        and (pet.copied_id or pet.id) ~= "tiger" and Q.can_fire(s, entry)
        and (not entry.ready or entry.ready(s, pet, entry.target, entry.trigger, true))
end

local function fire(s, entry)
    local pet, name = entry.pet, entry.trigger
    local tiger = entry.follower
    if name == "knock_out" then S.emit(s, name, pet, {target_uid = entry.target.uid}) end
    local skill
    if entry.action == P.open and pet.perk == "cake" and Q.take(s) then
        skill = context(s, pet)
        P.open(skill, pet)
    end
    if entry.fn and (not entry.ready or entry.ready(s, pet, entry.target, name, false)) then
        skill = skill or context(s, pet)
        invoke_skill(s, skill, entry, pet.level, nil, tiger)
        if can_echo(s, entry) then
            invoke_skill(s, skill, entry, tiger.level, true, tiger)
        end
    end
    if entry.action == P.faint and Q.take(s) then
        skill = skill or context(s, pet)
        P.faint(skill, pet)
    end
end
local function fronts(s) return B.front(s.teams.player), (B.front(s.teams.enemy)) end
local function advance(s)
    local player_moved, enemy_moved = B.compact(s.teams.player), B.compact(s.teams.enemy)
    if player_moved or enemy_moved then S.emit(s, "advance") end
end
local function window(s, trigger, first, second)
    local batch = Q.add(s, nil, first, trigger, second)
    batch = Q.add(s, batch, second, trigger, first)
    if batch then Q.run(s, batch) end
end

local function collide(s, first, second)
    s.window_triggers = 0
    window(s, "before_attack", first, second)
    if not S.live(s, first) or not S.live(s, second) or s.status then return end
    window(s, "attacks", first, second)
    if not S.live(s, first) or not S.live(s, second) or s.status then return end
    local first_back, second_back = S.neighbor(s, first, 1), S.neighbor(s, second, 1)
    if first.attack < second.attack or (first.attack == second.attack and s.rng:int(1, 2) == 2) then
        first, second = second, first
        first_back, second_back = second_back, first_back
    end
    S.emit(s, "attack", first, {attack = first.attack, target_uid = second.uid, target_slot = second.slot, target_side = second.side})
    S.emit(s, "attack", second, {attack = second.attack, target_uid = first.uid, target_slot = first.slot, target_side = first.side})
    local emitted = {}
    local attack_a, splash_a = P.strike_hits(first.perk == "steak" and context(s, first) or nil, first)
    local attack_b, splash_b = P.strike_hits(second.perk == "steak" and context(s, second) or nil, second)
    emitted[#emitted + 1] = prepare_hit(s, first, second, attack_a, "attack")
    if splash_a then emitted[#emitted + 1] = prepare_hit(s, first, second_back, splash_a, "splash") end
    emitted[#emitted + 1] = prepare_hit(s, second, first, attack_b, "attack")
    if splash_b then emitted[#emitted + 1] = prepare_hit(s, second, first_back, splash_b, "splash") end
    -- Commit surviving HP changes up front so all collision damage frames agree,
    -- while committing each lethal drop to 0 HP on its own damage event.
    for i = 1, #emitted do
        if emitted[i].health > 0 then emitted[i].target.health = emitted[i].health end
    end
    for i = 1, #emitted do
        local rec = emitted[i]
        commit_hit(s, rec)
        local mode = i > 1 and (rec.health > 0 and "reuse" or "side") or nil
        emit_hit(s, rec, mode)
    end
    -- Post-attack abilities can resolve hurt triggers immediately, while their
    -- lethal hits wait for the same faint batch as the collision.
    local collision_hits = s.hits
    s.collision_hits, s.hits = collision_hits, {}
    for _, hit in ipairs(collision_hits) do
        if hit.fatal then s.deferred_dead[hit.target] = true end
    end
    if not s.status then
        local after_batch
        if S.live(s, first) then after_batch = Q.add(s, after_batch, first, "after_attack", second) end
        if S.live(s, second) then after_batch = Q.add(s, after_batch, second, "after_attack", first) end
        if after_batch then Q.run(s, after_batch) end
    end
    if not s.status then
        local ahead_batch
        if S.live(s, first_back) then ahead_batch = Q.add(s, ahead_batch, first_back, "friend_ahead_attacks", first) end
        if S.live(s, second_back) then ahead_batch = Q.add(s, ahead_batch, second_back, "friend_ahead_attacks", second) end
        if ahead_batch then Q.run(s, ahead_batch) end
    end
    s.collision_hits = nil
    for _, hit in ipairs(collision_hits) do
        if hit.fatal then s.deferred_dead[hit.target] = nil end
    end
    for _, hit in ipairs(s.hits) do collision_hits[#collision_hits + 1] = hit end
    s.hits = collision_hits
    settle(s)
end

function engine.resolve(player_team, enemy_team, seed, catalog)
    local s = {rng = rng.new(seed), events = {}, hits = {}, strike = 0, triggers = 0,
        window_triggers = 0, deferred_dead = {}, faint_followers = {}, fire = fire}
    S.init(s, player_team, enemy_team, catalog or {})
    S.emit(s, "start", nil, {seed = seed})
    local cake_battle = not (s.perks.cake and s.perks.cake.phase == "shop")
    local entrants = {}
    for _, side in ipairs(C.SIDES) do
        for slot = 1, C.TEAM_SIZE do
            local pet = s.teams[side][slot]
            if pet then entrants[#entrants + 1] = pet end
        end
    end
    local batch = {}
    for _, pet in ipairs(entrants) do Q.add(s, batch, pet, "before_battle") end
    Q.run(s, batch)
    batch = {}
    for _, pet in ipairs(entrants) do
        Q.add(s, batch, pet, "start_of_battle", nil, cake_battle and pet.perk == "cake" and P.open)
    end
    Q.run(s, batch)
    settle(s)
    local player, enemy = fronts(s)
    while player and enemy and not s.status and s.strike < C.MAX_STRIKES do
        advance(s)
        s.strike = s.strike + 1
        collide(s, player, enemy)
        player, enemy = fronts(s)
    end
    local status = s.status or (player and enemy and "strike_limit") or "resolved"
    local outcome = "draw"
    if status == "resolved" then
        if player then outcome = "win" elseif enemy then outcome = "loss" end
    end
    local result = S.emit(s, "result", nil, {outcome = outcome, status = status})
    return {outcome = outcome, status = status, seed = seed, rng_state = s.rng.state,
        events = s.events, strikes = s.strike, triggers = s.triggers, remaining = result.board}
end
return engine
