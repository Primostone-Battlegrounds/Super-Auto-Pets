local shop = require("autopets.turtle.shop")
local board = require("autopets.turtle.board")
local team_size = require("autopets.turtle.constants").TEAM_SIZE
local bot = {}
local styles = {
    summon = {cricket = 6, horse = 7, spider = 5, sheep = 7, rooster = 7, turkey = 8, fly = 8, dog = 6},
    scaling = {fish = 6, otter = 7, swan = 5, giraffe = 8, rabbit = 6, monkey = 8, penguin = 7, bison = 6},
    snipe = {mosquito = 8, dolphin = 8, crocodile = 8, leopard = 8, skunk = 5},
    balanced = {},
}
local support = {horse = true, turkey = true, fly = true, tiger = true, parrot = true}
local default_catalog
function bot.catalog()
    if default_catalog then return default_catalog end
    local prefix = "autopets.turtle."
    local ok, data = pcall(require, prefix .. "catalog")
    if not ok then
        local pets, foods = {}, require(prefix .. "foods")
        local function index(list)
            local result = {}
            for _, def in ipairs(list) do result[def.id] = def end
            return result
        end
        local function pool(list, first, last)
            local result = {}
            for _, def in ipairs(list) do
                if not def.rare and not def.generated and def.tier >= first and def.tier <= last then
                    result[#result + 1] = def
                end
            end
            return result
        end
        for tier = 1, 6 do
            for _, def in ipairs(require(prefix .. "tiers.t" .. tier)) do pets[#pets + 1] = def end
        end
        data = {pet_by_id = index(pets), food_by_id = index(foods), token_by_id = index(require(prefix .. "tokens")),
            pets_for_tier = function(tier) return pool(pets, 1, tier) end,
            pets_at_tier = function(tier) return pool(pets, tier, tier) end,
            foods_for_tier = function(tier) return pool(foods, 1, tier) end}
    end
    default_catalog = data
    return data
end

-- Shop commands retain ownership of gold, triggers, XP and team state.
function bot.play_turn(store, style)
    if store.phase ~= "preparation" then return nil, "wrong_phase" end
    local bias = assert(styles[style or "balanced"], "unknown bot style")
    local team, data = store.team, store.catalog
    for _ = 1, 24 do
        local count = board.count(team)
        local best, action, first, second, reward = 0
        local function consider(score, name, a, b, c)
            if score > best then best, action, first, second, reward = score, name, a, b, c end
        end
        for shelf_index, shelf in ipairs({store.rewards, store.pets}) do
            for slot, offer in ipairs(shelf) do
                if offer and store.gold >= offer.cost then
                    local def = data.pet_by_id[offer.id]
                    local value = def.attack + def.health + 2 * def.tier + (bias[def.id] or 0)
                    if count < team_size then consider(40 + value, "buy", slot, nil, shelf_index == 1) end
                    for target = 1, team_size do
                        local pet = team[target]
                        if pet and pet.id == def.id and pet.level < 3 then
                            consider(32 + (bias[def.id] or 0) + pet.xp, "combine", slot, target, shelf_index == 1)
                        end
                    end
                end
            end
        end
        if count == team_size then
            for from = 1, team_size do
                local donor = team[from]
                for to = 1, team_size do
                    local target = team[to]
                    if from ~= to and donor.id == target.id and target.level < 3 then
                        consider(10 + target.xp, "merge", from, to)
                    end
                end
            end
        end
        for slot, offer in ipairs(store.foods) do
            if offer and store.gold >= offer.cost and offer.id ~= "sleeping_pill" then
                local food = data.food_by_id[offer.id]
                if offer.id == "canned_food" then consider(23, "feed", slot) end
                for target = 1, team_size do
                    local pet = team[target]
                    if pet and (not food.perk or not pet.perk) and (not food.xp or pet.level < 3) then
                        local value = (food.attack or 0) + (food.health or 0) + (food.perk and 3 or 0)
                        consider(12 + value + (bias[pet.id] or 0), "feed", slot, target)
                    end
                end
            end
        end
        if not action and store.gold >= (count == 0 and 1 or 4) then action = "reroll" end
        if not action then break end
        local ok, reason = store:apply_action(action, first, second, reward)
        if not ok then return nil, reason end
    end
    for slot, offer in ipairs(store.pets) do
        if offer and not offer.frozen and offer.cost > store.gold then
            for target = 1, team_size do
                local pet = team[target]
                if pet and pet.id == offer.id and (pet.xp == 1 or pet.xp == 4) then
                    local ok, reason = store:freeze("pet", slot, true)
                    if not ok then return nil, reason end
                    break
                end
            end
        end
    end
    local function front(pet) return pet.attack + pet.health - (support[pet.id] and 101 or 0) end
    for slot = 1, team_size - 1 do
        if team[slot] then
            local best = slot
            for i = slot + 1, team_size do
                if team[i] and front(team[i]) > front(team[best]) then best = i end
            end
            if best ~= slot then
                local ok, reason = store:move(slot, best)
                if not ok then return nil, reason end
            end
        end
    end
    return store:finish_turn()
end

function bot.generate_ghost(catalog, round, seed, style)
    assert(math.type(round) == "integer" and round > 0, "invalid round")
    local store, team = shop.new(seed, catalog or bot.catalog())
    for index = 1, round do
        team = assert(bot.play_turn(store, style))
        if index < round then assert(store:advance_round()) end
    end
    return team
end

return bot
