local function token(id, name, en_name, attack, health, perk)
    return {id = id, name = name, en_name = en_name, tier = 1, token = true,
        attack = attack, health = health, perk = perk}
end

return {
    token("bee", "蜜蜂", "Bee", 1, 1),
    token("bus", "巴士", "Bus", 5, 3, "chili"),
    token("chick", "小鸡", "Chick", 1, 1),
    token("dirty_rat", "脏老鼠", "Dirty Rat", 1, 1),
    token("ram", "公羊", "Ram", 2, 2),
    token("zombie_cricket", "僵尸蟋蟀", "Zombie Cricket", 1, 1),
    token("zombie_fly", "僵尸苍蝇", "Zombie Fly", 4, 4),
}
