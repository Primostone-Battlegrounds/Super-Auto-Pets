-- Dedicated Solo 1+7 AI (solo_room) Full-Match Performance, Full-Catalog & Multi-Run Stress Test.
-- Verifies:
--   1. Full 1+7 AI solo_room matches from Round 1 through final ranking (real 8-team economy,
--      real pairing, real combat, real life loss, elimination, final ranking 1..8).
--   2. Full Turtle Pack catalog (60 regular + 1 rare + 7 tokens = 68 animals/tokens, 27 foods, 11 perks = 106)
--      used in both arena and solo_room (never downgraded to the 18-pet release subset).
--   3. Zero bot ready countdown and zero rendering of unrelated AI-vs-AI battles.
--   4. 10 consecutive full solo_room restarts measuring Lua peak memory (collectgarbage("count")),
--      per-round AI turn latency, zero memory leak, and zero state contamination across restarts.
package.path = "src/?.lua;platform/?.lua;" .. package.path

local client_mod = require("turtle_client_state")
local catalog = require("autopets.turtle.catalog")
local release_data = require("autopets.release_data")

local release_pet_ids = {}
for _, p in ipairs(release_data.pets) do release_pet_ids[p.id] = true end

local function find_affordable_pet(pets)
    for _, o in ipairs(pets or {}) do
        if not o.empty and o.affordable then return o end
    end
end

local function play_full_solo_room_match(c, seed)
    local start_t = os.clock()
    assert(c:start_mode("solo_room", {seed = seed}))
    local init_vm = c:view_model()
    assert(init_vm.mode == "solo_room", "expected solo_room mode")
    assert(init_vm.hud.authority == "local_solo_room", "expected local_solo_room authority")
    assert(init_vm.hud.round == 1 and init_vm.hud.lives == 5 and init_vm.hud.gold == 10)
    assert(init_vm.hud.capacity == 8 and init_vm.hud.alive_count == 8 and #init_vm.standings == 8)
    assert(init_vm.team_name == nil, "team name must reset on restart")
    assert(init_vm.settlement == nil, "settlement must reset on restart")
    assert(init_vm.petpedia.counts.all == 106, "solo_room must expose full 106 Turtle catalog")
    c:close_mode_intro()

    local saw_turtle_only_pet = false
    local rounds_played = 0
    local battle_count = 0
    local bye_count = 0
    local round_latencies_ms = {}
    local peak_kb = collectgarbage("count")
    local first_round_ms = (os.clock() - start_t) * 1000
    round_latencies_ms[#round_latencies_ms + 1] = first_round_ms

    while rounds_played < 45 do
        rounds_played = rounds_played + 1
        local vm = c:view_model()
        assert(vm.screen == "shop", "expected shop screen at round " .. rounds_played)

        -- Verify full Turtle catalog offers appear (not legacy 18-pet release IDs)
        for _, offer in ipairs(vm.shop.pets or {}) do
            if not offer.empty and offer.id then
                assert(catalog.pet_by_id[offer.id] ~= nil, "offer must come from full Turtle catalog: " .. tostring(offer.id))
                if not release_pet_ids[offer.id] then saw_turtle_only_pet = true end
            end
        end

        -- Verify all 7 surviving AI seats already finished their economy decisions during player shop phase
        local room = c.session.room
        for i = 1, 8 do
            local seat = room.seats[i]
            if seat.active and seat.index ~= c.session.seat then
                assert(seat.team ~= nil and #seat.team > 0,
                    string.format("AI seat %d must finish economy before player clicks Battle (round %d)", i, rounds_played))
            end
        end

        -- Simple player economy: buy pets up to 5
        local sv = vm.shop
        while sv.team_size < 5 and sv.gold >= 3 do
            local offer = find_affordable_pet(sv.pets)
            if not offer then break end
            assert(c:buy_pet(offer.index))
            sv = c:view_model().shop
        end

        -- Click Battle: MUST start immediately with ZERO bot countdown and ZERO AI-vs-AI playback
        local ok, tag = c:submit_turn()
        assert(ok, "submit_turn failed at round " .. rounds_played)
        local post_vm = c:view_model()
        assert(post_vm.waiting_opponent == false, "solo_room must have zero bot ready countdown")
        if tag == "bye" then
            bye_count = bye_count + 1
            assert(post_vm.screen == "settlement" and post_vm.settlement.bye == true)
        else
            battle_count = battle_count + 1
            assert(post_vm.screen == "battle", "solo_room must enter battle immediately")
            assert(post_vm.battle.active == true and post_vm.battle.total_commits >= 2)
            -- Confirm loaded battle belongs to human seat only (never an unrelated AI-vs-AI pairing)
            local snap = room:snapshot(c.session.player_id)
            assert(snap.battle and (snap.battle.left == c.session.seat or snap.battle.right == c.session.seat),
                "battle replay must only render human player's own pairing")
            assert(c:skip_battle())
        end

        local cur_kb = collectgarbage("count")
        if cur_kb > peak_kb then peak_kb = cur_kb end

        local st = c:view_model().settlement
        assert(c:view_model().screen == "settlement" and #st.standings == 8)
        if st.ended then break end

        local adv_t = os.clock()
        assert(c:next_round())
        round_latencies_ms[#round_latencies_ms + 1] = (os.clock() - adv_t) * 1000
    end

    local final_st = c:view_model().settlement
    assert(final_st.ended == true, "solo_room match did not finish for player within 45 rounds")
    assert(final_st.place and final_st.place >= 1 and final_st.place <= 8)
    if final_st.can_fast_forward then
        assert(c:fast_forward_room())
        final_st = c:view_model().settlement
    end
    assert(final_st.room_ended == true, "room must reach final ranking")
    assert(final_st.winner_seat and final_st.winner_seat >= 1 and final_st.winner_seat <= 8)
    assert(saw_turtle_only_pet, "solo_room must use full Turtle catalog (never 18-pet release subset)")

    -- Verify complete, valid 1..8 final ranking across all 8 seats
    local seen_places = {}
    for _, row in ipairs(final_st.standings) do
        assert(row.place and row.place >= 1 and row.place <= 8, "invalid final place: " .. tostring(row.place))
        assert(not seen_places[row.place], "duplicate final place: " .. tostring(row.place))
        seen_places[row.place] = true
    end
    for p = 1, 8 do assert(seen_places[p], "missing final rank " .. p) end

    local sum_ms, max_ms = 0, 0
    for _, ms in ipairs(round_latencies_ms) do
        sum_ms = sum_ms + ms
        if ms > max_ms then max_ms = ms end
    end
    return {
        rounds = rounds_played,
        final_round = c.session.room.round,
        place = final_st.place,
        battles = battle_count,
        byes = bye_count,
        avg_ai_round_ms = sum_ms / #round_latencies_ms,
        max_ai_round_ms = max_ms,
        peak_kb = peak_kb,
    }
end

-- Verify Arena also uses full Turtle catalog (68 animals/tokens, 27 foods, 11 perks)
do
    local counts = catalog.counts()
    assert(counts.regular_pets == 60 and counts.rare_pets == 1 and counts.tokens == 7)
    assert(counts.regular_foods + counts.generated_foods == 27 and counts.perks == 11 and counts.total == 106)
    local arena_client = client_mod.new({seed = 701, friend_duel = false})
    assert(arena_client:start_mode("arena", {seed = 701}))
    local avm = arena_client:view_model()
    assert(avm.petpedia.counts.all == 106)
    for _, o in ipairs(avm.shop.pets) do
        if not o.empty then assert(catalog.pet_by_id[o.id] ~= nil) end
    end
end

-- Run 10 consecutive full solo_room matches in a row and measure peak memory & AI round latency
local RUNS = 10
local c = client_mod.new({seed = 1001, friend_duel = false, player_id = "solo_human", player_name = "测试玩家"})

collectgarbage("collect")
collectgarbage("collect")
local initial_kb = collectgarbage("count")

local post_run_kbs = {}
local global_peak_kb = initial_kb
local total_rounds = 0
local total_ai_ms = 0
local max_ai_ms = 0

for i = 1, RUNS do
    local res = play_full_solo_room_match(c, 1000 + i * 37)
    if res.peak_kb > global_peak_kb then global_peak_kb = res.peak_kb end
    total_rounds = total_rounds + res.rounds
    total_ai_ms = total_ai_ms + res.avg_ai_round_ms * res.rounds
    if res.max_ai_round_ms > max_ai_ms then max_ai_ms = res.max_ai_round_ms end

    -- Restart cleanly via abandon + GC check to verify zero state leak
    assert(c:abandon_match())
    collectgarbage("collect")
    collectgarbage("collect")
    post_run_kbs[i] = collectgarbage("count")
end

-- Verify zero unbounded memory growth between run 2 and run 10 (after warm-up caches settle)
local warmup_kb = post_run_kbs[2]
local final_kb = post_run_kbs[RUNS]
local growth_kb = final_kb - warmup_kb
assert(growth_kb < 256, string.format("Possible memory leak across %d solo_room restarts: warmup=%.1fKB final=%.1fKB growth=%.1fKB",
    RUNS, warmup_kb, final_kb, growth_kb))

local avg_ai_ms = total_ai_ms / math.max(1, total_rounds)
print(string.format(
    "SOLO_ROOM_PERF_OK runtime=%s runs=%d total_rounds=%d avg_ai_round_ms=%.3f max_ai_round_ms=%.3f initial_kb=%.1f peak_kb=%.1f post_run2_kb=%.1f post_run10_kb=%.1f growth_kb=%.1f",
    _VERSION, RUNS, total_rounds, avg_ai_ms, max_ai_ms, initial_kb, global_peak_kb, warmup_kb, final_kb, growth_kb
))
