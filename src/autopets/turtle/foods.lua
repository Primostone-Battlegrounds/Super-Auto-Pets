local function food(id, name, en_name, tier, effects)
    local def = {id = id, name = name, en_name = en_name, tier = tier, cost = 3, attack = 0, health = 0}
    for field, value in pairs(effects or {}) do def[field] = value end
    return def
end

local function generated(id, name, en_name, cost, attack, health)
    return food(id, name, en_name, 1, {generated = true, cost = cost, attack = attack, health = health})
end

return {
    food("apple", "苹果", "Apple", 1, {attack = 1, health = 1}),
    food("honey", "蜂蜜", "Honey", 1, {perk = "honey"}),
    food("cupcake", "纸杯蛋糕", "Cupcake", 2, {attack = 3, health = 3, temp = true}),
    food("meat_bone", "带肉骨头", "Meat Bone", 2, {perk = "meat_bone"}),
    food("sleeping_pill", "安眠药", "Sleeping Pill", 2, {cost = 1}),
    food("cake", "蛋糕", "Cake", 3, {perk = "cake"}),
    food("garlic", "大蒜", "Garlic", 3, {perk = "garlic"}),
    food("salad_bowl", "沙拉碗", "Salad Bowl", 3, {attack = 1, health = 1}),
    food("bread", "面包", "Bread", 4, {perk = "bread"}),
    food("canned_food", "罐头", "Canned Food", 4, {attack = 1, health = 1}),
    food("pear", "梨", "Pear", 4, {attack = 2, health = 2}),
    food("chili", "辣椒", "Chili", 5, {perk = "chili"}),
    food("chocolate", "巧克力", "Chocolate", 5, {xp = 1}),
    food("sushi", "寿司", "Sushi", 5, {attack = 1, health = 1}),
    food("melon", "西瓜", "Melon", 6, {perk = "melon"}),
    food("mushroom", "蘑菇", "Mushroom", 6, {perk = "mushroom"}),
    food("pizza", "披萨", "Pizza", 6, {attack = 2, health = 2}),
    food("steak", "牛排", "Steak", 6, {perk = "steak"}),
    generated("better_apple", "优质苹果", "Better Apple", 2, 2, 2),
    generated("best_apple", "顶级苹果", "Best Apple", 2, 3, 3),
    generated("bread_crumbs", "面包屑", "Bread Crumbs", 0, 1, 0),
    generated("chocolate_milk", "巧克力牛奶", "Chocolate Milk", 0, 1, 0),
    generated("better_chocolate_milk", "优质巧克力牛奶", "Better Chocolate Milk", 0, 2, 0),
    generated("best_chocolate_milk", "顶级巧克力牛奶", "Best Chocolate Milk", 0, 3, 0),
    generated("milk", "牛奶", "Milk", 0, 1, 2),
    generated("better_milk", "优质牛奶", "Better Milk", 0, 2, 4),
    generated("best_milk", "顶级牛奶", "Best Milk", 0, 3, 6),
}
