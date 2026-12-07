package.path = "src/?.lua;src/?/init.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local board = require("autopets.turtle.board")

local function eq(actual, expected, label)
    assert(actual == expected, ("%s: expected %s, got %s"):format(
        label or "value", tostring(expected), tostring(actual)))
end

local function stats(unit, attack, health)
    eq(unit.attack, attack, unit.id .. " attack")
    eq(unit.health, health, unit.id .. " health")
end

local function pet(id, level, attack, health, perk)
    return {id = id, level = level or 1, attack = attack, health = health, perk = perk}
end

local function plain(attack, health, perk)
    return pet("sloth", 1, attack or 1, health or 20, perk)
end

local function fight(player, enemy, seed, definitions)
    return engine.resolve(player, enemy, seed or 1, definitions or catalog)
end

local function events(result, kind, strike, id)
    local found = {}
    for _, event in ipairs(result.events) do
        if event.type == kind and (strike == nil or event.strike == strike) and (not id or event.id == id) then
            found[#found + 1] = event
        end
    end
    return found
end

local function hits(result, strike, source)
    local found = {}
    for _, event in ipairs(events(result, "damage", strike)) do
        if event.source_id == source then found[#found + 1] = event end
    end
    return found
end

local function after(store)
    local lineup = assert(store:finish_turn())
    assert(store:advance_round())
    return lineup
end

local function store_at(round)
    local store = shop.new(17)
    while store.round < (round or 11) do after(store) end
    return store
end

local function add(store, id, level, opts)
    opts = opts or {}
    opts.level = level or 1
    return assert(store:summon_shop(id, nil, opts))
end

local function offer(id, cost)
    return {id = id, cost = cost, base_cost = cost, frozen = false}
end

local function feed(store, id, position, cost)
    store.foods[1] = false
    store:add_food_offer(id, cost and {cost = cost})
    assert(store:feed(1, position))
end

local function stock(store, id, cost, count, start)
    for index = 0, count - 1 do
        local entry = assert(store.foods[(start or 1) + index], "missing " .. id)
        eq(entry.id, id, "stock identity")
        eq(entry.cost, cost, "stock price")
    end
end

local function summoned(result, strike, id, count, level, attack, health, perk)
    local found = events(result, "summon", strike, id)
    eq(#found, count, id .. " summon count")
    for _, event in ipairs(found) do
        local unit
        for _, candidate in ipairs(event.board[event.side]) do
            if candidate.uid == event.uid then unit = candidate; break end
        end
        assert(unit, "missing summon UID")
        eq(unit.slot, event.slot, "summon slot")
        eq(unit.level, level, "summon level")
        eq(unit.xp, ({0, 2, 5})[level], "summon XP")
        stats(unit, attack, health)
        eq(unit.perk, perk, "summon perk")
    end
    return found
end

-- Metadata comes directly from the normative table rows. Effect expectations below
-- are independent fixtures for the prose and Lv1–3 columns.
local function spec_rows()
    local rows, section, tier = {}
    local headings = {
        ["稀有动物"] = "pet", ["召唤模板"] = "token", ["常规食物"] = "food",
        ["额外生成食物"] = "generated", ["装备与状态"] = "perk",
    }
    local line_number = 0
    if not io or not io.open then
        local function trigger_text(trigger)
            if type(trigger) == "table" then return table.concat(trigger, ",") end
            return trigger or ""
        end
        for _, def in ipairs(catalog.pets) do
            rows[#rows + 1] = {id = def.id, name = def.name, english = def.en_name, line = 0,
                kind = "pet", generated = false, rare = not not def.rare, tier = def.tier,
                attack = def.attack, health = def.health, trigger = trigger_text(def.trigger)}
        end
        for _, def in ipairs(catalog.tokens) do
            rows[#rows + 1] = {id = def.id, name = def.name, english = def.en_name, line = 0,
                kind = "token", generated = false, rare = false, tier = def.tier,
                attack = def.attack, health = def.health, perk = def.perk}
        end
        for _, def in ipairs(catalog.foods) do
            rows[#rows + 1] = {id = def.id, name = def.name, english = def.en_name, line = 0,
                kind = "food", generated = not not def.generated, rare = false,
                tier = def.tier, cost = def.cost}
        end
        for _, def in ipairs(catalog.perks) do
            rows[#rows + 1] = {id = def.id, name = def.name, english = def.en_name, line = 0,
                kind = "perk", generated = false, rare = false}
        end
        return rows
    end
    local file = assert(io.open("docs/design/TURTLE_PACK_SPEC.md", "rb"))
    local content = file:read("*a")
    file:close()
    for line in (content .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        line_number = line_number + 1
        local heading = line:match("^### (.-) · ") or line:match("^## %d+%. (.-) · ")
        if heading then
            tier = tonumber(heading:match("^Tier (%d)$"))
            section = tier and "pet" or headings[heading]
        elseif line:match("^## ") then
            section = nil
        end
        if section and line:match("^| `[%w_]+` |") then
            local cells = {}
            for value in line:gmatch("|([^|]+)") do cells[#cells + 1] = value:match("^%s*(.-)%s*$") end
            local id = cells[1]:match("`([%w_]+)`")
            local name, english = cells[2]:match("^(.-) / (.+)$")
            local row = {id = id, name = name, english = english, line = line_number,
                kind = section == "generated" and "food" or section,
                generated = section == "generated", rare = section == "pet" and not tier}
            if section == "pet" or section == "token" then
                row.tier = tier or tonumber(cells[3])
                local stat_col = tier and 3 or 4
                local attack, health = cells[stat_col]:match("^(%d+)/(%d+)$")
                row.attack, row.health = assert(tonumber(attack)), assert(tonumber(health))
                if section == "pet" then
                    local triggers = {}
                    for trigger in cells[stat_col + 1]:gmatch("`([%w_]+)`") do
                        if trigger ~= "nil" then triggers[#triggers + 1] = trigger end
                    end
                    row.trigger = table.concat(triggers, ",")
                else
                    row.perk = cells[5]:match("`([%w_]+)`")
                end
            elseif row.kind == "food" then
                row.tier = row.generated and 1 or assert(tonumber(cells[3]))
                row.cost = assert(tonumber(cells[4]))
            end
            rows[#rows + 1] = row
        end
    end
    return rows
end

local pets, tokens, foods, perks = {}, {}, {}, {}

function pets.ant(level)
    local result = fight({pet("ant", level, 2, 1), plain(1, 10)}, {plain(3, 50)})
    stats(events(result, "buff", 1, "sloth")[1].board.player[1], 1 + level, 10 + level)
    local store = store_at()
    add(store, "ant", level)
    local friend = add(store, "sloth")
    feed(store, "sleeping_pill", 1)
    stats(friend, 1 + level, 1 + level)
end

function pets.beaver(level)
    local store = store_at()
    add(store, "beaver", level)
    for _ = 1, 3 do add(store, "sloth") end
    assert(store:sell(1))
    local changed = 0
    for slot = 1, 5 do
        local unit = store.team[slot]
        if unit and unit.attack ~= 1 then
            stats(unit, 1 + level, 1)
            changed = changed + 1
        end
    end
    eq(changed, 2, "distinct Beaver targets")
end

function tokens.zombie_cricket(level)
    local result = fight({pet("cricket", level)}, {plain(10, 50)})
    summoned(result, 1, "zombie_cricket", 1, 1, level, level)
end
pets.cricket = tokens.zombie_cricket

function pets.duck(level)
    local store = store_at(9)
    add(store, "duck", level)
    add(store, "sloth", 1, {xp = 1})
    feed(store, "chocolate", 2)
    assert(store:freeze("pet", 1, true))
    assert(store:freeze("reward", 1, true))
    local ordinary, reward = store.pets[1], store.rewards[1]
    assert(store:sell(1))
    for _, item in ipairs({ordinary, reward}) do
        local def = catalog.pet_by_id[item.id]
        local slot = board.first_empty(store.team)
        assert(store:buy(1, nil, item == reward))
        stats(store.team[slot], def.attack, def.health + level)
    end
end

function pets.fish(level)
    local store = store_at()
    local fish = add(store, "fish", level, {xp = ({1, 4, 5})[level]})
    for _ = 1, 3 do add(store, "sloth") end
    feed(store, "chocolate", 1)
    eq(fish.level, math.min(level + 1, 3), "Fish level")
    eq(#store.rewards, level < 3 and 1 or 0, "Fish level reward")
    local changed = 0
    for slot = 2, 4 do
        local unit = store.team[slot]
        if unit.attack ~= 1 then
            stats(unit, 1 + level, 1 + level)
            changed = changed + 1
        end
    end
    eq(changed, level < 3 and 2 or 0, "Fish friend count")
end

function pets.horse(level)
    local store = store_at()
    add(store, "horse", level)
    local friend = add(store, "sloth")
    stats(friend, 1 + level, 1)
    eq(friend.base_atk, 1, "Horse bonus lifetime")
    after(store)
    stats(friend, 1, 1)
    local result = fight({pet("cricket"), pet("horse", level)}, {plain(10, 50)})
    stats(events(result, "buff", 1, "zombie_cricket")[1].board.player[1], 1 + level, 1)
end

function pets.mosquito(level)
    local result = fight({pet("mosquito", level)}, {plain(), plain(), plain(), plain()})
    local seen = {}
    local damage = hits(result, 0, "mosquito")
    eq(#damage, level)
    for _, hit in ipairs(damage) do
        eq(hit.amount, 1)
        eq(seen[hit.uid], nil, "Mosquito target uniqueness")
        seen[hit.uid] = true
    end
end

function pets.otter(level)
    local store = store_at()
    add(store, "otter", level, {xp = ({0, 2, 5})[level]})
    for _ = 1, 3 do add(store, "sloth") end
    store.pets[1] = offer("otter", 3)
    assert(store:combine(1, 1))
    local changed = 0
    for slot = 2, 4 do
        local unit = store.team[slot]
        if unit.health ~= 1 then
            stats(unit, 1, 2)
            changed = changed + 1
        end
    end
    eq(changed, level, "distinct Otter targets")
end

function pets.pig(level)
    local store = store_at()
    add(store, "pig", level, {perk = "cake"})
    after(store)
    assert(store:sell(1))
    eq(store.gold, 10 + level + 1 + level, "Pig and Cake gold")
end

function pets.pigeon(level)
    local store = store_at()
    assert(store:freeze("food", 1, true))
    local first = store.foods[1]
    store.foods[2] = offer("pear", 3)
    add(store, "pigeon", level)
    assert(store:sell(1))
    eq(store.foods[1], first, "Pigeon preserves frozen food")
    eq(#store.foods, 2 + level, "Pigeon offer count")
    stock(store, "bread_crumbs", 0, level, 3)
end

function pets.crab(level)
    local result = fight({pet("crab", level), plain(1, 15), plain(1, 9)}, {plain()})
    stats(events(result, "buff", 0, "crab")[1].board.player[1], 4, ({4, 8, 12})[level])
end

function pets.flamingo(level)
    local result = fight({pet("flamingo", level), plain(), plain(), plain()}, {plain(10, 50)})
    local buffs = events(result, "buff", 1, "sloth")
    eq(#buffs, 2)
    local team = buffs[2].board.player
    for slot = 1, 3 do
        local gain = slot <= 2 and level or 0
        stats(team[slot], 1 + gain, 20 + gain)
    end
end

function pets.hedgehog(level)
    local result = fight({pet("hedgehog", level), plain()}, {plain(10, 40), plain()})
    local damage = hits(result, 1, "hedgehog")
    eq(#damage, 4, "collision plus Hedgehog area hit")
    for i = 2, 4 do eq(damage[i].amount, 2 * level) end
end

function pets.kangaroo(level)
    local result = fight({plain(2), pet("kangaroo", level), pet("kangaroo", level)}, {plain(1, 50)})
    local buffs = events(result, "buff", 1, "kangaroo")
    eq(#buffs, 1, "only adjacent Kangaroo")
    stats(buffs[1].board.player[2], 2 + level, 2 + level)
end

function pets.peacock(level)
    local result = fight({pet("peacock", level)}, {plain(1, 50)})
    stats(events(result, "buff", 1, "peacock")[1].board.player[1], 2 + 3 * level, 4)
end

function tokens.dirty_rat(level)
    local result = fight({pet("rat", level)}, {plain(10, 50), pet("turkey")})
    local found = summoned(result, 1, "dirty_rat", level, 1, 1, 1)
    for slot, event in ipairs(found) do
        eq(event.side, "enemy")
        eq(event.slot, slot)
    end
    eq(#events(result, "skill", 1, "turkey"), 0, "Rat silence")
end
pets.rat = tokens.dirty_rat

function pets.snail(level)
    for _, outcome in ipairs({"loss", "draw", "win"}) do
        local store = store_at(3)
        store.last_outcome = outcome
        local far = add(store, "sloth")
        for _ = 1, 3 do add(store, "sloth") end
        add(store, "snail", level)
        assert(store:finish_turn())
        stats(far, 1, 1)
        for i = 2, 4 do stats(store.team[i], outcome == "loss" and 1 + level or 1, 1) end
    end
end

local tier3 = {"badger", "camel", "dodo", "dog", "dolphin", "elephant", "giraffe", "ox", "rabbit", "sheep"}

function pets.spider(level)
    for seed, id in ipairs(tier3) do
        local result = fight({pet("spider", level)}, {plain(20, 50)}, seed)
        summoned(result, 1, id, 1, level, 2 * level, 2 * level)
    end
end

function pets.swan(level)
    local store = store_at()
    add(store, "swan", level)
    after(store)
    eq(store.gold, 10 + level)
end

function pets.worm(level)
    local store = store_at()
    add(store, "worm", level)
    after(store)
    eq(#store.foods, 3, "Worm adds one slot")
    stock(store, ({"apple", "better_apple", "best_apple"})[level], 2, 1, 3)
end

function pets.badger(level)
    local team = {plain(1, 30), plain(1, 30), pet("badger", level, 7, 1)}
    local result = fight(team, {pet("crocodile", 1, 8, 40)})
    local damage = hits(result, 0, "badger")
    eq(#damage, 1, "rear Badger has one target")
    eq(damage[1].uid, result.events[1].board.player[2].uid, "rear Badger front neighbor")
    eq(damage[1].amount, ({3, 7, 10})[level], "Badger floor")
end

function pets.camel(level)
    local result = fight({pet("camel", level), plain(), plain()}, {plain(1, 50)})
    local buff = events(result, "buff", 1, "sloth")[1]
    stats(buff.board.player[2], 1 + level, 20 + 2 * level)
    stats(buff.board.player[3], 1, 20)
end

function pets.dodo(level)
    local result = fight({plain(), plain(), pet("dodo", level, 7)}, {plain()})
    local buff = events(result, "buff", 0, "sloth")[1]
    stats(buff.board.player[1], 1, 20)
    stats(buff.board.player[2], 1 + ({3, 7, 10})[level], 20)
    stats(buff.board.player[3], 7, 2)
end

function pets.dog(level)
    local store = store_at()
    local dog = add(store, "dog", level)
    add(store, "sloth")
    stats(dog, 3 + 2 * level, 2 + level)
    after(store)
    stats(dog, 3, 2)
    local result = fight({pet("sheep"), pet("dog", level)}, {plain(10, 50)})
    local buffs = events(result, "buff", 1, "dog")
    eq(#buffs, 2)
    stats(buffs[2].board.player[3], 3 + 4 * level, 2 + 2 * level)
end

function pets.dolphin(level)
    local result = fight({pet("dolphin", level)}, {plain(1, 50), plain(1, 12), plain(1, 13)})
    local damage = hits(result, 0, "dolphin")
    eq(#damage, level)
    for i, hit in ipairs(damage) do
        eq(hit.uid, result.events[1].board.enemy[2].uid)
        eq(hit.amount, 4)
        eq(hit.health, 12 - 4 * i)
    end
end

function pets.elephant(level)
    local result = fight({pet("elephant", level), plain(), plain()}, {plain(1, 50)})
    local damage = hits(result, 1, "elephant")
    eq(#damage, 1 + level, "collision plus Elephant shots")
    for i = 2, #damage do
        eq(damage[i].uid, result.events[1].board.player[2].uid)
        eq(damage[i].amount, 1)
        eq(damage[i].health, 21 - i)
    end
end

function pets.giraffe(level)
    local store = store_at()
    for _ = 1, 4 do add(store, "sloth") end
    add(store, "giraffe", level)
    local lineup = assert(store:finish_turn())
    assert(store:advance_round())
    for slot = 1, 4 do
        eq(lineup[slot].attack, 1, "Giraffe leaves the lock-in lineup unchanged")
        local expected = slot > 4 - level and 2 or 1
        stats(store.team[slot], expected, expected)
    end
end

function pets.ox(level)
    local store = store_at()
    local ox = add(store, "ox", level)
    store.gold = 20
    for _ = 1, level + 1 do
        assert(store:summon_shop("sloth", 1))
        feed(store, "sleeping_pill", 1)
    end
    eq(ox.triggers_used, level, "Ox per-round cap")
    eq(ox.perk, "melon")
    eq(ox.attack, 1 + level, "Ox gains exactly +1 per activation")
    after(store)
    eq(ox.triggers_used, 0)
end

function pets.rabbit(level)
    local store = store_at()
    local rabbit = add(store, "rabbit", level)
    store.gold = 20
    for i = 1, 4 do
        feed(store, "apple", 1)
        stats(rabbit, 1 + i, 2 + i + math.min(i, 3) * level)
    end
    eq(rabbit.triggers_used, 3)
    after(store)
    eq(rabbit.triggers_used, 0)
end

function tokens.ram(level)
    local result = fight({pet("sheep", level), plain()}, {plain(10, 50)})
    local found = summoned(result, 1, "ram", 2, 1, 2 * level, 2 * level)
    eq(found[2].slot, 2)
end
pets.sheep = tokens.ram

function pets.bison(level)
    local store = store_at()
    local weak = add(store, "bison", level)
    local strong = add(store, "bison", level, {attack = 5})
    add(store, "sloth", 3)
    assert(store:finish_turn())
    stats(weak, 4, 4)
    stats(strong, 5 + 2 * level, 4 + 2 * level)
end

function pets.blowfish(level)
    local result = fight({pet("blowfish", level)}, {plain(1, 50)})
    local damage = hits(result, 1, "blowfish")
    eq(#damage, 2)
    eq(damage[2].amount, 3 * level)
end

function tokens.bus(level)
    local result = fight({pet("deer", level)}, {plain(20, 50)})
    summoned(result, 1, "bus", 1, 1, 5 * level, 3 * level, "chili")
end
pets.deer = tokens.bus

function pets.hippo(level)
    local result = fight({pet("hippo", level)}, {plain(1, 1), plain(1, 1), plain(1, 1), plain(1, 1)})
    local buffs = events(result, "buff", nil, "hippo")
    eq(#buffs, 3)
    for i, event in ipairs(buffs) do
        stats(event.board.player[1], 4 + i * 3 * level, 6 - i + i * 3 * level)
    end
end

function pets.parrot(level)
    local store = store_at()
    add(store, "crocodile")
    local parrot = add(store, "parrot", level)
    local lineup = after(store)
    eq(lineup[2].copied_id, "crocodile")
    eq(parrot.copied_id, nil, "Parrot resets on new turn")
    local result = fight(lineup, {plain(1, 50)})
    local damage = hits(result, 0, "parrot")
    eq(#damage, level)
    for _, hit in ipairs(damage) do
        eq(hit.amount, 8)
        eq(hit.source_uid, parrot.uid)
    end
end

function pets.penguin(level)
    local store = store_at()
    local penguin = add(store, "penguin", level)
    local ineligible = add(store, "sloth")
    for _ = 1, 3 do add(store, "sloth", 2) end
    after(store)
    stats(penguin, 2, 3)
    stats(ineligible, 1, 1)
    local changed = 0
    for slot = 3, 5 do
        local unit = store.team[slot]
        if unit.attack ~= 1 then
            stats(unit, 1 + level, 1 + level)
            changed = changed + 1
        end
    end
    eq(changed, 2)
end

function pets.skunk(level)
    local result = fight({pet("skunk", level)}, {plain(1, 19), plain(1, 23, "coconut")})
    local buff = events(result, "buff", 0, "sloth")[1]
    stats(buff.board.enemy[1], 1, 19)
    stats(buff.board.enemy[2], 1, ({16, 8, 1})[level])
    eq(buff.board.enemy[2].perk, "coconut")
    eq(#events(result, "damage", 0), 0)
end

function pets.squirrel(level)
    local store = store_at(7)
    add(store, "squirrel", level)
    store.foods[1], store.foods[2] = offer("apple", 3), offer("sleeping_pill", 1)
    assert(store:freeze("food", 1, true))
    assert(store:freeze("food", 2, true))
    after(store)
    eq(store.foods[1].cost, 3 - level)
    eq(store.foods[2].cost, 0)
    eq(store.foods[1].base_cost, 3)
    eq(store.foods[2].base_cost, 1)
end

function pets.turtle(level)
    local result = fight({pet("turtle", level), plain(), plain(), plain(), plain()}, {plain(10, 50)})
    local granted = events(result, "perk", 1, "sloth")
    eq(#granted, level)
    for i, event in ipairs(granted) do
        eq(event.slot, i + 1)
        eq(event.board.player[i].perk, "melon")
    end
end

function pets.whale(level)
    local result = fight({pet("fish", 3, 9, 15, "honey"), pet("whale", level)}, {plain(10, 50)})
    local swallowed = events(result, "swallow", 0, "whale")[1]
    local first = result.events[1].board.player
    eq(swallowed.target_uid, first[1].uid)
    eq(swallowed.release_level, level)
    eq(#hits(result, 0, "whale"), 0)
    summoned(result, 0, "bee", 1, 1, 1, 1)
    local released = summoned(result, 2, "fish", 1, level, 2, 3)[1]
    assert(released.uid ~= first[1].uid, "Whale release must have a new UID")
end

function pets.armadillo(level)
    local result = fight({pet("armadillo", level, 4, 42), plain()}, {plain()})
    local buffs = events(result, "buff", 0)
    eq(#buffs, 3)
    local board = buffs[3].board
    stats(board.player[1], 4, 50)
    stats(board.player[2], 1, 20 + 8 * level)
    stats(board.enemy[1], 1, 20 + 8 * level)
end

local milk = {"milk", "better_milk", "best_milk"}
local chocolate_milk = {"chocolate_milk", "better_chocolate_milk", "best_chocolate_milk"}

local function check_cow_stock(level, chocolate)
    local store = store_at(9)
    local cow = add(store, "cow", level, {xp = ({0, 2, 5})[level]})
    assert(store:freeze("food", 2, true))
    local old_food = store.foods[2]
    store:add_food_offer("bread_crumbs")
    if chocolate then
        feed(store, "chocolate", 1)
    else
        store.pets[1] = offer("cow", 3)
        assert(store:combine(1, 1))
    end
    eq(cow.level, level)
    eq(#store.foods, 2, "Cow replaces the entire shelf")
    assert(store.foods[2] ~= old_food and not store.foods[2].frozen, "Cow clears frozen offer")
    stock(store, (chocolate and chocolate_milk or milk)[level], 0, 2)
end

function pets.cow(level)
    check_cow_stock(level, false)
    check_cow_stock(level, true)
end

function pets.crocodile(level)
    local result = fight({pet("crocodile", level)}, {plain(1, 50), plain(1, 8)})
    local damage = hits(result, 0, "crocodile")
    eq(#damage, level)
    local targets = result.events[1].board.enemy
    for i, hit in ipairs(damage) do
        eq(hit.uid, targets[i == 1 and 2 or 1].uid, "Crocodile retargets current rear")
        eq(hit.amount, 8)
    end
end

function pets.monkey(level)
    local store = store_at()
    local monkey = add(store, "monkey", level)
    local other = add(store, "sloth")
    assert(store:finish_turn())
    stats(monkey, 1 + 2 * level, 2 + 2 * level)
    stats(other, 1, 1)
end

function pets.rhino(level)
    local result = fight({pet("rhino", level)}, {plain(9, 1), plain(1, 8 * level), pet("camel", 1, 1, 50)})
    local damage = hits(result, 1, "rhino")
    eq(#damage, 3, "collision and two Rhino skill hits")
    eq(damage[2].amount, 8 * level)
    eq(damage[2].health, 0)
    eq(damage[3].amount, 4 * level)
    eq(damage[3].health, 50 - 4 * level)
end

function tokens.chick(level)
    local result = fight({pet("rooster", level, 11)}, {plain(20, 50)})
    summoned(result, 1, "chick", level, 1, 5, 1)
end
pets.rooster = tokens.chick

function pets.scorpion(level)
    local store = store_at()
    store.pets[1] = offer("scorpion", 3)
    assert(store:buy(1))
    eq(store.team[1].perk, "peanut")
    local result = fight({pet("scorpion", level, 1, 1, "mushroom")}, {plain(10, 50, "melon")})
    local revived = summoned(result, 1, "scorpion", 1, level, 1, 1, "peanut")[1]
    local skills = events(result, "skill", 1, "scorpion")
    eq(#skills, 1)
    eq(skills[1].uid, revived.uid)
    eq(skills[1].trigger, "summoned")
end

function pets.seal(level)
    local store = store_at()
    local seal = add(store, "seal", level)
    for _ = 1, 4 do add(store, "sloth") end
    feed(store, "apple", 1)
    stats(seal, 4, 9)
    local changed = 0
    for i = 2, 5 do
        if store.team[i].attack ~= 1 then
            stats(store.team[i], 1 + level, 1)
            changed = changed + 1
        end
    end
    eq(changed, 3)
end

function pets.shark(level)
    local result = fight({pet("hedgehog"), plain(1, 2), pet("shark", level, 2, 20)}, {plain(10, 50)})
    local buffs = events(result, "buff", 1, "shark")
    eq(#buffs, 2)
    stats(buffs[2].board.player[1], 2 + 4 * level, 18 + 4 * level)
end

function pets.turkey(level)
    local result = fight({pet("cricket"), pet("turkey", level)}, {plain(10, 50)})
    local buff = events(result, "buff", 1, "zombie_cricket")[1]
    stats(buff.board.player[1], 1 + 3 * level, 1 + level)
end

function pets.boar(level)
    local result = fight({pet("boar", level)}, {plain(1, 50)})
    stats(events(result, "buff", 1, "boar")[1].board.player[1], 10 + 4 * level, 6 + 2 * level)
    eq(hits(result, 1, "boar")[1].amount, 10 + 4 * level)
end

function pets.cat(level)
    local store = store_at()
    local cat = add(store, "cat", level)
    local eater = add(store, "sloth")
    store.gold = 20
    feed(store, "honey", 2)
    eq(cat.triggers_used, 0)
    for i = 1, 3 do
        feed(store, "apple", 2)
        local expected = 1 + i + math.min(i, 2) * level
        stats(eater, expected, expected)
    end
    eq(cat.triggers_used, 2)
    after(store)
    eq(cat.triggers_used, 0)
end

function pets.dragon(level)
    local store = store_at()
    local dragon = add(store, "dragon", level)
    local friend = add(store, "sloth")
    store.gold = 30
    for i = 1, 5 do
        store.pets[1] = offer("sloth", 3)
        assert(store:buy(1))
        local new = store.team[3]
        local bonus = i <= 4 and level or 0
        stats(new, 1 + bonus, 1 + bonus)
        assert(store:sell(3))
    end
    stats(friend, 1 + 4 * level, 1 + 4 * level)
    stats(dragon, 3, 8)
    eq(dragon.triggers_used, 4)
end

function tokens.zombie_fly(level)
    local team = {plain(1, 1), plain(1, 1), plain(1, 1), plain(1, 1), pet("fly", level)}
    local result = fight(team, {plain(40, 50)})
    local found = summoned(result, nil, "zombie_fly", 3, 1, 4 * level, 4 * level)
    for i, event in ipairs(found) do eq(event.strike, 2 * i - 1, "Fly ignores Zombie Fly's death") end
end
pets.fly = tokens.zombie_fly

function perks.coconut(level)
    local result = fight({pet("gorilla", level, 1, 30)}, {plain(2, 50)})
    for i = 1, 2 * level + 1 do
        local hit = hits(result, i, "sloth")[1]
        eq(hit.amount, i % 2 == 0 and 0 or 2)
        eq(hit.health, 30 - 2 * ((i + 1) // 2))
    end
    eq(#events(result, "perk", nil, "gorilla"), 2 * level)
end
pets.gorilla = perks.coconut

function pets.leopard(level)
    local result = fight({pet("leopard", level, 9)}, {plain(), plain(), plain(), plain()})
    local seen = {}
    local damage = hits(result, 0, "leopard")
    eq(#damage, level)
    for _, hit in ipairs(damage) do
        eq(hit.amount, 4)
        eq(seen[hit.uid], nil, "Leopard target uniqueness")
        seen[hit.uid] = true
    end
end

function pets.mammoth(level)
    local result = fight({pet("mammoth", level, 4, 1), plain(), plain()}, {plain(10, 50)})
    local buffs = events(result, "buff", 1, "sloth")
    eq(#buffs, 2)
    for _, unit in ipairs(buffs[2].board.player) do stats(unit, 1 + 2 * level, 20 + 2 * level) end
end

function pets.snake(level)
    local result = fight({plain(1, 30), pet("snake", level)}, {plain(1, 50), plain(1, 50)})
    local damage = {}
    for _, hit in ipairs(hits(result, nil, "snake")) do
        if hit.kind == "ability" then damage[#damage + 1] = hit end
    end
    eq(#damage, 5, "Snake exhausts five shots")
    for _, hit in ipairs(damage) do eq(hit.amount, 5 * level) end
end

function pets.tiger(level)
    local result = fight({pet("crocodile"), pet("tiger", level)}, {plain(1, 50)})
    local skills = events(result, "skill", 0, "crocodile")
    eq(#skills, 2)
    eq(skills[1].level, 1)
    eq(skills[2].level, level)
    eq(skills[2].uid, skills[1].uid)
    eq(#hits(result, 0, "crocodile"), 1 + level)
end

function pets.wolverine(level)
    local result = fight({plain(1, 30), pet("wolverine", level)}, {plain(1, 50), plain(1, 2, "melon")})
    for strike = 1, 8 do
        local buffs = events(result, "buff", strike, "sloth")
        local count = strike == 4 and 2 or strike == 8 and 1 or 0
        eq(#buffs, count, "Wolverine triggers every fourth friend hit")
        if count > 0 then
            eq(buffs[1].health_delta, -3 * level)
            local rear = buffs[count].board.enemy[2]
            eq(rear.health, 1)
            eq(rear.perk, "melon")
        end
    end
end

function pets.sloth(level)
    local store = store_at(1)
    local sloth = add(store, "sloth", level)
    stats(sloth, 1, 1)
    feed(store, "apple", 1)
    stats(sloth, 2, 2)
    assert(store:sell(1))
    eq(store.gold, 7 + level)
end

local food_stats = {
    apple = {1, 1}, cupcake = {3, 3}, salad_bowl = {1, 1, 2}, pear = {2, 2},
    sushi = {1, 1, 3}, pizza = {2, 2, 2}, better_apple = {2, 2}, best_apple = {3, 3},
    bread_crumbs = {1, 0}, chocolate_milk = {1, 0}, better_chocolate_milk = {2, 0},
    best_chocolate_milk = {3, 0}, milk = {1, 2}, better_milk = {2, 4}, best_milk = {3, 6},
}
local equipment_foods = {
    honey = true, meat_bone = true, cake = true, garlic = true, bread = true,
    chili = true, melon = true, mushroom = true, steak = true,
}

for id, values in pairs(food_stats) do
    foods[id] = function(level)
        local store = store_at()
        local candidates = values[3] and 4 or 2
        for _ = 1, candidates do add(store, "sloth", level) end
        local gold = store.gold
        local price = store.catalog.food_by_id[id].cost
        local position
        if not values[3] then position = 2 end
        feed(store, id, position)
        eq(store.gold, gold - price)
        eq(store.foods[1], false)
        local changed = 0
        for slot, unit in ipairs(store.team) do
            if unit.attack ~= 1 or unit.health ~= 1 then
                assert(values[3] or slot == position, "single-target food applied to the wrong slot")
                stats(unit, 1 + values[1], 1 + values[2])
                eq(unit.base_atk, id == "cupcake" and 1 or unit.attack)
                eq(unit.base_hp, id == "cupcake" and 1 or unit.health)
                eq(unit.level, level)
                changed = changed + 1
            end
        end
        eq(changed, values[3] or 1, "number of distinct eaters")
        after(store)
        if id == "cupcake" then stats(store.team[2], 1, 1) end
    end
end

for id in pairs(equipment_foods) do
    foods[id] = function(level)
        local store = store_at()
        local eater = add(store, "sloth", level, {perk = "coconut"})
        local other = add(store, "sloth", level)
        feed(store, id, 1)
        eq(eater.perk, id, "single equipment slot")
        eq(other.perk, nil, "only the selected pet gets equipment")
        stats(eater, 1, 1)
        eq(eater.level, level)
        eq(store.gold, 7)
    end
end

function foods.sleeping_pill(level)
    local store = store_at()
    local cricket = add(store, "cricket", level, {perk = "honey"})
    local shark = add(store, "shark")
    feed(store, "sleeping_pill", 1)
    eq(store.gold, 9)
    eq(board.count(store.team), 3)
    eq(store.team[1].id, "zombie_cricket")
    stats(store.team[1], level, level)
    eq(store.team[2].id, "bee")
    stats(store.team[2], 1, 1)
    eq(store.team[3], shark)
    stats(shark, 4, 4)
    assert(cricket.uid ~= store.team[1].uid, "Pill summons a fresh instance")
end

function foods.canned_food(level)
    local store = store_at(9)
    local sloth = add(store, "sloth", level)
    assert(store:freeze("pet", 1, true))
    local offer_id = store.pets[1].id
    feed(store, "canned_food")
    stats(sloth, 1, 1)
    eq(store.gold, 7)
    assert(store:buy(1))
    local def = catalog.pet_by_id[offer_id]
    stats(store.team[2], def.attack + 1, def.health + 1)
end

function foods.chocolate(level)
    local store = store_at(9)
    local xp = ({1, 4, 5})[level]
    local eater = add(store, "sloth", level, {xp = xp})
    feed(store, "chocolate", 1)
    eq(eater.xp, math.min(5, xp + 1), "Chocolate XP cap")
    eq(eater.level, math.min(level + 1, 3))
    stats(eater, 1, 1)
    eq(#store.rewards, level < 3 and 1 or 0)
    if level < 3 then
        eq(store.rewards[1].cost, 3)
        eq(catalog.pet_by_id[store.rewards[1].id].tier, 6)
    end
end

function tokens.bee(level)
    local result = fight({pet("sloth", level, 1, 1, "honey")}, {plain(10, 50)})
    summoned(result, 1, "bee", 1, 1, 1, 1)
end
perks.honey = tokens.bee

function perks.meat_bone(level)
    local result = fight({pet("sloth", level, 2, 10, "meat_bone")}, {plain(1, 50)})
    for strike = 1, 2 do eq(hits(result, strike, "sloth")[1].amount, 5) end
    eq(#events(result, "perk", nil, "sloth"), 0, "Meat Bone persists")
end

function perks.garlic(level)
    local result = fight({pet("sloth", level, 1, 10, "garlic")}, {pet("mosquito", 1, 5, 50)})
    eq(hits(result, 0, "mosquito")[1].amount, 1)
    eq(hits(result, 1, "mosquito")[1].amount, 3)
    eq(#events(result, "perk", nil, "sloth"), 0, "Garlic persists")
end

function perks.cake(level)
    local store = store_at()
    local holder = add(store, "sloth", level, {perk = "cake"})
    for _ = 1, 2 do after(store) end
    eq(holder.cake_bonus, 2)
    eq(holder.perk, "cake")
    local result = fight({holder}, {plain()})
    eq(#events(result, "buff", 0, "sloth"), 0, "Cake has no battle hook")
    feed(store, "honey", 1)
    assert(store:sell(1))
    eq(store.gold, 7 + level + 2, "Cake bank survives replacement and pays on sell")
end

function perks.bread(level)
    local store = store_at()
    local holder = add(store, "sloth", level, {perk = "bread"})
    local lineup = after(store)
    stats(lineup[1], 1, 8)
    eq(lineup[1].base_hp, 1)
    stats(holder, 1, 1)
    eq(holder.perk, "bread")
end

function perks.chili(level)
    local result = fight({pet("sloth", level, 3, 20, "chili")}, {pet("fish", 1, 1, 50), plain(), plain()})
    for strike = 1, 2 do
        local damage = hits(result, strike, "sloth")
        eq(#damage, 2)
        eq(damage[1].amount, 3)
        eq(damage[2].amount, 5)
        eq(damage[2].uid, result.events[1].board.enemy[2].uid)
    end
end

function perks.melon(level)
    local result = fight({pet("sloth", level, 1, 50, "melon")}, {pet("pig", 1, 21, 50)})
    eq(hits(result, 1, "pig")[1].amount, 1, "Melon blocks 20")
    eq(hits(result, 2, "pig")[1].amount, 21, "Melon is spent")
    eq(#events(result, "perk", nil, "sloth"), 1)
end

function perks.mushroom(level)
    local initial = pet("sloth", level, 2, 3, "mushroom")
    initial.xp = ({1, 4, 5})[level]
    initial.copied_id = "fish"
    local result = fight({initial}, {plain(10, 50)})
    local summon = events(result, "summon", 1, "sloth")[1]
    local revived = summon.board.player[1]
    stats(revived, 1, 1)
    eq(revived.level, level)
    eq(revived.xp, initial.xp, "Mushroom preserves XP above the level threshold")
    eq(revived.perk, nil)
    eq(revived.copied_id, nil)
    assert(revived.uid ~= result.events[1].board.player[1].uid, "Mushroom changes UID")
    eq(#events(result, "summon", nil, "sloth"), 1)
end

function perks.steak(level)
    local result = fight({pet("sloth", level, 35, 20, "steak")}, {pet("fish", 1, 1, 50, "melon"), plain(1, 50)})
    eq(hits(result, 1, "sloth")[1].amount, 35, "55 raw minus 20 Melon")
    eq(hits(result, 2, "sloth")[1].raw, 35, "Steak is spent")
    eq(hits(result, 2, "sloth")[1].amount, 15, "lethal damage capped by remaining HP")
    eq(#events(result, "perk", nil, "sloth"), 1)
end

function perks.peanut(level)
    for _, shield in ipairs({"coconut", "melon"}) do
        local result = fight({pet("scorpion", level, 1, 20)}, {plain(1, 30, shield)})
        eq(hits(result, 1, "scorpion")[1].amount, 0, shield .. " fully blocks Peanut")
        eq(hits(result, 1, "scorpion")[1].health, 30)
        eq(hits(result, 2, "scorpion")[1].health, 0, "next positive hit knocks out")
        eq(#events(result, "faint", 1, "sloth"), 0)
    end
end

local behavior = {pet = pets, token = tokens, food = foods, perk = perks}
local collections = {
    pet = {list = catalog.pets, by_id = catalog.pet_by_id, count = 61},
    token = {list = catalog.tokens, by_id = catalog.token_by_id, count = 7},
    food = {list = catalog.foods, by_id = catalog.food_by_id, count = 27},
    perk = {list = catalog.perks, by_id = catalog.perk_by_id, count = 11},
}
local perk_phase = {
    honey = "both", meat_bone = "battle", garlic = "battle", cake = "shop", bread = "shop",
    chili = "battle", melon = "battle", mushroom = "both", steak = "battle", peanut = "battle", coconut = "battle",
}

local function metadata(row)
    local def = assert(collections[row.kind].by_id[row.id], "missing catalog node")
    eq(def.id, row.id)
    eq(def.name, row.name, "Chinese name")
    eq(def.en_name, row.english, "English name")
    eq(def.tier, row.tier, "Tier")
    eq(#def.desc, 3, "three descriptions")
    for _, description in ipairs(def.desc) do assert(description:match("%S"), "empty description") end
    if row.kind == "pet" or row.kind == "token" then
        eq(def.attack, row.attack, "base attack")
        eq(def.health, row.health, "base health")
        if row.kind == "pet" then
            local actual = type(def.trigger) == "table" and table.concat(def.trigger, ",") or def.trigger or ""
            eq(actual, row.trigger, "trigger")
            eq(not not def.rare, row.rare, "rare animal flag")
            eq(def.cost or 3, 3, "ordinary pet price")
        else
            eq(def.token, true)
            eq(def.perk, row.perk)
            eq(def.trigger, nil)
            eq(def.fn, nil)
            eq(def.shop_fn, nil)
            eq(def.cost, nil, "tokens are generated")
        end
    elseif row.kind == "food" then
        eq(def.cost, row.cost, "food price")
        eq(not not def.generated, row.generated)
    else
        eq(def.phase, perk_phase[row.id], "equipment phase")
        eq(def.cost, nil, "equipment has no independent offer")
    end
end

local edges = {}

edges["Double Parrot reads the prior copy regardless of attack priority"] = function()
    for _, front_attack in ipairs({3, 5}) do
        local store = store_at()
        add(store, "crocodile", 1, {perk = "honey"})
        local front = add(store, "parrot", 2, {attack = front_attack})
        local back = add(store, "parrot", 3)
        -- A restored preparation snapshot carries the copy that preceded this lock.
        front.copied_id, front.triggers_used = "dolphin", 2
        local lineup = after(store)
        eq(lineup[2].copied_id, "crocodile")
        eq(lineup[3].copied_id, "dolphin")
        eq(lineup[3].perk, nil)
        eq(lineup[3].triggers_used, 0)
        eq(back.copied_id, nil)
        local result = fight(lineup, {plain(1, 50)})
        local damage = hits(result, 0, "parrot")
        local per_caster = {[front.uid] = 0, [back.uid] = 0}
        for _, hit in ipairs(damage) do
            eq(hit.amount, hit.source_uid == front.uid and 8 or 4)
            per_caster[hit.source_uid] = per_caster[hit.source_uid] + 1
        end
        eq(per_caster[front.uid], 2)
        eq(per_caster[back.uid], 3)
    end
    local store = store_at()
    add(store, "crocodile")
    add(store, "parrot", 1, {attack = 5})
    add(store, "parrot")
    for _ = 1, 2 do
        local lineup = after(store)
        eq(lineup[2].copied_id, "crocodile")
        eq(lineup[3].copied_id, nil, "fresh front copy cannot cascade at this lock")
    end
end

edges["Spider summons Sheep and the new Sheep faints at its own level"] = function()
    for level = 1, 3 do
        local result = fight({pet("spider", level)}, {plain(20, 50)}, 10)
        local sheep = summoned(result, 1, "sheep", 1, level, 2 * level, 2 * level)[1]
        local rams = summoned(result, 2, "ram", 2, 1, 2 * level, 2 * level)
        eq(rams[1].source_uid, sheep.uid)
        eq(rams[2].source_uid, sheep.uid)
    end
end

edges["Spider uses default equipment when a Tier 3 template has one"] = function()
    for _, id in ipairs(tier3) do
        eq(catalog.pet_by_id[id].default_perk or catalog.pet_by_id[id].perk, nil, id .. " native starting equipment")
    end
    -- No stock Tier 3 template starts equipped. Inject a default on a test-only
    -- Sheep definition to exercise the shared initializer, without changing its ability.
    local fixture = shop.copy(catalog)
    fixture.pet_by_id.sheep.default_perk = "honey"
    local result = fight({pet("spider", 2)}, {plain(20, 50)}, 10, fixture)
    summoned(result, 1, "sheep", 1, 2, 4, 4, "honey")
    summoned(result, 2, "ram", 2, 1, 4, 4)
    summoned(result, 2, "bee", 1, 1, 1, 1)
    local store = shop.new(17, fixture)
    add(store, "spider", 2)
    store.rng.state = 10
    feed(store, "sleeping_pill", 1)
    eq(store.team[1].id, "sheep")
    eq(store.team[1].perk, "honey")
    eq(store.team[1].level, 2)
    stats(store.team[1], 4, 4)
end

edges["Canned Food stacks on rewards created before and after purchase"] = function()
    local store = store_at(7)
    local first = add(store, "sloth", 1, {xp = 1})
    add(store, "sloth", 1, {xp = 1})
    store.gold = 30
    feed(store, "chocolate", 1)
    feed(store, "canned_food")
    assert(store:freeze("reward", 1, true))
    local existing = store.rewards[1]
    feed(store, "canned_food")
    assert(store:reroll())
    eq(store.rewards[1], existing)
    feed(store, "chocolate", 2)
    assert(store:freeze("reward", 2, true))
    local later = store.rewards[2]
    stats(first, 1, 1)
    after(store)
    eq(store.rewards[1], existing)
    eq(store.rewards[2], later)
    for _, item in ipairs({existing, later}) do
        local def = catalog.pet_by_id[item.id]
        eq(def.tier, 5)
        eq(item.cost, 3)
        local slot = board.first_empty(store.team)
        assert(store:buy(1, nil, true))
        stats(store.team[slot], def.attack + 2, def.health + 2)
    end
    eq(store.gold, 4)
end

edges["Frozen food keeps its Squirrel discounts and can be bought with zero gold"] = function()
    local store = store_at(7)
    add(store, "squirrel")
    local eater = add(store, "rabbit")
    store.foods[1] = offer("apple", 3)
    assert(store:freeze("food", 1, true))
    local frozen = store.foods[1]
    for round = 1, 4 do
        after(store)
        eq(store.foods[1], frozen)
        eq(frozen.cost, math.max(0, 3 - round))
        eq(frozen.base_cost, 3)
        assert(frozen.frozen)
    end
    assert(store:reroll())
    eq(frozen.cost, 0)
    eq(store.foods[2].cost, catalog.food_by_id[store.foods[2].id].cost)
    store.gold = 0
    assert(store:feed(1, 2))
    eq(store.gold, 0)
    eq(store.foods[1], false)
    stats(eater, 2, 4)
    eq(eater.triggers_used, 1, "free food still dispatches eating")
end

edges["Pill revives Mushroom holder and preserves XP and spent charges"] = function()
    local store = store_at()
    local old = add(store, "ox", 2, {xp = 4, triggers_used = 1, perk = "mushroom", attack = 12, health = 13})
    old.copied_id, old.temp_atk, old.temp_hp = "rhino", 3, 4
    old.swallowed = {id = "fish", level = 1, attack = 2, health = 3}
    local shark = add(store, "shark")
    feed(store, "sleeping_pill", 1)
    local revived = store.team[1]
    eq(store.gold, 9)
    eq(board.count(store.team), 2)
    assert(revived.uid ~= old.uid)
    stats(revived, 1, 1)
    eq(revived.level, 2)
    eq(revived.xp, 4)
    eq(revived.triggers_used, 1)
    eq(revived.perk, nil)
    eq(revived.copied_id, nil)
    eq(revived.swallowed, nil)
    eq(revived.temp_atk + revived.temp_hp, 0)
    stats(shark, 4, 4)
    after(store)
    eq(revived.triggers_used, 0)
end

edges["Chili splash awards Hippo and Rhino separate knockouts"] = function()
    local result = fight({pet("hippo", 1, 4, 10, "chili")}, {plain(1, 3), plain(1, 5), plain(1, 50)})
    local knockouts = events(result, "knock_out", 1, "hippo")
    local buffs = events(result, "buff", 1, "hippo")
    eq(#knockouts, 2)
    eq(#buffs, 2)
    eq(knockouts[1].target_uid, result.events[1].board.enemy[1].uid)
    eq(knockouts[2].target_uid, result.events[1].board.enemy[2].uid)
    stats(buffs[2].board.player[1], 10, 15)

    result = fight({pet("rhino", 1, 6, 7, "chili")}, {plain(9, 30), plain(1, 5)})
    knockouts = events(result, "knock_out", 1, "rhino")
    eq(#knockouts, 1)
    eq(knockouts[1].target_uid, result.events[1].board.enemy[2].uid)
    local damage = hits(result, 1, "rhino")
    eq(#damage, 3)
    eq(damage[2].amount, 5)
    eq(damage[3].amount, 8, "dead Rhino fires on surviving Tier 1")
    eq(damage[3].health, 16)
end

edges["Two Cats apply 1+L1+L2 once per purchase to all targets"] = function()
    local store = store_at()
    local left = add(store, "cat")
    local right = add(store, "cat", 2)
    local eater = add(store, "sloth")
    store.gold = 30
    feed(store, "canned_food")
    feed(store, "honey", 3)
    eq(left.triggers_used + right.triggers_used, 0)
    feed(store, "sushi")
    stats(left, 8, 9)
    stats(right, 8, 9)
    stats(eater, 5, 5)
    eq(left.triggers_used, 1)
    eq(right.triggers_used, 1)
    feed(store, "pear", 3)
    stats(eater, 13, 13)
    eq(left.triggers_used, 2)
    eq(right.triggers_used, 2)
    feed(store, "apple", 3)
    stats(eater, 14, 14)
    after(store)
    eq(left.triggers_used + right.triggers_used, 0)
end

edges["Cow chooses chocolate milk after gaining its new level"] = function()
    for old_level = 1, 2 do
        local store = store_at(9)
        add(store, "cow", old_level, {xp = ({1, 4})[old_level]})
        assert(store:freeze("food", 2, true))
        feed(store, "chocolate", 1)
        eq(store.team[1].level, old_level + 1)
        eq(#store.rewards, 1)
        eq(store.rewards[1].cost, 3)
        stock(store, chocolate_milk[old_level + 1], 0, 2)
    end
end

edges["Sloth rare roll, first open slot and normal checkout"] = function()
    local store = shop.new(1631)
    eq(store.pets[1].id, "sloth")
    eq(store.pets[1].cost, 3)
    for i = 2, #store.pets do assert(store.pets[i].id ~= "sloth") end
    assert(store:buy(1))
    eq(store.gold, 7)
    eq(store.team[1].id, "sloth")
    stats(store.team[1], 1, 1)
    store = shop.new(1)
    assert(store.pets[1].id ~= "sloth")
    local first = store.pets[1]
    assert(store:freeze("pet", 1, true))
    store.rng.state = 1631
    assert(store:reroll())
    eq(store.pets[1], first)
    eq(store.pets[2].id, "sloth")
    eq(store.pets[2].cost, 3)
end

-- Known differences are strict spec assertions. Each runs even when a different
-- node or boundary fails, so the exit status reflects the complete audit.
edges["D01 Parrot can carry Tiger's passive"] = function()
    local store = store_at()
    add(store, "tiger")
    add(store, "parrot", 2)
    local lineup = assert(store:finish_turn())
    eq(lineup[2].copied_id, "tiger", "passive is an effective battle ability")
    local result = fight({pet("crocodile"), lineup[2]}, {plain(1, 50)})
    eq(#hits(result, 0, "crocodile"), 3)
end

edges["D02 Whale records the first swallow on the root and later ones in extra"] = function()
    local result = fight({pet("deer"), pet("fish", 1, 9, 15, "honey"),
        pet("whale", 1, 8), pet("tiger", 2)}, {plain(10, 50)})
    local swallows = events(result, "swallow", 0, "whale")
    eq(#swallows, 2)
    local unit
    for _, candidate in ipairs(swallows[2].board.player) do
        if candidate.uid == swallows[2].uid then unit = candidate; break end
    end
    assert(unit and unit.slot == swallows[2].slot)
    local payload = unit.swallowed
    eq(payload.id, "fish", "root swallow record")
    eq(payload.level, 1)
    eq(payload.attack, 9)
    eq(payload.health, 15)
    eq(payload.extra[1].id, "bee")
    eq(payload.extra[1].level, 2)
end

edges["D03 Peanut applies only to the main attack hit"] = function()
    local result = fight({pet("mosquito", 1, 2, 5, "peanut")}, {plain(1, 30)})
    eq(hits(result, 0, "mosquito")[1].health, 29, "Peanut must leave the opening snipe at one damage")
    eq(hits(result, 1, "mosquito")[1].health, 0)
end

edges["D04 Shop Fly appends at the faint anchor after both Rams"] = function()
    local store = store_at()
    add(store, "sheep", 2)
    add(store, "fly", 2)
    add(store, "sloth")
    feed(store, "sleeping_pill", 1)
    local ids = {}
    for i, unit in ipairs(store.team) do ids[i] = unit.id end
    eq(table.concat(ids, " "), "ram ram zombie_fly fly sloth", "same-anchor shop summon order")
end

for _, id in ipairs({"kangaroo", "snake"}) do
    edges["D05 " .. id .. " reacts after both collision hits"] = function()
        local result = fight({pet("fish", 1, 2, 1), pet(id)}, {plain(5, 50)})
        local strike = events(result, "attack", 1, "fish")[1]
        local collision_damage = hits(result, 1, "fish")[1]
        local reaction = events(result, "skill", 1, id)[1]
        assert(strike.seq < collision_damage.seq and collision_damage.seq < reaction.seq,
            ("%s seq %d, attack seq %d, collision damage seq %d"):format(id, reaction.seq, strike.seq, collision_damage.seq))
    end
end

edges["D06 Elephant's after-attack shots precede collision cleanup"] = function()
    local result = fight({pet("elephant"), plain()}, {plain(1, 1), plain(1, 50)})
    local skill = events(result, "skill", 1, "elephant")[1]
    local faint = events(result, "faint", 1, "sloth")[1]
    assert(skill.seq < faint.seq, ("Elephant skill seq %d, collision faint seq %d"):format(skill.seq, faint.seq))
end

edges["D07 Ox equips before Cricket, Honey or Mushroom summon at that anchor"] = function()
    for _, perk in ipairs({"honey", "mushroom"}) do
        local result = fight({pet("cricket", 1, 1, 1, perk), pet("ox")}, {plain(10, 50)})
        local ox = events(result, "perk", 1, "ox")[1]
        local spawn = events(result, "summon", 1)
        assert(ox.seq < spawn[1].seq, ("Ox perk seq %d, first summon seq %d"):format(ox.seq, spawn[1].seq))
    end
end

edges["D08 Rat echoes append in spawn order"] = function()
    local result = fight({pet("rat"), pet("tiger", 2)}, {plain(10, 50)})
    local found = events(result, "summon", 1, "dirty_rat")
    eq(#found, 3)
    for i, event in ipairs(found) do
        eq(found[3].board.enemy[i].uid, event.uid, "Dirty Rat position follows spawn order")
    end
end

edges["D09 Tiger keeps the recorded neighbor for a dying Rhino"] = function()
    local result = fight({pet("rhino"), pet("tiger", 2)}, {plain(9, 1), pet("camel", 1, 1, 50)})
    local damage = hits(result, 1, "rhino")
    eq(#damage, 3, "collision, Rhino and Tiger echo")
    eq(damage[2].amount, 4)
    eq(damage[3].amount, 8)
end

edges["D10 Battle events record applied damage and post-batch snapshots"] = function()
    local result = fight({pet("fish", 1, 5, 10)}, {plain(3, 2)})
    local damage = hits(result, 1, "fish")[1]
    eq(damage.amount, 2, "lethal damage is capped by remaining HP")
    eq(damage.raw, 5)
    eq(damage.blocked, 0)
    eq(damage.kind, "attack")
    eq(damage.board.player[1].health, 7)
    eq(damage.board.enemy[1].health, 0)
    eq(#events(result, "faint", 1)[1].board.enemy, 0, "fainted unit is absent from the live snapshot")
end

local rows = spec_rows()
local seen, tier_ids, food_ids = {}, {}, {}
for kind in pairs(collections) do seen[kind] = {} end
for _, row in ipairs(rows) do
    assert(not seen[row.kind][row.id], "duplicate spec node " .. row.kind .. "." .. row.id)
    seen[row.kind][row.id] = true
    if row.kind == "pet" and not row.rare then
        tier_ids[row.tier] = tier_ids[row.tier] or {}
        table.insert(tier_ids[row.tier], row.id)
    elseif row.kind == "food" and not row.generated then
        food_ids[row.id] = row.tier
    end
end

edges["Catalog population, order and shop unlocks"] = function()
    for kind, group in pairs(collections) do
        eq(#group.list, group.count, kind .. " count")
        local catalog_seen = {}
        for _, def in ipairs(group.list) do
            assert(seen[kind][def.id] and not catalog_seen[def.id], "unexpected catalog entry " .. kind .. "." .. def.id)
            catalog_seen[def.id] = true
            eq(group.by_id[def.id], def)
        end
        for id in pairs(group.by_id) do assert(catalog_seen[id], "extra lookup entry " .. kind .. "." .. id) end
    end
    for tier = 1, 6 do
        local pool = catalog.pets_at_tier(tier)
        eq(#pool, 10)
        for i, def in ipairs(pool) do eq(def.id, tier_ids[tier][i], "spec pool order") end
        eq(catalog.tier_for_round(2 * tier - 1), tier)
        eq(catalog.tier_for_round(2 * tier), tier)
        local unlocked = {}
        for _, def in ipairs(catalog.foods_for_tier(tier)) do
            assert(food_ids[def.id] and food_ids[def.id] <= tier and not unlocked[def.id], "unexpected food unlock")
            unlocked[def.id] = true
        end
        for id, food_tier in pairs(food_ids) do eq(not not unlocked[id], food_tier <= tier, id .. " unlock") end
    end
end

local function check(label, run, ...)
    local ok, failure = pcall(run, ...)
    if not ok then io.stderr:write("FAIL ", label, " - ", tostring(failure), "\n") end
    return ok
end

eq(#rows, 106, "normative node count")
local failed_nodes, failed_checks, failed_edges, checks = 0, 0, 0, 0
for _, row in ipairs(rows) do
    local label = ("%s.%s (spec line %d)"):format(row.kind, row.id, row.line)
    local passed = check(label .. " metadata", metadata, row)
    checks = checks + 1
    if not passed then failed_checks = failed_checks + 1 end
    for level = 1, 3 do
        checks = checks + 1
        local rule = assert(behavior[row.kind][row.id], "missing effect fixture for " .. label)
        if not check(label .. " Lv" .. level, rule, level) then
            passed = false
            failed_checks = failed_checks + 1
        end
    end
    if not passed then failed_nodes = failed_nodes + 1 end
end

local names = {}
for label in pairs(edges) do names[#names + 1] = label end
table.sort(names)
for _, label in ipairs(names) do
    if not check(label, edges[label]) then failed_edges = failed_edges + 1 end
end

print(("%s | nodes %d/%d matched in node checks | checks %d/%d passed | edges %d/%d passed | skipped 0")
    :format(_VERSION, #rows - failed_nodes, #rows, checks - failed_checks, checks, #names - failed_edges, #names))
if failed_checks + failed_edges > 0 then os.exit(1) end
