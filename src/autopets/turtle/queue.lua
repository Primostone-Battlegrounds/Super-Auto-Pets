local C = require("autopets.turtle.constants")
local S = require("autopets.turtle.state")
local Q = {}

local function matches(triggers, trigger)
    if type(triggers) ~= "table" then return triggers == trigger end
    for _, name in ipairs(triggers) do
        if name == trigger then return true end
    end
end
function Q.add(s, batch, pet, trigger, target, action, follower)
    if not pet then return end
    local def = s.defs[pet.copied_id or pet.id] or s.tokens[pet.copied_id or pet.id]
    local fn = def and matches(def.trigger, trigger) and def.fn
    if not fn and not action and trigger ~= "knock_out" then return end
    batch[#batch + 1] = {pet = pet, trigger = trigger, target = target,
        fn = fn, ready = fn and def.ready or nil, action = action, follower = follower}
end
function Q.take(s)
    if not s.status and s.triggers < C.MAX_TRIGGERS then
        s.triggers = s.triggers + 1
        return true
    end
    s.status = "trigger_limit"
end

function Q.run(s, batch)
    while #batch > 0 and not s.status do
        local best, ties = 0, {}
        for i, entry in ipairs(batch) do
            if entry.trigger == "faint" or entry.trigger == "knock_out" or S.live(s, entry.pet) then
                local attack = entry.pet.attack
                if attack > best then best, ties = attack, {} end
                if attack == best then ties[#ties + 1] = i end
            end
        end
        if #ties == 0 then return end
        local chosen = #ties == 1 and 1 or s.rng:int(1, #ties)
        s.fire(s, table.remove(batch, ties[chosen]))
    end
end
return Q
