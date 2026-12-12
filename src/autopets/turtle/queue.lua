local C = require("autopets.turtle.constants")
local S = require("autopets.turtle.state")
local Q = {}

function Q.add(s, batch, pet, trigger, target, action, follower, orig_slot)
    if not pet then return batch end
    local id = pet.copied_id or pet.id
    local def = s.defs[id] or s.tokens[id]
    local fn
    if def then
        local trig = def.trigger
        if trig == trigger then
            fn = def.fn
        elseif type(trig) == "table" then
            for i = 1, #trig do
                if trig[i] == trigger then fn = def.fn; break end
            end
        end
    end
    if not fn and not action and trigger ~= "knock_out" then return batch end
    if follower == nil and pet.health > 0 and s.teams[pet.side][pet.slot] == pet then
        follower = S.neighbor(s, pet, 1)
    end
    batch = batch or {}
    batch[#batch + 1] = {pet = pet, trigger = trigger, target = target,
        fn = fn, ready = fn and def.ready or nil, action = action,
        follower = follower or nil, orig_slot = orig_slot or pet.slot}
    return batch
end
function Q.take(s)
    if not s.status and (s.window_triggers or 0) < C.MAX_TRIGGERS then
        s.window_triggers = (s.window_triggers or 0) + 1
        s.triggers = s.triggers + 1
        return true
    end
    s.status = "trigger_limit"
end

function Q.can_fire(s, entry)
    return entry.trigger == "faint" or entry.trigger == "knock_out" or S.live(s, entry.pet)
end

function Q.run(s, batch)
    local n = #batch
    if n == 0 or s.status then return end
    if n == 1 then
        local entry = batch[1]
        batch[1] = nil
        if Q.can_fire(s, entry) then
            s.fire(s, entry)
        end
        return
    end
    local ties = {}
    while #batch > 0 and not s.status do
        local best, count = 0, 0
        for i = 1, #batch do
            local entry = batch[i]
            if Q.can_fire(s, entry) then
                local attack = entry.pet.attack
                if attack > best then best, count = attack, 0 end
                if attack == best then count = count + 1; ties[count] = i end
            end
        end
        if count == 0 then return end
        local chosen = count == 1 and 1 or s.rng:int(1, count)
        s.fire(s, table.remove(batch, ties[chosen]))
    end
end

function Q.run_summons(s, batch)
    local n = #batch
    if n == 0 or s.status then return end
    if n == 1 then
        local entry = batch[1]
        batch[1] = nil
        s.fire(s, entry)
        return
    end
    local ties = {}
    while #batch > 0 and not s.status do
        local best_slot, best_attack, count = math.huge, -1, 0
        for i = 1, #batch do
            local entry = batch[i]
            local slot = entry.orig_slot or entry.pet.slot
            local attack = entry.pet.attack
            if slot < best_slot or (slot == best_slot and attack > best_attack) then
                best_slot, best_attack, count = slot, attack, 0
            end
            if slot == best_slot and attack == best_attack then count = count + 1; ties[count] = i end
        end
        if count == 0 then return end
        local chosen = count == 1 and 1 or s.rng:int(1, count)
        s.fire(s, table.remove(batch, ties[chosen]))
    end
end
return Q
