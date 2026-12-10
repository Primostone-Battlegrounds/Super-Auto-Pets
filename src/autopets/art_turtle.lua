-- Unified 106-asset Turtle Pack portrait index (60 pets + sloth, 7 tokens,
-- 18 + 9 foods, 11 perks). Pure data aggregation with zero platform/IO deps.
local t1_t3 = require("autopets.art_turtle_t1_t3")
local t4_t6 = require("autopets.art_turtle_t4_t6")
local items = require("autopets.art_turtle_items")

-- Optional finishing marks, in canvas-100 coordinates and back-to-front order.
local v5 = require("autopets.art_palette").v5

local markings = {
    tiger = {
        v5.RT(1.6, -2.1, 19, 5.6, 0x51270F, -30), -- shoulder stripe
        v5.RT(-15.2, -27.0, 15, 4.8, 0x542710, 8), -- haunch
        v5.RT(7.8, -27.1, 9.3, 3.9, 0x542710, 14), -- front leg
    },
    leopard = {
        v5.C(-14.8, -6.2, 6.8, 4.3, 0x5C3114, 32),
        v5.C(-3.9, -9.0, 5.0, 4.1, 0x603617, 49),
        v5.C(-15.5, -29.0, 6.6, 4.1, 0x50290F, 9),
    },
}

for id, marks in pairs(markings) do
    local base = t4_t6[id]
    local detailed = v5.portrait({table.unpack(base)})
    for _, mark in ipairs(marks) do detailed[#detailed + 1] = mark end
    getmetatable(base).__index.detail = detailed
end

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

-- Complete, visually-designed 12-layer faint/knockout spirit portrait (canvas=100, v5, <= 20L).
-- Used ONLY for concurrent overflow exiting ghosts when all 44L slots are occupied by live actors
-- (never truncates ordinary 44L animal art).
art_turtle.exit_ghost = setmetatable({
    {106056,   0,   2, 92, 92, 255, 229, 152,   0, 120, 1, 1, "basic"},
    {100002,   0,   4, 62, 66,  59,  30,  14,   0, 220},
    {100003,   0, -28, 48, 28,  59,  30,  14, 180, 220},
    {100002,   0,   4, 54, 58, 255, 253, 245,   0, 245},
    {100003,   0, -26, 40, 24, 255, 253, 245, 180, 245},
    {100002, -13,   0, 11,  8, 245, 150, 168,   0, 165},
    {100002,  13,   0, 11,  8, 245, 150, 168,   0, 165},
    {106084, -10,   9, 13, 10,  59,  30,  14,  90, 245, 1, 1, "basic"},
    {106084,  10,   9, 13, 10,  59,  30,  14,  90, 245, 1, 1, "basic"},
    {100002,   0,  -3,  7,  8,  90,  52,  34,   0, 220},
    {100004, -28,  30, 18, 18, 255, 214,  94,  18, 245},
    {100005,  30,  24, 15, 15, 255, 253, 245, -20, 245},
}, {__index = {canvas = 100, v5 = true, no_auto_rim = true}})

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
