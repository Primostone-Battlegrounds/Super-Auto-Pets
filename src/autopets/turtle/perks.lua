local P = {}
local blocks = {melon = 20, coconut = math.huge}
local bonuses = {meat_bone = 3, steak = 20}

function P.incoming(ctx, pet, amount)
    if pet.perk == "garlic" then return math.max(1, amount - 2) end
    local block = blocks[pet.perk]
    if not block then return amount end
    ctx:set_perk(pet, nil)
    return math.max(0, amount - block)
end

-- Obtain both damage amounts before applying either side's defense.
function P.strike_hits(ctx, pet)
    local perk = pet.perk
    if perk == "steak" then ctx:set_perk(pet, nil) end
    return pet.attack + (bonuses[perk] or 0), perk == "chili" and 5 or nil
end

function P.strike(ctx, pet, target, second)
    local attack, splash = P.strike_hits(ctx, pet)
    ctx:damage(target, attack, "attack")
    if splash then ctx:damage(second, splash, "splash") end
end

function P.open(ctx, pet)
    ctx:set_perk(pet, nil)
    ctx:buff(pet, 1, 1)
end
function P.faint(ctx, pet)
    if pet.perk == "honey" then ctx:summon("bee", 1, 1) end
    if pet.perk == "mushroom" then
        ctx:summon({id = pet.id, attack = 1, health = 1, level = pet.level,
            xp = pet.xp, triggers_used = pet.triggers_used})
    end
end
return P
