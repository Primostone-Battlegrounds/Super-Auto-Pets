package.path = "src/?.lua;" .. package.path
local prefix = "autopets.turtle."
local team_size = require(prefix .. "constants").TEAM_SIZE
local data, run, bot = require(prefix .. "catalog"), require(prefix .. "run"), require(prefix .. "bot")
local engine, mp, shop = require(prefix .. "engine"), require(prefix .. "multiplayer"), require(prefix .. "shop")
local styles, human_counts = {"balanced", "summon", "scaling", "snipe"}, {1, 2, 4, 8}
local groups = {{"动物", data.pets, ""}, {"召唤物", data.tokens, ""}, {"食物", data.foods, "food:"}, {"Perk", data.perks, "perk:"}}
local shelves = {{"pet", "pets", data.pet_by_id}, {"reward", "rewards", data.pet_by_id}, {"food", "foods", data.food_by_id}}
local fields = {buy = {"offer", "target", "reward"}, combine = {"offer", "target", "reward"},
    merge = {"from", "to"}, move = {"from", "to"}, feed = {"offer", "target"},
    freeze = {"kind", "offer", "frozen"}, reroll = {}}
local function integer(value) return math.tointeger(tonumber(value)) end
local function style(index) return styles[(index - 1) % #styles + 1] end
local function describe(def, unit, level)
    unit = unit or def
    local perk = data.perk_by_id[unit.perk or unit.default_perk]
    return ("%s / %s [%s]  攻/血 %s/%s  %s  Perk %s  %s"):format(def.name, def.en_name, def.id,
        unit.attack or "—", unit.health or "—", level and "Lv" .. level or "—",
        perk and (perk.name .. " / " .. perk.en_name) or "—", def.desc[level or 1])
end
local function play(seed)
    local game = run.new(seed, data)
    local function show()
        local store = game.shop
        print(("种子 %d  第 %d 轮  %d/10 胜  %d/5 命  %d 金  T%d")
            :format(seed, store.round, game.wins, game.lives, store.gold, store.tier))
        for index, team in ipairs({store.team, game.opponent}) do
            print(index == 1 and "己方（前到后）" or "对手（前到后）")
            for slot = 1, team_size do
                local unit = team[slot]
                if unit then print(slot, describe(data.pet_by_id[unit.id] or data.token_by_id[unit.id], unit, unit.level)) end
            end
        end
        for _, shelf in ipairs(shelves) do
            for slot, offer in ipairs(store[shelf[2]]) do
                if offer then
                    local def = shelf[3][offer.id]
                    local stats = shelf[1] == "food" and def
                        or {attack = math.min(50, def.attack + store.shop_buff_atk),
                            health = math.min(50, def.health + store.shop_buff_hp), perk = def.default_perk or def.perk}
                    print(shelf[1], slot, offer.cost .. " 金", offer.frozen and "冻结" or "",
                        describe(def, stats, shelf[1] ~= "food" and 1 or nil))
                end
            end
        end
    end
    local help = [[
show | catalog [1|2|3]
buy <货位> [站位] | combine <货位> <队员>
reward <奖励位> [站位] | reward-merge <奖励位> <队员>
sell <队员> | move <来源> <目标> | merge <来源> <目标>
feed <食物位> [队员] | freeze <pet|food|reward> <货位> | reroll
fight | help | quit]]
    local arity = {buy = {1, 2}, combine = {2}, reward = {1, 2}, ["reward-merge"] = {2},
        sell = {1}, move = {2}, merge = {2}, feed = {1, 2}, freeze = {2}, reroll = {0}}
    print("Turtle Pack Arena  ·  help 查看指令，catalog 查看 106 节点")
    show()
    while game.phase ~= "ended" do
        io.write("> ")
        io.flush()
        local line = io.read("*l")
        if not line then break end
        local words = {}
        for word in line:gmatch("%S+") do words[#words + 1] = word end
        local cmd = table.remove(words, 1)
        local argc, limits, a, b = #words, arity[cmd], integer(words[1]), integer(words[2])
        if cmd == "quit" and argc == 0 then break
        elseif cmd == "help" and argc == 0 then print(help)
        elseif cmd == "show" and argc == 0 then show()
        elseif cmd == "catalog" and (argc == 0 or argc == 1 and a and a >= 1 and a <= 3) then
            for index, group in ipairs(groups) do
                print(group[1])
                for _, def in ipairs(group[2]) do print(describe(def, nil, index <= 2 and (a or 1) or nil)) end
            end
        elseif cmd == "fight" and argc == 0 then
            local ok, reason = game:submit()
            if ok then
                local result, counts = game.battle, {}
                for _, event in ipairs(result.events) do counts[event.type] = (counts[event.type] or 0) + 1 end
                local summary = {}
                for kind, count in pairs(counts) do summary[#summary + 1] = kind .. "=" .. count end
                table.sort(summary)
                print(("%s（%s） · %d 次碰撞 · %s"):format(result.outcome, result.status,
                    result.strikes, table.concat(summary, " ")))
                assert(game:settle())
                if game.phase == "ended" then print(("%s · %d 胜 %d 命"):format(game.final, game.wins, game.lives))
                else assert(game:advance()); show() end
            else print("操作失败 · " .. reason) end
        elseif limits and argc >= limits[1] and argc <= (limits[2] or limits[1])
            and (argc == 0 or a or cmd == "freeze") and (argc < 2 or b) then
            local action = ({reward = "buy", ["reward-merge"] = "combine"})[cmd] or cmd
            local ok, reason = game:shop_action(action, cmd == "freeze" and words[1] or a, b, action ~= cmd or nil)
            if ok then show() else print("操作失败 · " .. reason) end
        elseif cmd then print("指令或参数无效。输入 help 查看用法。") end
    end
end
local function prepare(store, policy, apply)
    assert(bot.play_turn(setmetatable({
        apply_action = function(_, ...) return apply(...) end,
        freeze = function(_, ...) return apply("freeze", ...) end,
        move = function(_, ...) return apply("move", ...) end,
        finish_turn = function() return store.team end,
    }, {__index = store}), policy))
end
local function canonical(value)
    local kind = type(value)
    if kind == "table" then
        local keys, fields = {}, {}
        for key, item in pairs(value) do fields[canonical(key)] = item end
        for key in pairs(fields) do keys[#keys + 1] = key end
        table.sort(keys)
        for index, key in ipairs(keys) do keys[index] = key .. canonical(fields[key]) end
        return "{" .. table.concat(keys) .. "}"
    end
    if kind == "number" then return math.type(value) == "integer" and "i" .. value .. ";" or ("n%a;"):format(value) end
    if kind == "boolean" then return value and "t" or "f" end
    assert(kind == "string", "unsupported audit type: " .. kind)
    return "s" .. #value .. ":" .. value
end
local function audit(count, emit_bytes)
    local hash, seen, covered, actions = 0x811c9dc5, {}, {}, 0
    local function digest(value)
        local bytes = canonical(value)
        if emit_bytes then assert(io.write(bytes)); return end
        for index = 1, #bytes do hash = ((hash ~ bytes:byte(index)) * 0x01000193) & 0xffffffff end
    end
    local resolve, apply_action, scope, fuses = engine.resolve, shop.apply_action, "arena", 0
    local stats = {arena = {sum = 0, max = 0, fights = 0}, all = {sum = 0, max = 0, fights = 0}}
    shop.apply_action = function(store, ...)
        assert(apply_action(store, ...))
        actions = actions + 1
        digest({...})
        return true
    end
    engine.resolve = function(...)
        local start = os.clock()
        local result = resolve(...)
        local elapsed = (os.clock() - start) * 1000
        assert(elapsed < 50, ("%s seed %d battle took %.3f ms"):format(scope, result.seed, elapsed))
        for _, totals in ipairs({stats.all, stats[scope]}) do
            totals.sum, totals.max, totals.fights = totals.sum + elapsed, math.max(totals.max, elapsed), totals.fights + 1
        end
        if result.status ~= "resolved" then fuses = fuses + 1 end
        local species = scope == "catalog" and covered or scope == "arena" and seen
        for _, event in ipairs(species and result.events or {}) do
            for _, team in pairs(event.board or {}) do
                for _, unit in ipairs(team) do
                    species[unit.id] = true
                    if scope == "catalog" and unit.perk then covered["perk:" .. unit.perk] = true end
                end
            end
        end
        digest(result)
        return result
    end
    local wins, rounds, style_wins = 0, 0, {}
    for seed = 1, count do
        local policy, game = style(seed), run.new(seed, data)
        while game.phase ~= "ended" do
            assert(game.shop.round <= 100, "Arena round limit exceeded")
            prepare(game.shop, policy, function(...) return game:shop_action(...) end)
            assert(game:submit() and game:settle())
            digest({game.shop:snapshot(), game.wins, game.lives})
            if game.phase ~= "ended" then assert(game:advance()) end
        end
        local won = game.wins == 10 and 1 or 0
        assert(won == 1 and game.final == "win" or game.lives == 0 and game.final == "loss")
        wins, rounds = wins + won, rounds + game.shop.round
        style_wins[policy] = (style_wins[policy] or 0) + won
    end
    scope = "room"
    for seed = 1, 8 do
        local humans = human_counts[(seed - 1) % #human_counts + 1]
        local room = mp.new_room(seed, {seats = 8, catalog = data})
        for player = 1, humans do assert(room:join(player) == player) end
        assert(room:start())
        while room.phase ~= "ended" do
            for player = 1, humans do
                local seat, sequence = room.seats[player], 0
                local function send(action, command)
                    sequence = sequence + 1
                    return assert(room:request(player, {round = room.round, sequence = sequence,
                        action = action, command = command}))
                end
                if seat.active then
                    prepare(seat.store, style(player + seed - 1), function(action, ...)
                        local command = {action = action}
                        for index, key in ipairs(fields[action]) do command[key] = select(index, ...) end
                        return send("shop", command)
                    end)
                    send("ready")
                end
            end
            digest(room:public_snapshot())
            if room.phase ~= "ended" then assert(room:advance()) end
        end
        local view, places = room:public_snapshot(), {}
        assert(#view.seats == 8 and view.human_count == humans and view.bot_count == 8 - humans)
        for _, seat in ipairs(view.seats) do
            local place = seat.place
            assert(place and place >= 1 and place <= 8 and not places[place] and not seat.active)
            places[place] = seat.seat
        end
        assert(places[1] == view.winner)
    end
    local species = 0
    for _ in pairs(seen) do species = species + 1 end
    scope = "catalog"
    for seed = 1, count do
        local level = (seed - 1) % 3 + 1
        for _, list in ipairs({data.pets, data.tokens, data.perks}) do
            for first = 1, #list, 5 do
                local team = {}
                for index = first, math.min(first + 4, #list) do
                    local def = list[index]
                    team[#team + 1] = {id = list == data.perks and "fish" or def.id, level = level,
                        perk = list == data.perks and def.id or nil}
                end
                engine.resolve(team, {{id = "fish", attack = 15, health = 50}}, seed, data)
            end
        end
        for _, food in ipairs(data.foods) do
            local store = shop.new(seed, data)
            assert(store:buy(1))
            store.foods = {}
            assert(store:add_food_offer(food.id) and store:feed(1, 1))
            digest({assert(store:finish_turn()), food.id, store.gold, store.shop_buff_atk, store.shop_buff_hp})
            covered["food:" .. food.id] = true
        end
        for _, group in ipairs(groups) do
            for _, def in ipairs(group[2]) do assert(covered[group[3] .. def.id], def.id) end
        end
        covered = {}
    end
    engine.resolve, shop.apply_action = resolve, apply_action
    if emit_bytes then return end
    print(("Arena runs=%d wins=%d win_rate=%.2f%% avg_rounds=%.2f species=%d/%d")
        :format(count, wins, 100 * wins / count, rounds / count, species, #data.pets + #data.tokens))
    for index, policy in ipairs(styles) do print(("%s wins=%d/%d"):format(policy, style_wins[policy] or 0, (count + 4 - index) // 4)) end
    for _, name in ipairs({"arena", "all"}) do
        local s = stats[name]
        print(("%s battles=%d max_ms=%.3f avg_ms=%.3f"):format(name, s.fights, s.max, s.sum / s.fights))
    end
    print(("Audit rooms=8 nodes=%d/106 fuses=%d actions=%d illegal=0 digest=%08x"):format(data.counts().total, fuses, actions, hash))
end
local value, emit_bytes = integer(arg[1] == "--audit" and arg[2] or arg[1]), #arg == 3 and arg[3] == "--canonical"
if (#arg == 2 or emit_bytes) and arg[1] == "--audit" and value and value > 0 then audit(value, emit_bytes)
elseif #arg == 1 and value then play(value)
else
    io.stderr:write("Usage: lua scripts/play-turtle.lua <seed> | --audit <count> [--canonical]\n")
    os.exit(1)
end
