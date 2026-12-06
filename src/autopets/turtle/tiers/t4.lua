local S = require("autopets.turtle.state")

local function bison(ctx, pet, level)
    if ctx.bison_buff_round == ctx.round then return end
    for _, ally in ipairs(ctx:allies(pet)) do
        if ally.level == 3 then
            ctx:buff(pet, 2 * level, 2 * level)
            ctx.bison_buff_round = ctx.round
            return
        end
    end
end

local function blowfish(ctx, pet, level)
    local enemies = ctx:enemies()
    if #enemies == 0 then return end
    local target = #enemies == 1 and enemies[1] or ctx:random_enemies(1)[1]
    local amount = 3 * level
    ctx:emit("snipe", pet, {target_uid = target.uid, amount = amount})
    ctx:damage(target, amount)
end

local function deer(ctx, _, level)
    ctx:summon({id = "bus", attack = 5 * level, health = 3 * level, level = 1, perk = "chili"})
end

local function deer_shop(ctx, pet, level)
    ctx:summon_shop("bus", pet.slot, {attack = 5 * level, health = 3 * level, level = 1, perk = "chili"})
end

local function hippo_ready(state, pet)
    return S.live(state, pet) and pet.triggers_used < 3
end

local function hippo(ctx, pet, level)
    if not S.live(ctx.state, pet) or pet.triggers_used >= 3 then return end
    pet.triggers_used = pet.triggers_used + 1
    ctx:buff(pet, 3 * level, 3 * level)
end

local function parrot(ctx, pet)
    local front = ctx:ahead(pet)
    local id = front and front.id
    if id == "parrot" then
        -- Read the prior copy even when the front Parrot already acted this round.
        if front.parrot_copy_round == ctx.round then
            id = front.parrot_previous_copy
        else
            id = front.copied_id
        end
    end
    local def = ctx.catalog.pet_by_id[id] or (ctx.catalog.token_by_id or {})[id]
    pet.parrot_copy_round, pet.parrot_previous_copy = ctx.round, pet.copied_id
    pet.copied_id = def and (def.fn or id == "tiger") and id or nil
end

local function penguin(ctx, pet, level)
    local eligible = {}
    for _, ally in ipairs(ctx:allies(pet)) do
        if ally.level >= 2 then eligible[#eligible + 1] = ally end
    end
    if #eligible <= 2 then
        for _, ally in ipairs(eligible) do ctx:buff(ally, level, level) end
        return
    end
    for _ = 1, 2 do
        local target = table.remove(eligible, ctx.rng:int(1, #eligible))
        ctx:buff(target, level, level)
    end
end

local function skunk(ctx, _, level)
    local highest, tied = 0, {}
    for _, enemy in ipairs(ctx:enemies()) do
        if enemy.health > highest then highest, tied = enemy.health, {} end
        if enemy.health == highest then tied[#tied + 1] = enemy end
    end
    if #tied == 0 then return end
    local target = #tied == 1 and tied[1] or tied[ctx.rng:int(1, #tied)]
    local lost = math.min(highest - 1, highest * (33 * level) // 100)
    if lost == 0 then return end
    target.health = highest - lost
    ctx:emit("buff", target, {
        attack_amount = 0, health_amount = -lost, attack_delta = 0, health_delta = -lost,
    })
end

local function squirrel(ctx, _, level)
    ctx:discount_foods(level)
end

local function turtle(ctx, _, level)
    local first = ctx:behind()
    if not first then return end
    local team = ctx.state.teams[first.side]
    for slot = first.slot, math.min(first.slot + level - 1, #team) do
        ctx:set_perk(team[slot], "melon")
    end
end

local function turtle_shop(ctx, pet, level)
    for distance = 1, level do
        local target = ctx:behind(pet, distance)
        if not target then return end
        target.perk = "melon"
    end
end

local function whale_ready(state, pet, _, trigger)
    if trigger == "faint" then return pet.swallowed ~= nil end
    return S.live(state, pet) and S.neighbor(state, pet, -1) ~= nil
end

local function whale(ctx, pet, level)
    if pet.health <= 0 then
        local swallowed = pet.swallowed
        if not swallowed then return end
        pet.swallowed = nil
        local entries = {swallowed}
        if swallowed.extra then
            for _, extra in ipairs(swallowed.extra) do entries[#entries + 1] = extra end
        end
        for _, entry in ipairs(entries) do
            local def = ctx.state.defs[entry.id] or ctx.state.tokens[entry.id]
            ctx:summon({id = entry.id, level = entry.level, perk = def and def.perk})
        end
        return
    end

    local target = ctx:ahead()
    if not target then return end
    local record = {id = target.id, level = level, attack = target.attack, health = target.health}
    if not pet.swallowed then
        pet.swallowed = record
    else
        pet.swallowed.extra = pet.swallowed.extra or {}
        pet.swallowed.extra[#pet.swallowed.extra + 1] = record
    end

    -- A pending friendly fatal hit lets the engine process faint abilities and
    -- perks at the original anchor without dealing damage or awarding a knockout.
    target.health = 0
    local hits = ctx.state.hits
    hits[#hits + 1] = {source = pet, target = target, fatal = true}
    local event = ctx:emit("swallow", pet, {source_uid = pet.uid, target_uid = target.uid, release_level = level})
    local team = event.board[target.side]
    table.remove(team, target.slot)
    for slot = target.slot, #team do team[slot].slot = slot end
end

return {
    {id = "bison", tier = 4, attack = 4, health = 4, trigger = "end_of_turn", shop_fn = bison},
    {id = "blowfish", tier = 4, attack = 3, health = 6, trigger = "hurt", fn = blowfish},
    {id = "deer", tier = 4, attack = 2, health = 2, trigger = "faint", faint_summon = true, fn = deer, shop_fn = deer_shop},
    {id = "hippo", tier = 4, attack = 4, health = 6, trigger = "knock_out", ready = hippo_ready, fn = hippo},
    {id = "parrot", tier = 4, attack = 4, health = 2, trigger = "end_of_turn", shop_fn = parrot},
    {id = "penguin", tier = 4, attack = 2, health = 3, trigger = "start_of_turn", shop_fn = penguin},
    {id = "skunk", tier = 4, attack = 3, health = 5, trigger = "start_of_battle", fn = skunk},
    {id = "squirrel", tier = 4, attack = 3, health = 5, trigger = "start_of_turn", shop_fn = squirrel},
    {id = "turtle", tier = 4, attack = 2, health = 5, trigger = "faint", fn = turtle, shop_fn = turtle_shop},
    {id = "whale", tier = 4, attack = 3, health = 7, trigger = {"start_of_battle", "faint"}, faint_summon = true, ready = whale_ready, fn = whale},
}
