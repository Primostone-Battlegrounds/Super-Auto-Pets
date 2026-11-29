package.path = "src/?.lua;" .. package.path

local prefix = "autopets.turtle."
local shop = require(prefix .. "shop")
local engine = require(prefix .. "engine")
local function feature(name)
    local ok, module = pcall(require, prefix .. name)
    assert(ok, "M6 requires " .. name .. ": " .. tostring(module))
    return module
end

local function catalog(pets, foods, tokens)
    local function by_id(list)
        local result = {}
        for _, item in ipairs(list) do result[item.id] = item end
        return result
    end
    local function pool(list, first, last)
        local result = {}
        for _, item in ipairs(list) do
            if not item.rare and not item.generated and item.tier >= first and item.tier <= last then
                result[#result + 1] = item
            end
        end
        return result
    end
    return {
        pet_by_id = by_id(pets), food_by_id = by_id(foods), token_by_id = by_id(tokens),
        pets_for_tier = function(tier) return pool(pets, 1, tier) end,
        pets_at_tier = function(tier) return pool(pets, tier, tier) end,
        foods_for_tier = function(tier) return pool(foods, 1, tier) end,
    }
end

local ok, full = pcall(require, prefix .. "catalog")
if not ok then
    local pets = {}
    for tier = 1, 6 do
        for _, pet in ipairs(require(prefix .. "tiers.t" .. tier)) do pets[#pets + 1] = pet end
    end
    full = catalog(pets, require(prefix .. "foods"), require(prefix .. "tokens"))
end
local mirrors = catalog({{id = "mirror", tier = 1, attack = 2, health = 2}}, {}, {})

-- Canonical bytes independent of Lua's hash-table traversal order.
local function bytes(value)
    if type(value) == "string" then return "s" .. #value .. ":" .. value end
    if type(value) ~= "table" then return type(value) .. ":" .. tostring(value) end
    assert(not getmetatable(value), "expected plain transport data")
    local fields = {}
    for key, item in pairs(value) do fields[#fields + 1] = bytes(key) .. "=" .. bytes(item) end
    table.sort(fields)
    return "{" .. table.concat(fields, ";") .. "}"
end

local function same(left, right) assert(bytes(left) == bytes(right), "different canonical bytes") end
local function equal(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return left == right end
    for key, item in pairs(left) do if not equal(item, right[key]) then return false end end
    for key in pairs(right) do if left[key] == nil then return false end end
    return true
end
local tests = {}

function tests.bot()
    local bot = feature("bot")
    local allowed = {buy = true, combine = true, merge = true, feed = true, freeze = true, reroll = true, move = true}
    local styles = {"summon", "scaling", "snipe", "balanced"}
    local recipes, histories = {}, {}
    for _, style in ipairs(styles) do
        local store = shop.new(-812, full)
        assert(#store.team == 0)
        local history, operations = {}, 0
        function store:apply_action(name, ...)
            assert(allowed[name], name)
            local applied, reason = shop.apply_action(self, name, ...)
            assert(applied, name .. ": " .. tostring(reason))
            operations = operations + 1
            assert(self.gold >= 0 and #self.team <= 5)
            return applied
        end
        for round = 1, 6 do
            local before = operations
            local team = assert(bot.play_turn(store, style))
            assert(operations > before and operations - before <= 32)
            assert(store.phase == "battle" and store.round == round and #team > 0)
            for slot, pet in ipairs(team) do
                assert(pet.slot == slot and full.pet_by_id[pet.id])
                assert(pet.attack >= 1 and pet.attack <= 50 and pet.health >= 1 and pet.health <= 50)
            end
            same(team, bot.generate_ghost(full, round, -812, style))
            history[round] = team
            if round < 6 then assert(store:advance_round()) end
        end
        recipes[bytes(history)] = true
        histories[#histories + 1] = history
    end
    local count = 0
    for _ in pairs(recipes) do count = count + 1 end
    assert(count == #styles, "all four policies should produce distinct recipes")
    return histories
end

function tests.ghost()
    local mp, bot = feature("multiplayer"), feature("bot")
    local pool = mp.new_ghost_pool(-41, full)
    local a = bot.generate_ghost(full, 3, 12, "summon")
    local b = bot.generate_ghost(full, 3, 24, "snipe")
    local expected_a, expected_b = shop.copy(a), shop.copy(b)
    for _, team in ipairs({expected_a, expected_b}) do
        for _, pet in ipairs(team) do pet.cake_bonus = nil end
    end
    local meta = {player_id = "a", tags = {"ranked"}}
    assert(pool:submit(3, a, meta))
    assert(pool:submit(3, b, {player_id = "b"}))
    assert(pool:submit(4, b, {player_id = "a"}))
    meta.tags[1] = "changed"
    local team, matched = pool:match(3, -62, "b")
    same(team, expected_a)
    same(matched, {player_id = "a", tags = {"ranked"}})
    team[1].health = -1
    same(pool:match(3, -62, "a"), expected_b)
    same(pool:match(3, -62, "b"), expected_a)
    local fallback, fallback_meta = pool:match(4, 32, "a")
    assert(#fallback > 0 and fallback_meta.bot)
    same(fallback, pool:match(4, 32, "a"))
    local snapshot = pool:serialize()
    local restored = mp.deserialize(snapshot, full)
    same(snapshot, restored:serialize())
    local method_restored = mp.new_ghost_pool(999, full):deserialize(snapshot)
    same(snapshot, method_restored:serialize())
    same(pool:match(6, 1), method_restored:match(6, 1))
    snapshot.rounds[3][1].team[1].health = -1
    for seed = -10, 10 do same(pool:match(3, seed), restored:match(3, seed)) end
    same(pool:match(5, -62), restored:match(5, -62))
    assert(restored:submit(3, b, {player_id = "a"}))
    assert(#restored:serialize().rounds[3] == 2)
    same(restored:match(3, 1, "b"), expected_b)
    local default, source = mp.new_ghost_pool(55):match(1, 21)
    assert(#default > 0 and source.bot)
    assert(not pool:submit(0, a, {}))
    assert(not pool:submit(3, {[1] = a[1], [7] = a[1]}, {}))
    local cyclic = {}
    cyclic.self = cyclic
    assert(not pool:submit(3, a, cyclic))
    return {restored:serialize(), fallback}
end

local function request(room, player, action, command)
    local view = assert(room:snapshot(player))
    return {round = view.round, sequence = view.next_sequence, action = action, command = command}
end

local function send(room, player, action, command)
    return assert(room:request(player, request(room, player, action, command)))
end

local function buy_some(room, player, count)
    for slot = 1, count do
        local state = assert(room:snapshot(player)).shop
        if state.pets[slot] and #state.team < 5 and state.gold >= state.pets[slot].cost then
            send(room, player, "shop", {action = "buy", offer = slot})
        end
    end
end

local function open_room(seed, size, humans, data, lives)
    local room = feature("multiplayer").new_room(seed, {seats = size, catalog = data, starting_lives = lives})
    for player = 1, humans do assert(room:join(player) == player) end
    assert(room:start())
    return room
end

local function assert_places(view, size)
    assert(view.phase == "ended" and view.winner and #view.seats == size)
    local occupied = {}
    for _, seat in ipairs(view.seats) do
        assert(seat.place >= 1 and seat.place <= size and not occupied[seat.place])
        occupied[seat.place] = true
        assert((seat.place == 1) == (seat.seat == view.winner))
    end
end

function tests.duel()
    local room = open_room(-1207, 2, 2, mirrors, 2)
    assert(not room:snapshot("outsider"))
    assert(not room:public_snapshot().shop)
    local before = room:snapshot(2)
    local invalid = request(room, 1, "shop", {action = "buy", offer = 9})
    assert(not room:request(1, invalid))
    invalid.command.offer = 1
    local gap = shop.copy(invalid)
    gap.sequence = 2
    assert(not room:request(1, gap))
    assert(room:request(1, invalid))
    local after = room:snapshot(1)
    assert(room:request(1, invalid))
    same(room:snapshot(1), after)
    invalid.command.offer = 2
    assert(not room:request(1, invalid))
    same(room:snapshot(2), before)
    assert(not after.shop.rng_state and not after.shop.next_uid and not after.seats[2].shop)
    after.shop.team[1].health = -1
    assert(room:snapshot(1).shop.team[1].health == 2)
    buy_some(room, 1, 3)
    buy_some(room, 2, 1)
    send(room, 1, "ready")
    assert(not room:request(1, request(room, 1, "shop", {action = "reroll"})))
    local ready = request(room, 2, "ready")
    assert(room:request(2, ready))
    local left, right = room:snapshot(1), room:snapshot(2)
    assert(left.phase == "settlement" and left.battle.round == 1)
    assert(left.opponent == 2 and right.opponent == 1 and left.lives == 2 and right.lives == 1)
    same(left.battle, right.battle)
    local teams = {[1] = left.shop.team, [2] = right.shop.team}
    same(left.battle.events, engine.resolve(teams[left.battle.left], teams[left.battle.right],
        left.battle.seed, mirrors).events)
    right.battle.events[1].type = "changed"
    same(room:snapshot(2).battle, left.battle)
    assert(room:request(2, ready))
    assert(room:advance())
    assert(room:request(2, ready))
    assert(room:snapshot(2).lives == 1 and room:snapshot(2).battle == nil)
    send(room, 1, "ready")
    send(room, 2, "ready")
    local final = room:public_snapshot()
    assert_places(final, 2)
    assert(final.winner == 1)
    return {final, left.battle}
end

local function eight(seed, humans)
    local room = open_room(seed, 8, humans, full, 3)
    local opening = room:public_snapshot()
    assert(opening.human_count == humans and opening.bot_count == 8 - humans)
    local transcript, standings, first_replay = {opening}, {opening}
    local saw_bye, saw_simultaneous, previous = false, false
    while true do
        local initial = room:public_snapshot()
        if initial.phase == "preparation" then
            for player = 1, humans do
                if room:snapshot(player).active then
                    buy_some(room, player, humans == 8 and (player % 3 + 1) or 3)
                    send(room, player, "ready")
                end
            end
        else initial = assert(previous) end -- A bot-only round settles as soon as the host opens it.
        local settled = room:public_snapshot()
        assert(settled.phase == "settlement" or settled.phase == "ended")
        local least_byes, survivors, zeroed, prior_places = 40, 0, 0, 0
        for _, seat in ipairs(initial.seats) do
            if seat.active then
                least_byes = math.min(least_byes, seat.byes)
                survivors = survivors + 1
            elseif seat.place then
                prior_places = prior_places + 1
            end
        end
        local byes = 0
        for i, seat in ipairs(settled.seats) do
            local prior = initial.seats[i]
            if prior.active and seat.outcome == "bye" then
                byes = byes + 1
                assert(prior.byes == least_byes and seat.byes == prior.byes + 1 and seat.lives == prior.lives)
            end
            if prior.active and seat.lives == 0 then zeroed = zeroed + 1 end
            if prior.active and i <= humans then
                local own = assert(room:snapshot(i))
                first_replay = first_replay or own.battle
                if own.opponent and i < own.opponent and own.opponent <= humans then
                    assert(equal(own.battle, assert(room:snapshot(own.opponent)).battle), "shared replay differs")
                end
                transcript[#transcript + 1] = own
            end
        end
        assert(byes == survivors % 2)
        saw_bye = saw_bye or byes == 1
        if zeroed > 1 then
            saw_simultaneous = true
            for i, seat in ipairs(settled.seats) do
                if initial.seats[i].active and seat.lives == 0 then
                    assert(seat.place >= 9 - prior_places - zeroed and seat.place <= 8 - prior_places)
                end
            end
        end
        transcript[#transcript + 1] = settled
        standings[#standings + 1] = settled
        if settled.phase == "ended" then break end
        previous = settled
        assert(room:advance())
    end
    assert_places(room:public_snapshot(), 8)
    return transcript, saw_bye, saw_simultaneous, {standings, assert(first_replay)}
end

function tests.royale()
    local traces, bye, simultaneous = {}, false, false
    for _, humans in ipairs({1, 2, 8}) do
        local trace, saw_bye, saw_simultaneous, evidence = eight(716 + humans, humans)
        assert(equal(trace, eight(716 + humans, humans)), "same seed produced a different room transcript")
        bye, simultaneous = bye or saw_bye, simultaneous or saw_simultaneous
        traces[#traces + 1] = evidence
    end
    assert(bye and simultaneous, "fixtures must exercise byes and simultaneous eliminations")
    local room = open_room(204, 8, 2, full, 4)
    buy_some(room, 1, 3)
    buy_some(room, 2, 3)
    send(room, 1, "ready")
    send(room, 2, "ready")
    local view = room:snapshot(2)
    assert(view.battle and view.battle.round == view.round)
    same(view, room:snapshot(2)) -- Reconnection uses the authenticated player ID.
    assert(room:leave(1))
    assert(room:snapshot(1).place == 8 and room:snapshot(1).elimination_reason == "forfeit")
    same(room:snapshot(2).battle, view.battle)
    assert(room:advance())
    buy_some(room, 2, 3)
    send(room, 2, "ready")
    local state = room:public_snapshot()
    assert(state.seats[1].place == 8)
    local byes = 0
    for _, seat in ipairs(state.seats) do if seat.outcome == "bye" then byes = byes + 1 end end
    assert(byes == 1)
    return traces
end

function tests.limit()
    local room = open_room(919, 8, 8, mirrors, 5)
    for round = 1, 40 do
        for player = 1, 8 do
            if round == 1 then buy_some(room, player, 1) end
            send(room, player, "ready")
        end
        local view = room:public_snapshot()
        assert(view.round == round)
        for _, seat in ipairs(view.seats) do assert(seat.lives == 5 and seat.outcome == "draw") end
        if round < 40 then assert(view.phase == "settlement" and room:advance()) end
    end
    local final = room:public_snapshot()
    assert_places(final, 8)
    assert(final.reason == "round_limit" and not room:advance())
    local duel = open_room(711, 2, 2, mirrors, 5)
    assert(duel:leave(1))
    local forfeited = duel:public_snapshot()
    assert_places(forfeited, 2)
    assert(forfeited.winner == 2 and forfeited.seats[1].elimination_reason == "forfeit")
    return {final, forfeited}
end

for _, name in ipairs({"bot", "ghost", "duel", "royale", "limit"}) do
    if not arg[1] or arg[1] == name or arg[1] == "--bytes" then
        local evidence = tests[name]()
        if arg[1] == "--bytes" then print(bytes(evidence))
        else print(name .. " ok") end
    end
end
