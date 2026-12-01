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

function P.strike_hits(ctx, pet, target, second, out)
    local perk = pet.perk
    if perk == "steak" then ctx:set_perk(pet, nil) end
    local hits = out or {}
    hits[#hits + 1] = {source = pet, target = target, amount = pet.attack + (bonuses[perk] or 0), kind = "attack"}
    if perk == "chili" and second then
        hits[#hits + 1] = {source = pet, target = second, amount = 5, kind = "splash"}
    end
    return hits
end

function P.strike(ctx, pet, target, second)
    local perk = pet.perk
    if perk == "steak" then ctx:set_perk(pet, nil) end
    ctx:damage(target, pet.attack + (bonuses[perk] or 0), "attack")
    if perk == "chili" then ctx:damage(second, 5, "splash") end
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
