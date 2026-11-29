-- Unified 106-asset Turtle Pack portrait index (60 pets + sloth, 7 tokens,
-- 18 + 9 foods, 11 perks). Pure data aggregation with zero platform/IO deps.
local t1_t3 = require("autopets.art_turtle_t1_t3")
local t4_t6 = require("autopets.art_turtle_t4_t6")
local items = require("autopets.art_turtle_items")

local token_ids = {
    bee = true, bus = true, chick = true, dirty_rat = true,
    ram = true, zombie_cricket = true, zombie_fly = true,
}

local rare_ids = {
    sloth = true,
}

local generated_food_ids = {
    bread_crumbs = true,
    better_apple = true, best_apple = true,
    milk = true, better_milk = true, best_milk = true,
    chocolate_milk = true, better_chocolate_milk = true, best_chocolate_milk = true,
}

local pet, token, food, perk = {}, {}, {}, {}

for id, layers in pairs(t1_t3) do
    if token_ids[id] then
        token[id] = layers
    else
        pet[id] = layers
    end
end

for id, layers in pairs(t4_t6) do
    assert(pet[id] == nil and token[id] == nil, "duplicate turtle portrait: " .. tostring(id))
    pet[id] = layers
end

for id, layers in pairs(items.food) do
    food[id] = layers
end

for id, layers in pairs(items.perk) do
    perk[id] = layers
end

local catalogs = {pet = pet, token = token, food = food, perk = perk}

local art_turtle = {
    pet = pet,
    token = token,
    food = food,
    perk = perk,
}

function art_turtle.get(id, kind)
    if id == nil then return nil end
    if kind ~= nil then
        local group = catalogs[kind]
        return group and group[id] or nil
    end
    return pet[id] or token[id] or food[id] or perk[id]
end

function art_turtle.counts()
    local regular_pet, rare, token_count = 0, 0, 0
    local regular_food, generated_food, perk_count = 0, 0, 0
    for id in pairs(pet) do
        if rare_ids[id] then rare = rare + 1 else regular_pet = regular_pet + 1 end
    end
    for _ in pairs(token) do token_count = token_count + 1 end
    for id in pairs(food) do
        if generated_food_ids[id] then generated_food = generated_food + 1 else regular_food = regular_food + 1 end
    end
    for _ in pairs(perk) do perk_count = perk_count + 1 end
    return {
        pet = regular_pet,
        rare = rare,
        token = token_count,
        food = regular_food,
        generated_food = generated_food,
        perk = perk_count,
        total = regular_pet + rare + token_count + regular_food + generated_food + perk_count,
    }
end

return art_turtle
