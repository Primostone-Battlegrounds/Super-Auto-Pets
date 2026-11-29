local C = require("autopets.turtle.constants")
local S = {}
local level_xp = {0, 2, 5}
local frames = {start = true, damage = true, buff = true, perk = true, summon = true,
    faint = true, swallow = true, transform = true, result = true}

function S.clamp_stat(value)
    return math.floor(math.max(1, math.min(C.MAX_STAT, value)))
end
local clamp = S.clamp_stat
function S.copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = type(item) == "table" and S.copy(item) or item end
    return result
end

function S.pet(s, raw, side, uid)
    local def = s.defs[raw.id] or s.tokens[raw.id] or {}
    local base_atk, base_hp = raw.base_atk or raw.attack or def.attack or 1,
        raw.base_hp or raw.health or def.health or 1
    local temp_atk, temp_hp = raw.temp_atk or 0, raw.temp_hp or 0
    local xp = raw.xp or level_xp[raw.level or 1]
    local health = clamp(raw.health or (base_hp + 0.0 + temp_hp))
    return {
        id = raw.id, side = side, uid = uid,
        base_atk = clamp(base_atk), base_hp = clamp(base_hp), temp_atk = temp_atk, temp_hp = temp_hp,
        attack = clamp(raw.attack or (base_atk + 0.0 + temp_atk)),
        health = health, max_health = clamp(math.max(raw.max_health or health, health)),
        xp = xp, level = raw.level or (xp >= 5 and 3 or xp >= 2 and 2 or 1),
        perk = raw.perk ~= nil and raw.perk or def.default_perk or def.perk,
        triggers_used = raw.triggers_used or 0, copied_id = raw.copied_id,
        swallowed = S.copy(raw.swallowed), frozen = raw.frozen,
    }
end

function S.uid(s)
    assert(s.uid < math.maxinteger, "battle uid range exhausted")
    s.uid = s.uid + 1
    return s.uid
end
function S.init(s, player, enemy, catalog)
    local definitions = catalog.pet_by_id or catalog
    s.defs, s.tokens, s.perks = #definitions == 0 and definitions or {},
        catalog.token_by_id or {}, catalog.perk_by_id or {}
    for _, def in ipairs(definitions) do s.defs[def.id] = def end
    s.teams, s.lines, s.uid = {player = {}, enemy = {}}, {player = {}, enemy = {}}, 0
    local inputs, used = {player = player, enemy = enemy}, {}
    for _, side in ipairs(C.SIDES) do
        assert(#inputs[side] <= C.TEAM_SIZE, "battle team exceeds five slots")
        for _, raw in ipairs(inputs[side]) do s.uid = math.max(s.uid, math.tointeger(raw.uid) or 0) end
    end
    for _, side in ipairs(C.SIDES) do
        for slot, raw in ipairs(inputs[side]) do
            local uid = raw.uid
            if math.type(uid) ~= "integer" or uid < 1 or used[uid] then uid = S.uid(s) end
            used[uid] = true
            local pet = S.pet(s, raw, side, uid)
            pet.slot = slot
            s.teams[side][slot], s.lines[side][slot] = pet, pet
        end
    end
end
function S.live(s, pet)
    return pet and pet.health > 0 and s.teams[pet.side][pet.slot] == pet
end
function S.index(line, pet)
    for index, unit in ipairs(line) do
        if unit == pet then return index end
    end
end
function S.erase(s, pet)
    local line = s.lines[pet.side]
    table.remove(line, assert(S.index(line, pet)))
end
function S.neighbor(s, pet, step)
    local line = s.lines[pet.side]
    local index = S.index(line, pet)
    if not index then return end
    for i = index + step, step > 0 and #line or 1, step do
        if S.live(s, line[i]) then return line[i] end
    end
end

local function copy_team(team)
    local out = {}
    for i = 1, #team do
        local p = team[i]
        out[i] = {
            id = p.id, side = p.side, uid = p.uid, slot = p.slot,
            base_atk = p.base_atk, base_hp = p.base_hp, temp_atk = p.temp_atk, temp_hp = p.temp_hp,
            attack = p.attack, health = p.health, max_health = p.max_health,
            xp = p.xp, level = p.level, perk = p.perk, triggers_used = p.triggers_used,
            copied_id = p.copied_id, swallowed = p.swallowed and S.copy(p.swallowed) or nil,
            frozen = p.frozen,
        }
    end
    return out
end

function S.emit(s, kind, pet, data)
    local event = data or {}
    event.seq, event.strike, event.type = #s.events + 1, s.strike, kind
    if pet then event.side, event.slot, event.uid, event.id = pet.side, pet.slot, pet.uid, pet.id end
    if frames[kind] then event.board = {player = copy_team(s.teams.player), enemy = copy_team(s.teams.enemy)} end
    s.events[event.seq] = event
    return event
end
return S
