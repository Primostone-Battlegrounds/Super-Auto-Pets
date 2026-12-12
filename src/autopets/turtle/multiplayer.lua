local rng = require("autopets.rng")
local shop = require("autopets.turtle.shop")
local bot = require("autopets.turtle.bot")
local engine = require("autopets.turtle.engine")
local board = require("autopets.turtle.board")
local team_size = require("autopets.turtle.constants").TEAM_SIZE
local copy = shop.copy
local mp, pool, room = {}, {}, {}
pool.__index, room.__index = pool, room
local function positive(value) return math.type(value) == "integer" and value > 0 end
local function player_id(value) return positive(value) or type(value) == "string" and value ~= "" end
local function clock_time(value) return type(value) == "number" and value >= 0 and value < math.huge end
local function plain(value, seen)
    local kind = type(value)
    if kind == "number" then return value == value and math.abs(value + 0.0) < math.huge end
    if kind ~= "table" then return kind == "string" or kind == "boolean" end
    if seen[value] or getmetatable(value) then return false end
    seen[value] = true
    for key, field in pairs(value) do
        if not (type(key) == "string" or math.type(key) == "integer") or not plain(field, seen) then return false end
    end
    seen[value] = nil
    return true
end

function mp.new_ghost_pool(seed, catalog)
    return setmetatable({seed = rng.new(seed).state, catalog = catalog, rounds = {}}, pool)
end

local function ghost_team(team)
    for slot = 1, team_size do
        local pet = team[slot]
        if pet then pet.cake_bonus = nil end
    end
    return team
end

-- Only submit round snapshots and player IDs validated by the host.
function pool:submit(round, team, meta)
    if meta == nil then meta = {} end
    if not positive(round) or type(team) ~= "table" or not plain(team, {}) or board.count(team) == 0
        or type(meta) ~= "table" or not plain(meta, {}) or meta.player_id ~= nil and not player_id(meta.player_id) then
        return nil, "invalid_ghost"
    end
    for slot, pet in pairs(team) do
        if not board.valid_slot(slot) or type(pet) ~= "table" or type(pet.id) ~= "string"
            or pet.id == "" then return nil, "invalid_ghost" end
    end
    local entries = self.rounds[round] or {}
    local index = #entries + 1
    for i, entry in ipairs(entries) do
        if meta.player_id and entry.meta.player_id == meta.player_id then index = i; break end
    end
    entries[index] = {team = ghost_team(copy(team)), meta = copy(meta)}
    self.rounds[round] = entries
    return true
end

function pool:match(round, seed, exclude_player_id)
    assert(positive(round), "invalid round")
    if type(seed) == "table" then seed = seed:next() end
    local random = rng.salted(self.seed, round, rng.new(seed).state)
    local eligible = {}
    for _, entry in ipairs(self.rounds[round] or {}) do
        if exclude_player_id == nil or entry.meta.player_id ~= exclude_player_id then
            eligible[#eligible + 1] = entry
        end
    end
    if #eligible == 0 then return ghost_team(bot.generate_ghost(self.catalog, round, random:next())), {bot = true} end
    local entry = eligible[random:int(1, #eligible)]
    return copy(entry.team), copy(entry.meta)
end

function pool:serialize()
    local rounds = {}
    for round, entries in pairs(self.rounds) do
        rounds[round] = {}
        for i, entry in ipairs(entries) do
            local team, slots = {}, {}
            for slot = 1, team_size do
                if entry.team[slot] then
                    team[#team + 1], slots[#slots + 1] = copy(entry.team[slot]), slot
                end
            end
            rounds[round][i] = {team = team, slots = slots, meta = copy(entry.meta)}
        end
    end
    return {seed = self.seed, rounds = rounds}
end

function mp.deserialize(data, catalog)
    local result = mp.new_ghost_pool(data.seed, catalog)
    for round, entries in pairs(data.rounds) do
        for _, entry in ipairs(entries) do
            local team = entry.team
            if entry.slots then
                team = {}
                assert(#entry.slots == #entry.team, "invalid_ghost")
                for i, slot in ipairs(entry.slots) do
                    assert(board.valid_slot(slot) and not team[slot], "invalid_ghost")
                    team[slot] = entry.team[i]
                end
            end
            assert(result:submit(round, team, entry.meta))
        end
    end
    return result
end
function pool:deserialize(data) return mp.deserialize(data, self.catalog) end
local styles = {"summon", "scaling", "snipe", "balanced"}
local function bot_turn(seat)
    return bot.play_turn(seat.store, styles[(seat.index - 1) % #styles + 1])
end
local function shuffled(seats, random)
    for i = #seats, 2, -1 do
        local j = random:int(1, i)
        seats[i], seats[j] = seats[j], seats[i]
    end
    return seats
end
local function active(self)
    local seats = {}
    for _, seat in ipairs(self.seats) do if seat.active then seats[#seats + 1] = seat end end
    return seats
end
local function rank(seats, first_place, reason)
    table.sort(seats, function(a, b)
        if a.lives ~= b.lives then return a.lives > b.lives end
        if a.wins ~= b.wins then return a.wins > b.wins end
        return a.tie_break < b.tie_break
    end)
    for i, seat in ipairs(seats) do
        seat.place, seat.active = first_place + i - 1, false
        seat.disconnected, seat.reconnect_deadline = false, nil
        if seat.place ~= 1 then seat.elimination_reason = reason end
    end
end
local function finish(self, survivors, reason)
    rank(survivors, 1, reason)
    self.phase, self.winner, self.reason = "ended", survivors[1].index, reason
end
-- Only the local solo player can request a replay. Other rooms keep all
-- participants' original replays, including both sides of the same pairing.
local function replay_for(self, seat, replay)
    if self.replay_player == nil or seat.player == self.replay_player then return replay end
end
local function settle_if_ready(self)
    local seats = active(self)
    local contenders = #seats
    for _, seat in ipairs(seats) do if not seat.team then return end end
    shuffled(seats, self.pairing_rng)
    if #seats % 2 == 1 then
        local pick = 1
        for i = 2, #seats do if seats[i].byes < seats[pick].byes then pick = i end end
        local bye = table.remove(seats, pick)
        bye.outcome, bye.byes = "bye", bye.byes + 1
        bye.store.last_outcome = "bye"
    end
    local eliminated = {}
    for i = 1, #seats, 2 do
        local left, right = seats[i], seats[i + 1]
        local seed = rng.salted(self.seed, self.round, 0x46494700 + i):next()
        local result = engine.resolve(left.team, right.team, seed, self.catalog)
        local replay = {round = self.round, left = left.index, right = right.index, seed = seed, events = result.events}
        left.battle, right.battle = replay_for(self, left, replay), replay_for(self, right, replay)
        left.opponent, right.opponent = right.index, left.index
        left.outcome = result.outcome
        right.outcome = ({win = "loss", loss = "win", draw = "draw"})[result.outcome]
        left.store.last_outcome, right.store.last_outcome = left.outcome, right.outcome
        for _, seat in ipairs({left, right}) do
            if seat.outcome == "win" then seat.wins = seat.wins + 1 end
            if seat.outcome == "loss" then seat.lives = seat.lives - 1 end
            if seat.lives == 0 then eliminated[#eliminated + 1] = seat end
        end
    end
    rank(eliminated, contenders - #eliminated + 1, "lives_depleted")
    local survivors = active(self)
    self.phase = "settlement"
    if #survivors == 1 then finish(self, survivors, "last_player")
    elseif self.round == 40 then finish(self, survivors, "round_limit") end
end

function mp.new_room(seed, opts)
    opts = opts or {}
    local capacity, lives = opts.seats or 2, opts.starting_lives or 5
    local grace, on_timeout = opts.grace_seconds or 30, opts.on_timeout or "bot_takeover"
    assert((capacity == 2 or capacity == 8) and positive(lives) and clock_time(grace)
        and (on_timeout == "bot_takeover" or on_timeout == "forfeit"), "invalid room configuration")
    return setmetatable({seed = rng.new(seed).state, catalog = opts.catalog or bot.catalog(), capacity = capacity,
        starting_lives = lives, grace_seconds = grace, on_timeout = on_timeout,
        seats = {}, players = {}, replay_player = opts.replay_player, round = 0, phase = "lobby"}, room)
end

function room:join(player)
    if not player_id(player) then return nil, "invalid_player" end
    if self.players[player] then return self.players[player] end
    if self.phase ~= "lobby" then return nil, "wrong_phase" end
    for i = 1, self.capacity do
        if not self.seats[i] then
            self.seats[i], self.players[player] = {index = i, player = player, sequence = 0}, i
            return i
        end
    end
    return nil, "room_full"
end

-- Host opens and advances rounds; clients act with a round and a seat-local sequence.
local function open_round(self)
    self.round, self.phase = self.round + 1, "preparation"
    for _, seat in ipairs(active(self)) do
        if self.round > 1 then
            seat.store.last_outcome = seat.outcome
            assert(seat.store:advance_round())
        end
        seat.team, seat.outcome, seat.battle, seat.opponent, seat.sequence = nil, nil, nil, nil, 0
        if not seat.player or seat.bot_controlled then seat.team = assert(bot_turn(seat)) end
    end
    settle_if_ready(self)
    return true
end

function room:start()
    if self.phase ~= "lobby" then return nil, "wrong_phase" end
    local humans = 0
    for _ in pairs(self.players) do humans = humans + 1 end
    if humans < (self.capacity == 2 and 2 or 1) then return nil, "not_enough_players" end
    self.pairing_rng = rng.salted(self.seed, 0, 0x50414952)
    for i = 1, self.capacity do
        local seat = self.seats[i] or {index = i}
        seat.store = shop.new(rng.salted(self.seed, i, 0x53484f50):next(), self.catalog)
        seat.lives, seat.wins, seat.byes, seat.active = self.starting_lives, 0, 0, true
        self.seats[i] = seat
    end
    for i, seat in ipairs(shuffled(active(self), rng.salted(self.seed, 0, 0x52414e4b))) do seat.tie_break = i end
    return open_round(self)
end

function room:advance()
    if self.phase ~= "settlement" then return nil, "wrong_phase" end
    return open_round(self)
end
local fields = {buy = {"offer", "target", "reward"}, combine = {"offer", "target", "reward"},
    merge = {"from", "to"}, sell = {"target"}, move = {"from", "to"}, reroll = {},
    feed = {"offer", "target"}, freeze = {"kind", "offer", "frozen"}}
local function accepted(slots)
    if slots then return true, nil, slots end
    return true
end
function room:request(player, request)
    local seat = self.seats[self.players[player]]
    if not seat then return nil, "unknown_player" end
    if seat.bot_controlled then return nil, "inactive_player" end
    if seat.disconnected then return nil, "disconnected" end
    if type(request) ~= "table" or not positive(request.round) or not positive(request.sequence) then
        return nil, "invalid_request"
    end
    local name, args, count = request.action, {}, 0
    if name == "shop" then
        local command = request.command
        name = type(command) == "table" and command.action
        if not fields[name] then return nil, "invalid_command" end
        count = #fields[name]
        for i, key in ipairs(fields[name]) do args[i] = command[key] end
    elseif name ~= "ready" then return nil, "invalid_request" end
    local receipt = seat.receipt
    if receipt and request.round == receipt.round and request.sequence == receipt.sequence then
        if name ~= receipt.name then return nil, "sequence_conflict" end
        for i = 1, count do if args[i] ~= receipt.args[i] then return nil, "sequence_conflict" end end
        return true
    end
    if request.round ~= self.round then return nil, "stale_round" end
    if self.phase ~= "preparation" or not seat.active or seat.team then return nil, "wrong_phase" end
    if request.sequence ~= seat.sequence + 1 then return nil, "invalid_sequence" end
    local ok, reason, slots
    if name == "ready" then
        if board.count(seat.store.team) == 0 then return nil, "empty_team" end
        ok, reason = seat.store:finish_turn()
        seat.team = ok
    else
        ok, reason, slots = seat.store:apply_action(name, table.unpack(args, 1, count))
    end
    if not ok then return nil, reason end
    seat.sequence = request.sequence
    seat.receipt = {round = request.round, sequence = request.sequence, name = name, args = args}
    if name == "ready" then settle_if_ready(self) end
    return accepted(slots)
end

local function forfeit(self, seats)
    local contenders = #active(self)
    if #seats == contenders then
        finish(self, seats, "forfeit")
        return
    end
    rank(seats, contenders - #seats + 1, "forfeit")
    local survivors = active(self)
    if #survivors == 1 then finish(self, survivors, "last_player")
    elseif self.phase == "preparation" then settle_if_ready(self) end
end

function room:leave(player)
    local index = self.players[player]
    local seat = self.seats[index]
    if not seat then return nil, "unknown_player" end
    if self.phase == "lobby" then
        self.seats[index], self.players[player] = nil, nil
        return true
    end
    if not seat.active or seat.bot_controlled then return nil, "inactive_player" end
    forfeit(self, {seat})
    return true
end

function room:disconnect(seat_id, now)
    if not clock_time(now) then return nil, "invalid_time" end
    local seat = self.seats[seat_id]
    if not seat or not seat.player or not seat.active or seat.bot_controlled then return nil, "inactive_player" end
    if not seat.disconnected then
        seat.disconnected, seat.reconnect_deadline = true, now + 0.0 + self.grace_seconds
    end
    return true
end

function room:reconnect(seat_id, now)
    if not clock_time(now) then return nil, "invalid_time" end
    local seat = self.seats[seat_id]
    if not seat or not seat.player or not seat.active or seat.bot_controlled then return nil, "inactive_player" end
    if not seat.disconnected then return nil, "not_disconnected" end
    if now >= seat.reconnect_deadline then return nil, "reconnect_expired" end
    seat.disconnected, seat.reconnect_deadline = false, nil
    return self:snapshot(seat.player)
end

function room:advance_clock(now)
    if not clock_time(now) then return nil, "invalid_time" end
    local expired, forfeits = false, {}
    for _, seat in ipairs(self.seats) do
        if seat.active and seat.disconnected and now >= seat.reconnect_deadline then
            expired = true
            if self.on_timeout == "bot_takeover" then
                local team = seat.team or bot_turn(seat)
                if team and board.count(team) > 0 then seat.team, seat.bot_controlled = team, true end
            end
            if not seat.bot_controlled then
                forfeits[#forfeits + 1] = seat
            end
            seat.disconnected, seat.reconnect_deadline = false, nil
        end
    end
    if #forfeits > 0 then forfeit(self, forfeits)
    elseif expired and self.phase == "preparation" then settle_if_ready(self) end
    return true
end
room.tick = room.advance_clock

function room:public_snapshot()
    local view = {phase = self.phase, round = self.round, capacity = self.capacity, seats = {},
        winner = self.winner, reason = self.reason, human_count = 0, bot_count = 0}
    for i = 1, self.capacity do
        local seat = self.seats[i]
        if seat then
            local human = seat.player and not seat.bot_controlled
            view.seats[#view.seats + 1] = {seat = i, kind = human and "human" or "bot",
                lives = seat.lives, wins = seat.wins, place = seat.place, active = seat.active == true,
                ready = seat.team ~= nil, byes = seat.byes, outcome = seat.outcome, opponent = seat.opponent,
                elimination_reason = seat.elimination_reason, disconnected = seat.disconnected == true,
                reconnect_deadline = seat.reconnect_deadline}
            local count = human and "human_count" or "bot_count"
            view[count] = view[count] + 1
        end
    end
    return view
end
room.public_state = room.public_snapshot
function room:snapshot(player)
    local seat = self.seats[self.players[player]]
    if not seat then return nil, "unknown_player" end
    local view = self:public_snapshot()
    view.seat, view.next_sequence = seat.index, seat.sequence + 1
    view.lives, view.place, view.active = seat.lives, seat.place, seat.active == true
    view.opponent, view.elimination_reason = seat.opponent, seat.elimination_reason
    if seat.store then
        view.shop = seat.store:snapshot()
        view.shop.rng_state, view.shop.next_uid = nil, nil
    end
    if seat.battle and seat.battle.round == self.round then view.battle = copy(seat.battle) end
    return view
end
return mp
