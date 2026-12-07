local C = require("autopets.turtle.constants")
local B = {}

function B.valid_slot(slot)
    return math.type(slot) == "integer" and slot >= 1 and slot <= C.TEAM_SIZE
end

function B.count(team)
    local count = 0
    for slot = 1, C.TEAM_SIZE do
        if team[slot] then count = count + 1 end
    end
    return count
end

function B.first_empty(team)
    for slot = 1, C.TEAM_SIZE do
        if not team[slot] then return slot end
    end
end

function B.neighbor(team, origin, step, distance, include_dying)
    distance = distance or 1
    for slot = origin + step, step > 0 and C.TEAM_SIZE or 1, step do
        local pet = team[slot]
        if pet and (include_dying or not pet.health or pet.health > 0) then
            distance = distance - 1
            if distance == 0 then return pet, slot end
        end
    end
end

function B.front(team)
    return B.neighbor(team, 0, 1)
end

-- Insert before the unit at the anchor. Push its contiguous block back if
-- possible, or use the nearest gap ahead when the rear of the board is full.
function B.insert(team, anchor, pet)
    anchor = math.max(1, math.min(C.TEAM_SIZE + 1, anchor))
    for empty = anchor, C.TEAM_SIZE do
        if not team[empty] then
            for slot = empty, anchor + 1, -1 do
                team[slot] = team[slot - 1]
                team[slot].slot = slot
            end
            team[anchor], pet.slot = pet, anchor
            return anchor
        end
    end
    for empty = anchor - 1, 1, -1 do
        if not team[empty] then
            for slot = empty, anchor - 2 do
                team[slot] = team[slot + 1]
                team[slot].slot = slot
            end
            local slot = anchor - 1
            team[slot], pet.slot = pet, slot
            return slot
        end
    end
end

function B.compact(team)
    local next_slot, changed = 1, false
    for slot = 1, C.TEAM_SIZE do
        local pet = team[slot]
        if pet then
            if next_slot ~= slot then
                team[slot], team[next_slot], pet.slot = nil, pet, next_slot
                changed = true
            end
            next_slot = next_slot + 1
        end
    end
    return changed
end

return B
