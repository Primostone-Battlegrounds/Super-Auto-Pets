-- Run from the repo root. Use --seed N to replay a failure.
-- Compare --hashes (50 digest rows) and --canonical (the exact normalized
-- payloads behind those rows) between lua5.4 and lua5.3. Both write to stdout.
package.path = "src/?.lua;" .. package.path

local catalog = require("autopets.turtle.catalog")
local engine = require("autopets.turtle.engine")
local shop = require("autopets.turtle.shop")
local bot = require("autopets.turtle.bot")
local multiplayer = require("autopets.turtle.multiplayer")
local juice = require("autopets.juice")
local rng = require("autopets.rng")

local BATTLES, SAMPLE_STEP, TEAM_SIZE = 500, 10, 5
local sides, levels, thresholds = {"player", "enemy"}, {0, 2, 5}, {1, 2, 5, 19, 20, 21, 49, 50}
local formations = {
    {"deer", "whale", "tiger", "parrot"},
    {"hedgehog", "badger", "tiger"},
    {"elephant", "blowfish", "wolverine"},
    {"sheep", "turkey", "fly"},
    {"rooster", "turkey", "tiger"},
    {"rat", "spider", "fly"},
    {"scorpion", "rhino", "hippo"},
    {"skunk", "leopard", "tiger"},
    {"gorilla", "snake", "parrot"},
}
local species, known = {}, {}
for _, formation in ipairs(formations) do
    for _, id in ipairs(formation) do
        assert(catalog.pet_by_id[id], "missing high-risk species: " .. id)
        if not known[id] then species[#species + 1], known[id] = id, true end
    end
end
assert(#catalog.perks == 11, "expected all 11 Turtle perks")

local function stats(random, profile)
    if profile == 1 then return random:int(1, 7), random:int(25, 50) end
    if profile == 2 then return random:int(25, 50), random:int(1, 10) end
    if profile == 3 then
        return thresholds[random:int(1, #thresholds)], thresholds[random:int(1, #thresholds)]
    end
    return random:int(1, 50), random:int(1, 50)
end

local function make_team(random, formation)
    local store, profile = shop.new(random:next(), catalog), random:int(1, 4)
    local first = random:int(1, TEAM_SIZE - #formation + 1)
    store:add_gold(TEAM_SIZE * 3)
    -- Stage the offers to exercise real purchase and end-of-turn skills at any tier.
    for slot = 1, TEAM_SIZE do
        local id = formation[slot - first + 1] or species[random:int(1, #species)]
        store.pets[1] = {id = id, cost = 3, base_cost = 3, frozen = false}
        assert(store:buy(1, slot))
    end
    for _, pet in ipairs(store.team) do
        local attack, health = stats(random, profile)
        store:buff(pet, attack - pet.attack, health - pet.health)
        pet.level = random:int(1, 3)
        pet.xp = levels[pet.level]
        pet.perk = catalog.perks[random:int(1, #catalog.perks)].id
    end
    return assert(store:finish_turn())
end

local function fixture(case)
    local seed = case.seed
    local random = rng.salted(seed, 0x434f4d42, 0x46555a5a)
    local player = make_team(random, formations[(seed - 1) % #formations + 1])
    local enemy = make_team(random, formations[random:int(1, #formations)])
    local ghosts = multiplayer.new_ghost_pool(seed, catalog)
    assert(ghosts:submit(1, player, {player_id = "player"}))
    assert(ghosts:submit(1, enemy, {player_id = "enemy"}))
    local matched, meta = ghosts:match(1, seed, "player")
    assert(meta.player_id == "enemy", "wrong ghost matchup")
    assert(#player == TEAM_SIZE and #matched == TEAM_SIZE, "fixture must be 5v5")
    case.player, case.enemy = player, matched
end

local function describe(team)
    local units = {}
    for slot, pet in ipairs(team or {}) do
        units[slot] = ("%s Lv%d %d/%d %s"):format(pet.id, pet.level, pet.attack, pet.health, pet.perk or "-")
    end
    return table.concat(units, " | ")
end

local issues = {}
local function fail(case, rule, detail, traceback)
    case.failed = true
    local issue = issues[rule]
    if not issue then
        local event = case.event
        issue = {count = 0, seed = case.seed, detail = detail,
            event = event and (" event=%s/%s strike=%s uid=%s id=%s"):format(
                tostring(event.seq), tostring(event.type), tostring(event.strike), tostring(event.uid), tostring(event.id)) or "",
            player = describe(case.player), enemy = describe(case.enemy),
            traceback = traceback or debug.traceback("Invariant failure", 2)}
        issues[rule] = issue
    end
    issue.count = issue.count + 1
    if issue.last_seed ~= case.seed then
        issue.last_seed, issue.battles = case.seed, (issue.battles or 0) + 1
    end
end

local function run_stage(case, rule, fn, ...)
    local ok, result = xpcall(fn, debug.traceback, ...)
    if ok then return result end
    fail(case, rule, "unexpected error", result)
end

local function dense(list)
    local count, length = 0, #list
    for key in pairs(list) do
        if math.type(key) ~= "integer" or key < 1 or key > length then return false end
        count = count + 1
    end
    return count == length
end

local function in_range(value, low, high)
    return type(value) == "number" and math.tointeger(value) ~= nil and value >= low and value <= high
end

local function inspect_board(case, board, pending)
    local units = {}
    for _, side in ipairs(sides) do
        local team = assert(board[side], "missing board side: " .. side)
        if #team > TEAM_SIZE or not dense(team) then
            fail(case, "board_slots", ("%s has an invalid snapshot list of length %d"):format(side, #team))
        end
        local previous = 0
        for index, pet in ipairs(team) do
            local slot = pet.slot
            if not in_range(slot, previous + 1, TEAM_SIZE) or pet.side ~= side then
                fail(case, "board_slots", ("%s entry %d claims an invalid or unordered slot %s[%s]"):format(
                    side, index, tostring(pet.side), tostring(slot)))
            else
                previous = slot
            end
            if not in_range(pet.uid, 1, math.maxinteger) or units[pet.uid] then
                fail(case, "board_uid", ("invalid or duplicate UID %s at %s[%s]"):format(
                    tostring(pet.uid), side, tostring(slot)))
            else
                units[pet.uid] = pet
            end
            -- Lethal hits can leave a zero-HP unit on the board until faint cleanup.
            local dying = pending[pet.uid] and pet.health == 0
            if not dying and (not in_range(pet.attack, 1, 50) or not in_range(pet.health, 1, 50)
                or not in_range(pet.max_health, 1, 50) or not in_range(pet.level, 1, 3)) then
                fail(case, "live_stats", ("%s[%s] %s atk=%s hp=%s max_hp=%s level=%s"):format(side, tostring(slot),
                    tostring(pet.id), tostring(pet.attack), tostring(pet.health), tostring(pet.max_health), tostring(pet.level)))
            end
        end
    end
    return units
end

local function same(left, right)
    if left == right then return true end
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for key, item in pairs(left) do if not same(item, right[key]) then return false end end
    for key in pairs(right) do if left[key] == nil then return false end end
    return true
end

local frames = {start = true, advance = true, damage = true, buff = true, perk = true, summon = true,
    faint = true, swallow = true, transform = true, result = true}
local event_kinds, opened, opened_perks, outcomes = {}, {}, {}, {win = 0, loss = 0, draw = 0}
local function validate_events(case, res)
    local events = res.events
    if not dense(events) or #events < 2 then fail(case, "event_sequence", "expected a dense event stream") end
    assert(events[1].type == "start" and events[1].seed == case.seed, "bad opening event")
    local board, units, history, pending, attacks = events[1].board, {}, {}, {}, {}
    local strike
    for _, side in ipairs(sides) do
        assert(#board[side] == TEAM_SIZE, "opening board must be 5v5")
        for _, pet in ipairs(board[side]) do
            opened[pet.id] = (opened[pet.id] or 0) | (1 << (pet.level - 1))
            if pet.perk then opened_perks[pet.perk] = true end
            if pet.id == "parrot" and pet.copied_id then event_kinds.parrot_copy = true end
        end
    end

    for seq = 1, #events do
        local event = events[seq]
        case.event = event
        if event.seq ~= seq then fail(case, "event_sequence", ("expected seq=%d got %s"):format(seq, tostring(event.seq))) end
        if frames[event.type] and type(event.board) ~= "table" then
            fail(case, "missing_board", "state-changing event has no board")
        end
        if event.strike ~= strike then strike, attacks = event.strike, {} end
        event_kinds[event.type] = true
        if event.type == "skill" then
            attacks = {}
            if event.copied then event_kinds.tiger_copy = true end
        elseif event.type == "attack" then
            attacks[event.uid] = event.target_uid
        elseif event.type == "damage" then
            local target = units[event.uid]
            local source = units[event.source_uid] or history[event.source_uid]
            local primary = event.uid ~= nil and attacks[event.source_uid] == event.uid
            if primary then attacks[event.source_uid] = nil end
            -- The catalog grants Peanut's instant KO only to the primary collision hit.
            if target and source and source.perk == "peanut" and not primary and event.health == 0
                and event.amount > 0 and target.health > event.amount then
                fail(case, "peanut_skill_damage", ("%s UID %d killed %s UID %d with %d damage against %d HP")
                    :format(source.id, source.uid, target.id, target.uid, event.amount, target.health))
            end
            if event.health == 0 then pending[event.uid] = true end
        end

        -- Observational events inherit the last committed board.
        board = event.board or board
        units = inspect_board(case, board, pending)
        -- Faint skills retain their source UID after the source leaves the board.
        for uid, pet in pairs(units) do history[uid] = pet end
        for uid in pairs(pending) do
            if not units[uid] then pending[uid] = nil end
        end
    end

    local last = events[#events]
    if last.type ~= "result" or last.outcome ~= res.outcome or last.status ~= res.status
        or not same(last.board, res.remaining) then
        fail(case, "terminal_event", "last event disagrees with the authoritative result")
    end
    inspect_board(case, res.remaining, {})
    local player, enemy = #res.remaining.player > 0, #res.remaining.enemy > 0
    local expected = player == enemy and "draw" or player and "win" or "loss"
    if (player and enemy) or res.status ~= "resolved" or res.outcome ~= expected then
        fail(case, "outcome", ("expected %s, got %s status=%s survivors=%d/%d"):format(
            expected, tostring(res.outcome), tostring(res.status), #res.remaining.player, #res.remaining.enemy))
    end
    case.event = nil
end

local function validate_replay(case, res)
    local plan = juice.compile(res.events)
    local frame = juice.player(plan).skip_to_end()
    if frame.cursorSeq ~= #res.events or not frame.result or frame.result.outcome ~= res.outcome
        or not same(frame.board, res.remaining) then
        fail(case, "replay_terminal", ("skip_to_end cursor=%s expected=%d or incorrect outcome/board"):format(
            tostring(frame.cursorSeq), #res.events))
        return false
    end
    return true
end

-- Canonicalize the full engine input/result, including ordered events and every
-- board field. FNV-1a uses only the low 32 bits on both integer widths.
local function canonical(value)
    local kind = type(value)
    if kind == "table" then
        local fields = {}
        for key, item in pairs(value) do fields[#fields + 1] = canonical(key) .. canonical(item) end
        table.sort(fields)
        return "{" .. table.concat(fields) .. "}"
    end
    if kind == "number" then
        local integer = math.tointeger(value)
        return "n" .. (integer and ("%d"):format(integer) or ("%a"):format(value)) .. ";"
    end
    if kind == "boolean" then return value and "t" or "f" end
    assert(kind == "string", "unsupported canonical type: " .. kind)
    return "s" .. #value .. ":" .. value
end

local function export(case, res, include_bytes)
    local bytes = canonical({case.player, case.enemy, res})
    local digest = 0x811c9dc5
    for i = 1, #bytes do digest = ((digest ~ bytes:byte(i)) * 0x01000193) & 0xffffffff end
    local header = ("seed=%03d fnv1a=%08x bytes=%d"):format(case.seed, digest, #bytes)
    print(include_bytes and (header .. " " .. bytes) or header)
end

local function report_issues()
    local rules = {}
    for rule in pairs(issues) do rules[#rules + 1] = rule end
    table.sort(rules)
    for _, rule in ipairs(rules) do
        local issue = issues[rule]
        io.stderr:write(("%s: hits=%d battles=%d first_seed=%d%s\n%s\nplayer: %s\nenemy: %s\n%s\n")
            :format(rule, issue.count, issue.battles, issue.seed, issue.event, issue.detail,
                issue.player, issue.enemy, issue.traceback))
    end
end

local mode = arg[1]
local parity = mode == "--hashes" or mode == "--canonical"
local first, last, step = 1, BATTLES, parity and SAMPLE_STEP or 1
if mode == "--seed" then
    first = assert(math.tointeger(tonumber(arg[2])), "--seed requires an integer")
    assert(first >= 1 and first <= BATTLES and #arg == 2, "seed outside fuzz corpus")
    last = first
else
    assert((parity and #arg == 1) or #arg == 0, "usage: [--seed N | --hashes | --canonical]")
end

if not mode then
    assert(bot.catalog() == catalog, "bot must use the real Turtle catalog")
    local pool = multiplayer.new_ghost_pool(1, catalog)
    local ghost, meta = pool:match(1, 1, "player")
    assert(meta.bot and #ghost > 0 and #ghost <= TEAM_SIZE, "empty pool must exercise the Turtle bot fallback")
end

local resolved, events, failures, replayed, max_ms = 0, 0, 0, 0, 0
for seed = first, last, step do
    local case = {seed = seed}
    run_stage(case, "fixture_error", fixture, case)
    if case.player then
        local before = os.clock()
        local res = run_stage(case, "engine_error", engine.resolve, case.player, case.enemy, seed, catalog)
        local elapsed = (os.clock() - before) * 1000
        max_ms = math.max(max_ms, elapsed)
        if not parity and elapsed >= 50 then fail(case, "battle_time", ("%.3f ms >= 50 ms"):format(elapsed)) end
        if res then
            resolved, events = resolved + 1, events + #res.events
            if outcomes[res.outcome] then outcomes[res.outcome] = outcomes[res.outcome] + 1 end
            if parity then
                export(case, res, mode == "--canonical")
            else
                run_stage(case, "event_validation_error", validate_events, case, res)
                case.event = nil
                if run_stage(case, "replay_error", validate_replay, case, res) then replayed = replayed + 1 end
            end
        end
    end
    if case.failed then failures = failures + 1 end
end

if not parity then
    if not mode then
        local coverage = {seed = 0}
        for _, id in ipairs(species) do
            if opened[id] ~= 7 then fail(coverage, "coverage", id .. " did not open at all three levels") end
        end
        for _, perk in ipairs(catalog.perks) do
            if not opened_perks[perk.id] then fail(coverage, "coverage", "missing perk: " .. perk.id) end
        end
        for _, kind in ipairs({"swallow", "summon", "snipe", "knock_out", "tiger_copy", "parrot_copy"}) do
            if not event_kinds[kind] then fail(coverage, "coverage", "missing interaction: " .. kind) end
        end
    end
    print(("%s combo fuzz: battles=%d/%d events=%d replays=%d max_engine_ms=%.3f failed_battles=%d win=%d loss=%d draw=%d")
        :format(_VERSION, resolved, last - first + 1, events, replayed, max_ms, failures,
            outcomes.win, outcomes.loss, outcomes.draw))
end
report_issues()
if next(issues) then os.exit(1) end
