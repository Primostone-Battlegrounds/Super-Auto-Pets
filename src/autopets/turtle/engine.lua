local C = require("autopets.turtle.constants")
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
    local selected = {}
    for _, unit in ipairs(self.state.teams[side]) do
        if unit ~= excluded and unit.health > 0 then selected[#selected + 1] = unit end
    end
    return selected
end

function ctx:allies() return select_team(self, self.pet.side, self.pet) end
function ctx:enemies() return select_team(self, C.OPPONENT[self.pet.side]) end
function ctx:ahead() return S.neighbor(self.state, self.pet, -1) end
function ctx:behind() return S.neighbor(self.state, self.pet, 1) end
function ctx:first_enemy() return self:enemies()[1] end
function ctx:last_enemy() local team = self:enemies(); return team[#team] end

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
    pet.attack = S.clamp_stat(pet.attack + 0.0 + attack)
    pet.health = S.clamp_stat(pet.health + 0.0 + health)
    pet.max_health = S.clamp_stat(pet.max_health + 0.0 + health)
    S.emit(self.state, "buff", pet, {attack_amount = attack, health_amount = health})
end
function ctx:set_perk(pet, perk)
    if not pet then return end
    local previous = pet.perk
    pet.perk = perk
    S.emit(self.state, "perk", pet, {perk = perk, previous_perk = previous})
end
function ctx:damage(target, amount)
    local s, source = self.state, self.pet
    if not S.live(s, target) or amount <= 0 then return end
    local applied = P.incoming(self, target, amount)
    target.health = source.perk == "peanut" and applied > 0 and 0 or math.max(0, target.health - applied)
    S.emit(s, "damage", target, {source_uid = source.uid, source_side = source.side,
        source_slot = source.slot, source_id = source.id, amount = applied, absorbed = amount - applied, health = target.health})
    if applied > 0 then
        s.hits[#s.hits + 1] = {source = source, target = target, amount = applied, fatal = target.health == 0}
    end
    return applied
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
    if #team >= C.TEAM_SIZE or s.status then return end
    local index = S.index(line, source) or #line + 1
    if S.live(s, source) then index = (S.index(line, self.last_summon) or index) + 1 end
    local slot = 1
    for i = 1, index - 1 do
        local unit = line[i]
        if team[unit.slot] == unit then slot = slot + 1 end
    end
    local pet = S.pet(s, template(id, attack, health, level), source.side, S.uid(s))
    table.insert(line, index, pet)
    table.insert(team, slot, pet)
    for i = slot, #team do team[i].slot = i end
    self.last_summon = pet
    S.emit(s, "summon", pet, {source_uid = source.uid, attack = pet.attack, health = pet.health})
    local batch = {}
    Q.add(s, batch, pet, "summoned", pet)
    for _, ally in ipairs(team) do
        if ally ~= pet then Q.add(s, batch, ally, "friend_summoned", pet) end
    end
    for _, enemy in ipairs(s.teams[C.OPPONENT[pet.side]]) do Q.add(s, batch, enemy, "enemy_summoned", pet) end
    Q.run(s, batch)
    return pet
end
function ctx:swallow(target)
    local s, pet = self.state, self.pet
    if not S.live(s, target) or target == pet or target.side ~= pet.side then return end
    pet.swallowed = {id = target.id, level = target.level, attack = target.attack, health = target.health}
    local team = s.teams[target.side]
    table.remove(team, target.slot)
    for i = target.slot, #team do team[i].slot = i end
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
    S.emit(self.state, "transform", pet, {previous_id = previous})
    return pet
end

settle = function(s)
    if #s.hits == 0 then return end
    local hits, dead, hurt, friend_hurt, faint, friends, knockout = s.hits, {}, {}, {}, {}, {}, {}
    s.hits = {}
    for _, side in ipairs(C.SIDES) do
        local team, kept = s.teams[side], 0
        for i, pet in ipairs(team) do
            if pet.health <= 0 then
                dead[#dead + 1] = {pet = pet, follower = team[i + 1], before = kept}
            else
                kept = kept + 1
                team[kept], pet.slot = pet, kept
            end
        end
        for i = #team, kept + 1, -1 do team[i] = nil end
    end
    for _, entry in ipairs(dead) do
        local pet = entry.pet
        S.emit(s, "faint", pet, {surviving_before = entry.before})
        local action = (pet.perk == "honey" or pet.perk == "mushroom") and P.faint
        Q.add(s, faint, pet, "faint", nil, action, entry.follower)
        Q.add(s, friends, entry.follower, "friend_ahead_faints", pet)
        for _, ally in ipairs(s.teams[pet.side]) do Q.add(s, friends, ally, "friend_faints", pet) end
    end
    for _, hit in ipairs(hits) do
        if hit.amount and hit.amount > 0 then
            for _, ally in ipairs(s.teams[hit.target.side]) do
                if ally ~= hit.target then Q.add(s, friend_hurt, ally, "friend_hurt", hit.target) end
            end
        end
        if hit.fatal and hit.source.side ~= hit.target.side then
            Q.add(s, knockout, hit.source, "knock_out", hit.target)
        elseif not hit.fatal then Q.add(s, hurt, hit.target, "hurt", hit.source) end
    end
    for _, batch in ipairs({hurt, friend_hurt, faint, friends}) do Q.run(s, batch) end
    for _, entry in ipairs(dead) do S.erase(s, entry.pet) end
    Q.run(s, knockout)
end

local function fire(s, entry)
    local pet, name = entry.pet, entry.trigger
    local skill = context(s, pet)
    local tiger = entry.follower
    if name ~= "faint" then tiger = skill:behind() end
    if name == "knock_out" then S.emit(s, name, pet, {target_uid = entry.target.uid}) end
    if entry.action == P.open and pet.perk == "cake" and Q.take(s) then P.open(skill, pet) end
    local function invoke(level, copied)
        if not Q.take(s) then return end
        S.emit(s, "skill", pet, {trigger = name, level = level, copied = copied, tiger_uid = copied and tiger.uid or nil})
        entry.fn(skill, pet, level, entry.target)
        settle(s)
    end
    if entry.fn and (not entry.ready or entry.ready(s, pet)) then
        invoke(pet.level)
        if (pet.copied_id or pet.id) ~= "tiger" and S.live(s, tiger) and (tiger.copied_id or tiger.id) == "tiger" then
            invoke(tiger.level, true)
        end
    end
    if entry.action == P.faint and Q.take(s) then P.faint(skill, pet) end
end
local function fronts(s) return s.teams.player[1], s.teams.enemy[1] end
local function window(s, trigger, first, second)
    local batch = {}
    Q.add(s, batch, first, trigger, second)
    Q.add(s, batch, second, trigger, first)
    if trigger == "attacks" then
        Q.add(s, batch, S.neighbor(s, first, 1), "friend_ahead_attacks", first)
        Q.add(s, batch, S.neighbor(s, second, 1), "friend_ahead_attacks", second)
    end
    Q.run(s, batch)
end

local function collide(s, first, second)
    window(s, "before_attack", first, second)
    first, second = fronts(s)
    if not first or not second or s.status then return end
    window(s, "attacks", first, second)
    if not S.live(s, first) or not S.live(s, second) or s.status then return end
    if first.attack < second.attack or (first.attack == second.attack and s.rng:int(1, 2) == 2) then
        first, second = second, first
    end
    S.emit(s, "attack", first, {attack = first.attack, target_uid = second.uid, target_slot = second.slot, target_side = second.side})
    S.emit(s, "attack", second, {attack = second.attack, target_uid = first.uid, target_slot = first.slot, target_side = first.side})
    local first_back, second_back = s.teams[first.side][2], s.teams[second.side][2]
    P.strike(context(s, first), first, second, second_back)
    P.strike(context(s, second), second, first, first_back)
    settle(s)
    window(s, "after_attack", first, second)
end

function engine.resolve(player_team, enemy_team, seed, catalog)
    local s = {rng = rng.new(seed), events = {}, hits = {}, strike = 0, triggers = 0, fire = fire}
    S.init(s, player_team, enemy_team, catalog or {})
    S.emit(s, "start", nil, {seed = seed})
    local cake_battle = not (s.perks.cake and s.perks.cake.phase == "shop")
    local batch = {}
    for _, side in ipairs(C.SIDES) do
        for _, pet in ipairs(s.teams[side]) do
            Q.add(s, batch, pet, "start_of_battle", nil, cake_battle and pet.perk == "cake" and P.open)
        end
    end
    Q.run(s, batch)
    while s.teams.player[1] and s.teams.enemy[1] and not s.status and s.strike < C.MAX_STRIKES do
        s.strike = s.strike + 1
        collide(s, fronts(s))
    end
    local player, enemy = fronts(s)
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
