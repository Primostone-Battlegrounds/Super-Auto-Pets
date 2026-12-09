package.path = "src/?.lua;platform/?.lua;" .. package.path
local semantic_text = require("tests.support.semantic_ui_text")

local client_mod = require("turtle_client_state")
local catalog = require("autopets.turtle.catalog")
local art_turtle = require("autopets.art_turtle")

local tests = {}

local function assert_chinese_error(expected_reason, ok, reason, msg)
    assert(not ok, "expected failure, got ok")
    if expected_reason then
        assert(reason == expected_reason, "expected reason " .. expected_reason .. ", got " .. tostring(reason))
    end
    assert(type(msg) == "string" and #msg > 0, "expected non-empty friendly message")
end

local function has_feedback(events, kind)
    for _, ev in ipairs(events) do
        if ev.kind == kind then return ev end
    end
    return nil
end

local function find_offer(list, predicate)
    for _, offer in ipairs(list or {}) do
        if not offer.empty and (not predicate or predicate(offer)) then
            return offer
        end
    end
    return nil
end

local function find_same_pair(team)
    for i = 1, #team do
        for j = i + 1, #team do
            if team[i].id == team[j].id then return i, j end
        end
    end
end

-- 1. Petpedia 106/106 exhaustive validation + pagination + search + screen return
function tests.petpedia_106_complete()
    local c = client_mod.new({seed = 11})
    assert(c:view_model().screen == "lobby")
    assert(c:open_petpedia())
    local vm = c:view_model()
    assert(vm.screen == "petpedia")
    local counts = vm.petpedia.counts
    assert(counts.all == 106, "expected 106 total items, got " .. tostring(counts.all))
    assert(counts.pets == 60, "expected 60 regular pets")
    assert(counts.rare == 1, "expected 1 rare pet")
    assert(counts.tokens == 7, "expected 7 tokens")
    assert(counts.foods == 27, "expected 27 foods")
    assert(counts.foods_regular == 18 and counts.foods_generated == 9)
    assert(counts.perks == 11, "expected 11 perks")
    for tier = 1, 6 do
        assert(counts["t" .. tier] == 10, "expected 10 pets in T" .. tier)
    end

    -- Paginate across all 106 items and validate every single entry
    local seen, visited = {}, 0
    local total_pages = vm.petpedia.total_pages
    assert(total_pages == 14, "expected 14 pages at page_size=8, got " .. tostring(total_pages))
    local group = 1
    for page = 1, total_pages do
        c:set_petpedia_filter({page = page})
        local p = c:view_model().petpedia
        assert(p.page == page and p.has_prev == (page > 1) and p.has_next == (page < total_pages))
        assert(#p.items > 0 and #p.items <= 8)
        for _, item in ipairs(p.items) do
            local tier = item.tier == 0 and 7 or item.tier
            assert(tier >= group, "Catalog rows must keep tier groups contiguous with non-tier equipment last")
            group = tier
            local key = item.art_kind .. ":" .. item.id
            assert(not seen[key], "duplicate petpedia entry: " .. key)
            seen[key] = true
            visited = visited + 1
            assert(type(item.id) == "string" and #item.id > 0)
            assert(type(item.name) == "string" and #item.name > 0, "missing zh name for " .. key)
            assert(type(item.en_name) == "string" and #item.en_name > 0, "missing en name for " .. key)
            assert(type(item.art_id) == "string" and #item.art_id > 0)
            assert(item.art_layer_count > 0, "missing art layers for " .. key)
            assert(art_turtle.get(item.art_id, item.art_kind) ~= nil, "invalid art ref for " .. key)
            assert(type(item.desc) == "table" and #item.desc == 3)
            for lv = 1, 3 do
                assert(type(item.desc[lv]) == "string" and #item.desc[lv] > 0, "empty desc lv" .. lv .. " for " .. key)
            end
        end
    end
    assert(visited == 106, "expected to visit 106 unique entries, got " .. tostring(visited))

    -- Category filters & search & detail tooltip
    c:set_petpedia_filter({category = "rare"})
    local rare_vm = c:view_model().petpedia
    assert(rare_vm.total == 1 and rare_vm.items[1].id == "sloth")
    assert(c:select_petpedia_item("sloth", "pet"))
    local sel = c:view_model().petpedia.selected
    assert(sel and sel.id == "sloth" and sel.name == "树懒" and sel.en_name == "Sloth")

    c:set_petpedia_filter({category = "tokens"})
    assert(c:view_model().petpedia.total == 7)
    c:set_petpedia_filter({category = "foods"})
    assert(c:view_model().petpedia.total == 27)
    c:set_petpedia_filter({category = "perks"})
    assert(c:view_model().petpedia.total == 11)
    c:set_petpedia_filter({category = "all", search = "Sloth"})
    assert(c:view_model().petpedia.total == 1 and c:view_model().petpedia.items[1].id == "sloth")

    assert(c:close_petpedia())
    assert(c:view_model().screen == "lobby")
end

function tests.solo_switch_and_full_petpedia()
    local c = client_mod.new({friend_duel = false})
    local modes = c:view_model().lobby.modes
    assert(#modes == 2 and modes[1].id == "arena" and modes[2].id == "solo_room")
    assert_chinese_error("mode_unavailable", c:start_mode("friend_duel"))
    assert_chinese_error("invalid_mode", c:start_mode("room"))
    assert(c:view_model().screen == "lobby" and c.session == nil)

    -- Both Friend OFF and Friend ON MUST retain full 106-entry Turtle Pack Petpedia
    assert(c:open_petpedia({page_size = 6}))
    local ped = c:view_model().petpedia
    assert(ped.counts.all == 106 and ped.counts.pets == 60 and ped.counts.rare == 1
        and ped.counts.tokens == 7 and ped.counts.foods == 27 and ped.counts.perks == 11)
    assert(c:select_petpedia_item("sloth", "pet"))
    assert(c:view_model().petpedia.selected.id == "sloth")
    assert(c:close_petpedia() and c:view_model().screen == "lobby")

    assert(c:start_mode("solo_room", {seed = 77}))
    assert(c:view_model().mode == "solo_room" and c:view_model().hud.authority == "local_solo_room")
    assert(c:start_mode("arena", {seed = 78}))
    assert(c:view_model().mode == "arena" and c:view_model().hud.authority == "local_arena")
end

-- 2. Settings modal overlay, lobby guide, and error handling / lobby continue recovery
function tests.settings_errors_and_continue()
    local c = client_mod.new({seed = 19})
    assert(not c:can_continue())
    assert(c:toggle_guide(true) == true)
    assert(c:view_model().guide_open == true and #c:view_model().lobby.guide_steps >= 4)
    assert(c:toggle_guide(false) == false)

    -- Invalid mode & invalid settings
    assert_chinese_error("invalid_mode", c:start_mode("unknown_mode"))
    assert_chinese_error("invalid_speed", c:update_settings({default_speed = 9}))
    assert(c:update_settings({sound_enabled = false, screen_shake = false, default_speed = 2, beginner_tips = true}))
    assert(c:open_settings())
    local vm = c:view_model()
    assert(vm.screen == "lobby" and vm.settings_open == true and vm.effective_screen == "settings")
    assert(vm.settings.sound_enabled == false and vm.settings.screen_shake == false and vm.settings.default_speed == 2)
    assert(c:close_settings())
    assert(c:view_model().effective_screen == "lobby")

    -- Start arena, check empty-team battle guard
    assert(c:start_mode("arena", {seed = 23}))
    c:drain_feedback()
    assert_chinese_error("empty_team", c:submit_turn())
    local errs = c:drain_feedback()
    assert(has_feedback(errs, "error") ~= nil)
    assert(c:view_model().screen == "shop")

    -- Buy one pet, test invalid single-target food & invalid merge & insufficient gold
    assert(c:buy_pet(1))
    local food = find_offer(c:view_model().shop.foods)
    if food and not food.auto_target then
        assert_chinese_error("invalid_position", c:feed_food(food.index, nil))
    end
    assert_chinese_error("missing_offer", c:feed_food(99, 1))
    assert_chinese_error("missing_offer", c:buy_pet(99))
    assert_chinese_error("invalid_position", c:sell_pet(5))

    -- Drain gold via rerolls to verify insufficient_gold friendly error
    while c:view_model().shop.gold >= 3 do assert(c:reroll()) end
    assert_chinese_error("insufficient_gold", c:buy_pet(2))
    while c:view_model().shop.gold >= 1 do assert(c:reroll()) end
    assert_chinese_error("insufficient_gold", c:reroll())

    -- Return to lobby -> open petpedia -> continue back to exact shop state
    local saved_round = c:view_model().hud.round
    local saved_team = c:view_model().shop.team_size
    assert(c:return_to_lobby())
    assert(c:view_model().screen == "lobby" and c:can_continue() == true)
    assert(c:open_petpedia())
    assert(c:close_petpedia())
    assert(c:view_model().screen == "lobby")
    assert(c:continue_match())
    assert(c:view_model().screen == "shop")
    assert(c:view_model().hud.round == saved_round and c:view_model().shop.team_size == saved_team)
end

-- 3. Full Arena lifecycle: buy/sell/reroll/freeze/move/feed/merge/level-up/reward + battle controls + end + restart
function tests.arena_full_lifecycle()
    local c = client_mod.new({seed = 101, auto_enter_settlement = true})
    assert(c:start_mode("arena", {seed = 101}))
    c:drain_feedback()

    -- Click-select shop pet -> verify Tooltip ViewModel -> click team slot 1 to buy
    local ok, status = c:click_shop_slot("pet", 1)
    assert(ok and status == "selected")
    local tip = c:view_model().shop.tooltip
    assert(tip and tip.name and #tip.hints >= 1 and #tip.desc == 3)
    assert(c:click_shop_slot("team", 1))
    assert(has_feedback(c:drain_feedback(), "buy"))

    -- Drag-drop second pet to team slot 2, swap 1 <-> 2, freeze pet 3 & food 1, reroll preserving frozen
    assert(c:drop_shop_item("pet", 2, "team", 2))
    local t_before = c:view_model().shop.team
    local id1, id2 = t_before[1].id, t_before[2].id
    assert(c:drop_shop_item("team", 1, "team", 2))
    assert(has_feedback(c:drain_feedback(), "swap"))
    local t_after = c:view_model().shop.team
    assert(t_after[1].id == id2 and t_after[2].id == id1)

    local frozen_pet_id = c:view_model().shop.pets[3].id
    assert(c:toggle_freeze("pet", 3))
    assert(has_feedback(c:drain_feedback(), "freeze"))
    assert(c:view_model().shop.pets[3].frozen == true)
    assert(c:reroll())
    assert(has_feedback(c:drain_feedback(), "reroll"))
    assert(c:view_model().shop.pets[3].id == frozen_pet_id and c:view_model().shop.pets[3].frozen == true)
    assert(c:toggle_freeze("pet", 3))
    assert(has_feedback(c:drain_feedback(), "unfreeze"))

    -- Sell slot 2 pet and verify gold delta + sell feedback
    local gold_before = c:view_model().shop.gold
    assert(c:drop_shop_item("team", 2, "sell"))
    local sell_ev = has_feedback(c:drain_feedback(), "sell")
    assert(sell_ev and c:view_model().shop.gold > gold_before)

    -- Test battle playback controls: 1x/2x/3x, pause, step next/prev, replay, update to settlement
    assert(c:submit_turn())
    assert(c:view_model().screen == "battle")
    assert(c:set_battle_speed(1))
    assert(c:set_battle_speed(2))
    assert(c:set_battle_speed(3))
    assert_chinese_error("invalid_speed", c:set_battle_speed(4))

    assert(c:toggle_battle_pause() == true)
    local t0 = c:view_model().battle.elapsed_ms
    c:update(0.25)
    assert(c:view_model().battle.elapsed_ms == t0, "paused battle should not advance")
    assert(c:toggle_battle_pause() == false)

    c:step_battle_next()
    local c1 = c:view_model().battle.commit_index
    assert(c1 >= 1)
    c:step_battle_next()
    local c2 = c:view_model().battle.commit_index
    assert(c2 >= c1)
    c:step_battle_prev()
    assert(c:view_model().battle.commit_index == c1)

    assert(c:replay_battle())
    assert(c:view_model().battle.elapsed_ms == 0 and c:view_model().battle.paused == false)
    local steps = 0
    while c:view_model().screen == "battle" and steps < 500 do
        c:update(0.05)
        steps = steps + 1
    end
    assert(c:view_model().screen == "settlement", "battle should auto-enter settlement after completion")
    assert(c:view_model().settlement.can_replay_battle == true)

    -- Replay from settlement, then skip straight back to settlement
    assert(c:replay_battle())
    assert(c:view_model().screen == "battle")
    assert(c:skip_battle())
    assert(c:view_model().screen == "settlement")

    -- Progress multi-round until merge/level_up/reward & match end (10 wins or 0 lives)
    local saw_level_up, saw_reward, saw_feed, rounds = false, false, false, 1
    while not c:view_model().settlement.ended and rounds < 40 do
        assert(c:next_round())
        rounds = rounds + 1
        assert(c:view_model().screen == "shop")
        -- Dynamic slot count verification
        local expected_pet_slots = rounds < 5 and 3 or rounds < 9 and 4 or 5
        local expected_food_slots = rounds < 3 and 1 or 2
        assert(c:view_model().shop.pet_slots == expected_pet_slots)
        assert(c:view_model().shop.food_slots == expected_food_slots)

        -- Try in-team merge if duplicates exist
        local i1, i2 = find_same_pair(c:view_model().shop.team)
        if i1 and i2 then
            c:drain_feedback()
            if c:merge_team_pets(i2, i1) then
                local evs = c:drain_feedback()
                if has_feedback(evs, "level_up") then saw_level_up = true end
                if has_feedback(evs, "reward") then saw_reward = true end
            end
        end

        -- Try buying/combining pets & rewards & feeding
        for _ = 1, 6 do
            local sv = c:view_model().shop
            if sv.gold < 3 then break end
            local acted = false
            -- Buy reward if available and space exists
            if #sv.rewards > 0 and sv.team_size < 5 and sv.gold >= sv.rewards[1].cost then
                if c:buy_pet(1, nil, true) then acted = true end
            end
            -- Combine matching shop pet to chase level-up
            if not acted then
                for _, offer in ipairs(sv.pets) do
                    if not offer.empty and offer.can_combine and sv.gold >= offer.cost then
                        for _, ally in ipairs(sv.team) do
                            if ally.id == offer.id and ally.level < 3 then
                                c:drain_feedback()
                                if c:combine_pet(offer.index, ally.slot, false) then
                                    local evs = c:drain_feedback()
                                    if has_feedback(evs, "level_up") then saw_level_up = true end
                                    if has_feedback(evs, "reward") then saw_reward = true end
                                    acted = true
                                    break
                                end
                            end
                        end
                    end
                    if acted then break end
                end
            end
            -- Otherwise buy into empty slot or feed food
            if not acted and sv.team_size < 5 then
                local p_off = find_offer(sv.pets, function(o) return o.affordable end)
                if p_off and c:buy_pet(p_off.index) then acted = true end
            end
            if not acted then
                local f_off = find_offer(sv.foods, function(o) return o.affordable and o.id ~= "sleeping_pill" end)
                if f_off and sv.team_size > 0 then
                    c:drain_feedback()
                    local target = f_off.auto_target and nil or 1
                    if c:feed_food(f_off.index, target) then
                        if has_feedback(c:drain_feedback(), "feed") then saw_feed = true end
                        acted = true
                    end
                end
            end
            if not acted and sv.gold >= 4 then acted = c:reroll() == true end
            if not acted then break end
        end

        assert(c:submit_turn())
        assert(c:skip_battle())
    end
    local final_s = c:view_model().settlement
    assert(final_s.ended == true, "arena should terminate within 40 rounds")
    assert(final_s.wins == 10 or final_s.lives == 0)
    assert(not c:can_continue(), "ended arena should not be continuable")
    assert_chinese_error("match_ended", c:next_round())
    assert(saw_feed, "expected at least one food feed during arena run")

    -- Verify restart picks a fresh seed and returns cleanly to round 1 shop
    local old_seed = c.session.seed
    assert(c:restart())
    assert(c.session.seed ~= old_seed)
    assert(c:view_model().screen == "shop" and c:view_model().hud.round == 1 and c:view_model().hud.lives == 5)
    -- Verify level_up/reward explicitly if RNG didn't hit a triple in this run
    if not (saw_level_up and saw_reward) then
        local c2 = client_mod.new({seed = 101})
        assert(c2:start_mode("arena", {seed = 101}))
        local target_id
        for _ = 1, 20 do
            local sv = c2:view_model().shop
            if not target_id then
                assert(c2:buy_pet(1))
                target_id = c2:view_model().shop.team[1].id
            end
            for _, o in ipairs(c2:view_model().shop.pets) do
                if not o.empty and o.id == target_id and c2:view_model().shop.gold >= o.cost then
                    c2:drain_feedback()
                    assert(c2:combine_pet(o.index, 1, false))
                    local evs = c2:drain_feedback()
                    if has_feedback(evs, "level_up") then saw_level_up = true end
                    if has_feedback(evs, "reward") then saw_reward = true end
                end
            end
            if saw_level_up and saw_reward then break end
            if c2:view_model().shop.gold >= 4 then
                assert(c2:reroll())
            else
                assert(c2:submit_turn() and c2:skip_battle())
                if c2:view_model().settlement.ended then break end
                assert(c2:next_round())
            end
        end
    end
    assert(saw_level_up and saw_reward, "expected merge level_up and reward offer to trigger")
end

-- 4. Special foods: Sleeping Pill faint + auto-target foods (salad_bowl/sushi/pizza/canned_food)
function tests.special_foods_pill_and_group()
    local c = client_mod.new({seed = 77})
    assert(c:start_mode("arena", {seed = 77}))
    local shop = c.session.run.shop
    -- Advance to round 7 (Tier 4) so canned_food, salad_bowl, sleeping_pill are all in legal pool
    assert(c:buy_pet(1))
    assert(c:buy_pet(2))
    -- Use public shop offer APIs on the underlying round shop only to stage exact food offers for deterministic check
    local function add_food_slot(id, cost)
        local offer = shop:add_food_offer(id, {cost = cost})
        for i, item in ipairs(shop.foods) do
            if item == offer then return i end
        end
        error("food offer not found: " .. id)
    end
    local pill_slot = add_food_slot("sleeping_pill", 1)
    local pill_target_uid, survivor_uid = shop.team[1].uid, shop.team[2].uid
    c:drain_feedback()
    assert(c:feed_food(pill_slot, 1))
    local evs = c:drain_feedback()
    assert(has_feedback(evs, "feed") and has_feedback(evs, "faint"), "sleeping pill must emit feed + faint feedback")
    -- The consumer leaves its original slot and can only be replaced by a legal summon.
    assert(not shop.team[1] or shop.team[1].uid ~= pill_target_uid)
    assert(shop.team[2] and shop.team[2].uid == survivor_uid, "pill must preserve the remaining slot")

    -- Test canned_food (no target needed) & salad_bowl (auto random targets via double-click or nil target)
    local canned_slot = add_food_slot("canned_food", 1)
    local buff_before = shop.shop_buff_atk
    assert(c:feed_food(canned_slot, nil))
    assert(shop.shop_buff_atk == buff_before + 1)

    local salad_slot = add_food_slot("salad_bowl", 1)
    -- Double click auto-target food to auto-apply
    assert(c:click_shop_slot("food", salad_slot))
    assert(c:click_shop_slot("food", salad_slot))
    assert(has_feedback(c:drain_feedback(), "feed"))

    shop:add_gold(5)
    local sushi_slot = add_food_slot("sushi", 1)
    assert(c:feed_food(sushi_slot, nil))
    local pizza_slot = add_food_slot("pizza", 1)
    assert(c:drop_shop_item("food", pizza_slot, "board", nil))
    assert(has_feedback(c:drain_feedback(), "feed"))

    -- Also verify full-team (5/5) buy error & invalid merge error with friendly Chinese messages
    local c_full = client_mod.new({seed = 88})
    assert(c_full:start_mode("arena", {seed = 88}))
    local s_full = c_full.session.run.shop
    -- Fill 5 distinct slots across rounds or gold
    s_full:add_gold(20)
    for _ = 1, 5 do
        local offer = find_offer(c_full:view_model().shop.pets, function(o) return o.affordable end)
        if not offer then assert(c_full:reroll()); offer = find_offer(c_full:view_model().shop.pets) end
        assert(c_full:buy_pet(offer.index))
    end
    assert(c_full:view_model().shop.team_size == 5)
    local extra = find_offer(c_full:view_model().shop.pets)
    if not extra then assert(c_full:reroll()); extra = find_offer(c_full:view_model().shop.pets) end
    assert_chinese_error("invalid_position", c_full:buy_pet(extra.index))
    local team_full = c_full:view_model().shop.team
    for i = 2, #team_full do
        if team_full[i].id ~= team_full[1].id then
            assert_chinese_error("invalid_merge", c_full:merge_team_pets(i, 1))
            break
        end
    end
end

-- 5. Friend 1v1 Duel mode (both bot-backed local duel AND remote 2-human hook)
function tests.duel_1v1_lifecycle()
    local c = client_mod.new({seed = 303})
    assert(c:start_mode("friend_duel", {seed = 303}))
    local vm = c:view_model()
    assert(vm.mode == "friend_duel" and vm.screen == "shop")
    assert(#vm.standings == 2 and vm.hud.lives == 5 and vm.hud.capacity == 2)

    local rounds = 0
    while rounds < 45 do
        rounds = rounds + 1
        local sv = c:view_model().shop
        while sv.team_size < 5 and sv.gold >= 3 do
            local offer = find_offer(sv.pets, function(o) return o.affordable end)
            if not offer then break end
            assert(c:buy_pet(offer.index))
            sv = c:view_model().shop
        end
        local my_front_id = c:view_model().shop.team[1].id
        assert(c:submit_turn())
        assert(c:view_model().screen == "battle")
        -- Verify local-perspective mirroring: player's own team is always on board.player!
        local b_board = c:view_model().battle.board
        assert(#b_board.player > 0 and b_board.player[1].id == my_front_id,
            "duel battle must always place local player on board.player")
        assert(c:skip_battle())
        local st = c:view_model().settlement
        assert(c:view_model().screen == "settlement" and #st.standings == 2)
        if st.ended then break end
        assert(c:next_round())
    end
    assert(c:view_model().settlement.ended == true, "1v1 duel should terminate cleanly")
    assert(c:view_model().settlement.place == 1 or c:view_model().settlement.place == 2)
    assert(c:restart())
    assert(c:view_model().screen == "shop" and c:view_model().hud.round == 1 and c:view_model().hud.lives == 5)

    -- Remote 2-human duel hook test
    local remote = client_mod.new({seed = 404, player_id = "host_p1"})
    assert(remote:start_mode("friend_duel", {seed = 404, remote_opponent = true, opponent_id = "friend_p2"}))
    assert(remote:buy_pet(1))
    local ok, wait_tag = remote:submit_turn()
    assert(ok and wait_tag == "waiting_opponent" and remote:view_model().waiting_opponent == true)
    -- Remote friend buys pet 1 and readies
    assert(remote:submit_remote_request("friend_p2", {round = 1, sequence = 1, action = "shop", command = {action = "buy", offer = 1}}))
    assert(remote:submit_remote_request("friend_p2", {round = 1, sequence = 2, action = "ready"}))
    assert(remote:view_model().screen == "battle" and remote:view_model().waiting_opponent == false)
    assert(remote:skip_battle())
    assert(remote:view_model().screen == "settlement")
end

-- 6. 8-Player Battle Royale Room: 7 bots, leaderboard sync, disconnect/reconnect, eliminations & final rank
function tests.room_8p_lifecycle()
    local c = client_mod.new({seed = 505, player_id = "royale_me", player_name = "测试玩家"})
    assert(c:start_mode("solo_room", {seed = 505}))
    local vm = c:view_model()
    assert(vm.mode == "solo_room" and vm.screen == "shop")
    assert(#vm.standings == 8 and vm.hud.capacity == 8 and vm.hud.alive_count == 8)

    -- Disconnect / blocked shop / reconnect recovery hook
    assert(c:disconnect_player(5))
    assert(c:view_model().hud.disconnected == true)
    assert_chinese_error("disconnected", c:buy_pet(1))
    local rec = c:reconnect_player(10)
    assert(type(rec) == "table" and c:view_model().hud.disconnected == false)

    local rounds = 0
    while rounds < 45 do
        rounds = rounds + 1
        local sv = c:view_model().shop
        while sv.team_size < 5 and sv.gold >= 3 do
            local offer = find_offer(sv.pets, function(o) return o.affordable end)
            if not offer then break end
            assert(c:buy_pet(offer.index))
            sv = c:view_model().shop
        end
        local ok, tag = c:submit_turn()
        assert(ok)
        if tag ~= "bye" then
            assert(c:view_model().screen == "battle")
            assert(c:skip_battle())
        end
        local st = c:view_model().settlement
        assert(c:view_model().screen == "settlement" and #st.standings == 8)
        if st.ended then break end
        assert(c:next_round())
    end
    local final_st = c:view_model().settlement
    assert(final_st.ended == true, "8-player room should end for player within 45 rounds")
    assert(final_st.place and final_st.place >= 1 and final_st.place <= 8)
    if final_st.can_fast_forward then
        assert(c:fast_forward_room())
        final_st = c:view_model().settlement
        assert(final_st.room_ended == true and final_st.winner_seat ~= nil)
        for _, row in ipairs(final_st.standings) do
            assert(row.place and row.place >= 1 and row.place <= 8)
        end
    end
    assert(c:restart())
    assert(c:view_model().screen == "shop" and c:view_model().hud.alive_count == 8)
end

-- 7. Pure runtime check: no reliance on game/Enum globals, no string.pack, loadAutoPetsModule bundle compatibility
function tests.no_platform_globals_and_reduce_motion()
    assert(_G.game == nil and _G.Enum == nil, "test should run without Miliastra globals")
    local c = client_mod.new({seed = 909, settings = {screen_shake = false, sound_enabled = false}})
    assert(c:start_mode("arena", {seed = 909}))
    assert(c:buy_pet(1) and c:submit_turn())
    for _ = 1, 20 do
        if c:view_model().screen ~= "battle" then break end
        local frame = c:update(0.05)
        if frame and frame.shake then
            assert(frame.shake.x == 0 and frame.shake.y == 0, "screen_shake=false must suppress shake")
        end
        assert(c:view_model().battle.sound_cue == nil, "sound_enabled=false must suppress sound cues")
    end

    -- Verify all 6 client state modules avoid string.pack and work when require() is rewritten to loadAutoPetsModule()
    local files = {
        turtle_petpedia = "platform/turtle_petpedia.lua",
        turtle_battle_controller = "platform/turtle_battle_controller.lua",
        turtle_shop_viewmodel = "platform/turtle_shop_viewmodel.lua",
        turtle_shop_controller = "platform/turtle_shop_controller.lua",
        turtle_session_adapter = "platform/turtle_session_adapter.lua",
        turtle_client_state = "platform/turtle_client_state.lua",
    }
    local loaded_bundle, env = {}, setmetatable({}, {__index = _G})
    function env.loadAutoPetsModule(name)
        if loaded_bundle[name] ~= nil then return loaded_bundle[name] end
        local path = files[name]
        if not path then
            loaded_bundle[name] = require(name)
            return loaded_bundle[name]
        end
        local fh = assert(io.open(path, "r"))
        local src = fh:read("*a")
        fh:close()
        assert(not string.find(src, "string%.pack"), "forbidden string.pack in " .. path)
        local rewritten = string.gsub(src, "require%(", "loadAutoPetsModule(")
        local chunk = assert(load(rewritten, "@" .. path, "t", env))
        loaded_bundle[name] = chunk()
        return loaded_bundle[name]
    end
    local bundled_client = env.loadAutoPetsModule("turtle_client_state")
    local inst = bundled_client.new({seed = 777})
    assert(inst:start_mode("arena", {seed = 777}))
    assert(inst:buy_pet(1) and inst:submit_turn() and inst:skip_battle())
    assert(inst:view_model().screen == "settlement")
end

-- 8. Regression checks for P1-UX-04 (round reset clears last_feedback + group food hint) and P2-UX-01 (Chinese error map)
function tests.ux_feedback_reset_and_error_i18n()
    local shop_vm = require("turtle_shop_viewmodel")
    local c = client_mod.new({seed = 202})
    assert(c:start_mode("arena", {seed = 202}))
    assert(c:view_model().last_feedback == nil and c:view_model().hud.beginner_tip ~= nil)
    assert(c:buy_pet(1))
    assert(c:view_model().last_feedback ~= nil)
    -- Next round must clear stale last_feedback so beginner_tip is unobstructed
    assert(c:submit_turn() and c:skip_battle() and c:next_round())
    assert(c:view_model().last_feedback == nil, "next_round must clear last_feedback")
    assert(c:view_model().hud.beginner_tip ~= nil, "beginner_tip should remain available")

    -- Group food tooltip hints must match double-click / confirm-use flow
    local shop = c.session.run.shop
    local offer_can = shop:add_food_offer("canned_food", {cost = 1})
    local can_slot
    for i, item in ipairs(shop.foods) do if item == offer_can then can_slot = i; break end end
    assert(c:click_shop_slot("food", can_slot))
    local can_tip = c:view_model().shop.tooltip
    assert(can_tip and string.find(can_tip.hints[1], "再次点击", 1, true), "canned_food hint must mention double-click/confirm")
    c:clear_selection()

    local offer_salad = shop:add_food_offer("salad_bowl", {cost = 1})
    local salad_slot
    for i, item in ipairs(shop.foods) do if item == offer_salad then salad_slot = i; break end end
    assert(c:click_shop_slot("food", salad_slot))
    local salad_tip = c:view_model().shop.tooltip
    assert(salad_tip and string.find(salad_tip.hints[1], "再次点击", 1, true), "salad_bowl hint must mention double-click/confirm")

    -- Restart must also clear last_feedback
    assert(c:buy_pet(1))
    assert(c:view_model().last_feedback ~= nil)
    assert(c:restart())
    assert(c:view_model().last_feedback == nil, "restart must clear last_feedback")

    -- All multiplayer / engine error codes must map to Chinese without leaking raw English codes
    local codes = {
        "reconnect_expired", "sequence_conflict", "room_full", "seat_eliminated",
        "already_ready", "not_in_room", "disconnected", "not_disconnected",
        "invalid_action", "invalid_slot", "invalid_command", "invalid_request",
        "invalid_player", "invalid_ghost", "invalid_time", "not_enough_players",
        "stale_round", "invalid_sequence", "inactive_player", "unknown_player",
        "match_ended", "empty_team", "wrong_phase", "insufficient_gold",
        "missing_offer", "invalid_position", "invalid_merge", "invalid_freeze",
        "trigger_limit", "action_in_progress", "unrecognized_internal_code_xyz",
    }
    for _, code in ipairs(codes) do
        local msg = shop_vm.error_message(code)
        assert(type(msg) == "string" and #msg > 0, "empty message for " .. code)
        assert(not string.find(msg, code, 1, true), "raw English error code leaked for " .. code .. ": " .. msg)
    end
end

-- 9. P5-A Polish checks: keyword tooltips, 3-state audio_mode, exit/confirm overlays, battle resume, P0-1/P0-2, Color.FromRGBA, Best-Fit 11x35+2x24, 2-voice SFX
function tests.p5a_polish_regressions()
    local petpedia = require("turtle_petpedia")
    local common = require("turtle_ui_common")

    -- (a) Spawned token/food/perk onboarding keyword tooltips
    local kw_cases = {
        {"pigeon", "pet", {"面包屑"}},
        {"deer", "pet", {"巴士", "辣椒"}},
        {"turtle", "pet", {"西瓜甲"}},
        {"cow", "pet", {"牛奶", "巧克力牛奶"}},
        {"scorpion", "pet", {"花生"}},
        {"gorilla", "pet", {"椰子盾"}},
        {"melon", "food", {"西瓜甲"}},
        {"bus", "token", {"辣椒"}},
        {"honey", "perk", {"蜜蜂"}},
    }
    for _, tc in ipairs(kw_cases) do
        local entry = assert(petpedia.get(tc[1], tc[2]), "missing entry " .. tc[1])
        local kw = petpedia.keyword_hint_for(entry)
        assert(type(kw) == "string" and string.sub(kw, 1, 3) == "注", "missing keyword hint for " .. tc[1])
        for _, needle in ipairs(tc[3]) do
            assert(string.find(kw, needle, 1, true), "expected '" .. needle .. "' in hint for " .. tc[1] .. ": " .. kw)
        end
    end
    -- Perk melon should NOT redundantly explain itself
    assert(petpedia.keyword_hint_for(petpedia.get("melon", "perk")) == nil, "perk:melon must not self-duplicate")
    -- Tooltip carries keyword_hint automatically
    local deer_tip = petpedia.build_tooltip({kind = "petpedia", id = "deer", entry_kind = "pet"})
    assert(deer_tip and deer_tip.keyword_hint and string.find(deer_tip.keyword_hint, "辣椒", 1, true))

    -- (b) 3-state audio_mode + exit/confirm_lobby overlays + battle return_to_lobby resume + no Turtle Pack English leak
    local c = client_mod.new({seed = 42})
    local vm0 = c:view_model()
    assert(vm0.settings.audio_mode == "all" and vm0.settings.sound_enabled == true and vm0.settings.bgm_enabled == true)
    assert(not string.find(vm0.lobby.tip or "", "Turtle Pack", 1, true), "lobby tip must not leak English Turtle Pack")
    assert(c:update_settings({audio_mode = "sfx"}))
    assert(c:view_model().settings.audio_mode == "sfx" and c:view_model().settings.sound_enabled == true and c:view_model().settings.bgm_enabled == false)
    assert(c:update_settings({audio_mode = "mute"}))
    assert(c:view_model().settings.audio_mode == "mute" and c:view_model().settings.sound_enabled == false and c:view_model().settings.bgm_enabled == false)
    assert(c:update_settings({audio_mode = "all"}))
    assert(c:view_model().settings.audio_mode == "all" and c:view_model().settings.bgm_enabled == true)

    assert(c:toggle_exit(true) == true and c:view_model().active_overlay == "exit")
    assert(c:open_settings() and c:view_model().active_overlay == "settings" and c:view_model().exit_open == false)
    assert(c:start_mode("arena", {seed = 42}) and c:buy_pet(1) and c:submit_turn())
    assert(c:view_model().screen == "battle")
    assert(c:toggle_confirm_lobby(true) == true and c:view_model().active_overlay == "confirm_lobby")
    assert(c:return_to_lobby() and c:view_model().screen == "lobby" and c:can_continue() == true)
    assert(c:continue_match() and c:view_model().screen == "battle", "continue_match must resume active battle")

    -- (c) P0-2: team-to-team drag merges same species and preserves the target UID at Lv3
    local c2 = client_mod.new({seed = 55})
    assert(c2:start_mode("arena", {seed = 55}))
    local shop = c2.session.run.shop
    shop:summon_shop("ant", 1)
    shop:summon_shop("ant", 2)
    assert(c2:drop_shop_item("team", 2, "team", 1, {prefer_merge = true}))
    assert(has_feedback(c2:drain_feedback(), "merge") ~= nil, "same-species drag < Lv3 must merge")
    assert(#shop.team == 1 and shop.team[1].xp == 1)
    shop.team[1].level, shop.team[1].xp = 3, 5
    local max_level_uid = shop.team[1].uid
    shop:summon_shop("ant", 2)
    assert(c2:drop_shop_item("team", 2, "team", 1))
    assert(has_feedback(c2:drain_feedback(), "merge") ~= nil, "same-species drag onto Lv3 must merge")
    assert(shop.team[1].uid == max_level_uid and shop.team[1].level == 3 and shop.team[2] == nil)

    -- (d) P0-1: token art fallback when requested as "pet" + rim-skip keeps layers within pool cap (35L v4 / 44L v5)
    local lookup = common.make_sticker_lookup(art_turtle)
    for _, tok_id in ipairs({"bee", "bus", "chick", "dirty_rat", "ram", "zombie_cricket", "zombie_fly"}) do
        local layers = lookup(tok_id, "pet")
        local max_l = (type(layers) == "table" and (layers.v5 or layers.canvas == 100)) and 44 or 35
        assert(type(layers) == "table" and #layers > 0 and #layers <= max_l, "token fallback failed for " .. tok_id)
    end
    for _, p in ipairs(catalog.pets) do
        local layers = lookup(p.id, "pet")
        local max_l = (type(layers) == "table" and (layers.v5 or layers.canvas == 100)) and 44 or 35
        assert(type(layers) == "table" and #layers > 0 and #layers <= max_l, "creature exceeds cap: " .. p.id .. " (" .. tostring(layers and #layers) .. ")")
    end
    for _, f in ipairs(catalog.foods) do
        local layers = lookup(f.id, "food")
        assert(type(layers) == "table" and #layers > 0 and #layers <= 20, "food exceeds 20L: " .. f.id .. " (" .. tostring(layers and #layers) .. ")")
    end

    -- (e) Official Miliastra 7.1 Color.FromRGBA table API compatibility
    local old_color = _G.Color
    _G.Color = { FromRGBA = function(r, g, b, a) return {rgba = true, r = r, g = g, b = b, a = a} end }
    local col = common.rgba(12, 34, 56, 200)
    _G.Color = old_color
    assert(type(col) == "table" and col.rgba == true and col.r == 12 and col.g == 34 and col.b == 56 and col.a == 200)

    -- (f) Unified 2-voice natural-tail audio arbiter: complementary cues overlap cleanly without 110ms global block;
    -- per-key cooldown coalesces duplicates; high-prio victory preempts lowest-prio voice; stop clears all.
    local audio_catalog = require("autopets.audio_catalog")
    local old_game = _G.game
    local played, stopped, alive_map, next_h = {}, {}, {}, 0
    _G.game = {
        PlayAudio2D = function(id) next_h = next_h + 1; played[#played + 1] = id; alive_map[next_h] = true; return next_h end,
        StopAudio = function(h) stopped[#stopped + 1] = h; alive_map[h] = false end,
        IsAudioAlive = function(h) return alive_map[h] == true end,
    }
    local aud = common.new_audio()
    assert(common.MAX_VOICES == 2 and aud.MAX_VOICES == 2, "MAX_VOICES must be exported as 2")
    assert(aud.play("impact", true))
    assert(#played == 1 and played[1] == audio_catalog.SOUND_IDS.impact, "impact must play SSOT staticId")
    aud.tick(0.04) -- duplicate key inside minGapMs (120ms) coalesces
    assert(not aud.play("impact", true), "duplicate impact within minGapMs must coalesce")
    assert(#played == 1)
    -- Complementary cue (faint) at +40ms coexists on voice #2 WITHOUT hard-cutting voice #1!
    assert(aud.play("faint", true))
    assert(#played == 2 and played[2] == audio_catalog.SOUND_IDS.faint and #stopped == 0,
        "2nd complementary voice must coexist naturally without hard-cutting voice 1")
    aud.tick(0.02) -- victory (prio 9) preempts lowest-prio/oldest voice
    assert(aud.play("victory", true))
    assert(#played == 3 and played[3] == audio_catalog.SOUND_IDS.victory and #stopped == 1,
        "high-prio victory must preempt 1 voice cleanly")
    aud.stop()
    assert(#stopped == 3, "audio.stop must stop all active voices")
    _G.game = old_game
end

-- 10. P8-A / WS3 Final Polish checks: SSOT warm SFX (zero forbidden IDs), 3-mode onboarding, unified settlement confirm_lobby, graphical badges & R1 guidance
function tests.p8a_final_polish_regressions()
    local audio_catalog = require("autopets.audio_catalog")
    local common = require("turtle_ui_common")
    local ui_overlays = require("turtle_ui_overlays")
    local ui_shop = require("turtle_ui_shop")

    -- (a) SSOT warm SFX table: 100% aligned with autopets.audio_catalog and ZERO forbidden IDs (50055/50867/50622)
    local forbidden = {[50055] = true, [50867] = true, [50622] = true}
    for _, k in ipairs(audio_catalog.all_keys()) do
        local want_id = audio_catalog.SOUND_IDS[k]
        assert(not forbidden[want_id], "forbidden legacy audio ID found on " .. k)
        assert(common.SOUND_IDS[k] == want_id,
            string.format("SOUND_IDS.%s expected %d, got %s", k, want_id, tostring(common.SOUND_IDS[k])))
    end

    -- (b) Non-blocking 3-step first-round coach activates without any blocking mode_intro modal wall
    local c = client_mod.new({seed = 808})
    assert(c:view_model().overlays.mode_intro == nil)
    assert(c:start_mode("arena", {seed = 808}))
    assert(c:view_model().overlays.mode_intro == nil, "Round-1 must never block with a mode_intro modal wall")
    assert(c:view_model().coach.active == true and c:view_model().coach.step == 1)
    assert(c:skip_coach() and c:view_model().coach.active == false)
    assert(c:start_mode("arena", {seed = 809}))
    assert(c:view_model().coach.active == false, "skipped coach must not reopen automatically")

    assert(c:update_settings({beginner_tips = false}))
    local c_off = client_mod.new({seed = 812, settings = {beginner_tips = false}})
    for _, mode in ipairs({"arena", "friend_duel", "solo_room"}) do
        assert(c_off:start_mode(mode))
        assert(c_off:view_model().overlays.mode_intro == nil and c_off:view_model().coach.active == false,
            "beginner_tips=false must suppress coach for " .. mode)
    end

    -- (c) Visual Quick-Ref Card guide and unified confirm_lobby on mid-round & ended settlement
    local function mock_node(name)
        local n = {name = name, x = 0, y = 0, w = 0, h = 0, active = true, visible = true, text = "", children = {}}
        function n:GetChild(k) if not self.children[k] then self.children[k] = mock_node(k) end; return self.children[k] end
        function n:SetActive(v) self.active = v end
        function n:SetVisible(v) self.visible = v end
        function n:SetAnchoredPosition(x, y) self.x, self.y = x, y end
        function n:SetSizeDelta(w, h) self.w, self.h = w, h end
        return n
    end
    local stage = mock_node("Stage")
    local ov = stage:GetChild("Overlays")

    local cs = client_mod.new({seed = 813})
    assert(cs:start_mode("arena", {seed = 813}))
    -- Render Visual Quick-Ref guide modal (zero 10 金币 / 1~5 号位 text wall)
    assert(cs:toggle_guide(true))
    ui_overlays.render_overlays(stage, cs:view_model(), false)
    assert(ov.visible and semantic_text(ov:GetChild("ModalTitle")) == "玩法指引" and semantic_text(ov:GetChild("BtnCloseLabel")) == "返回")
    assert(not ov:GetChild("GuideBody").text:find("10 金币", 1, true), "guide must not hardcode 10 金币")
    assert(not ov:GetChild("GuideBody").text:find("1~5 号位", 1, true), "guide must not use 1~5 号位 jargon")
    cs:toggle_guide(false)

    -- Mid-round settlement confirm_lobby
    assert(cs:buy_pet(1) and cs:submit_turn() and cs:skip_battle())
    assert(cs:view_model().screen == "settlement" and cs:view_model().settlement.ended == false)
    assert(cs:toggle_confirm_lobby(true) == true and cs:view_model().confirm_lobby_open == true)
    ui_overlays.render_overlays(stage, cs:view_model(), false)
    assert(ov.visible and ov:GetChild("BtnCloseLabel").text == "继续游玩")
    assert(string.find(ov:GetChild("GuideBody").text, "点击本模式", 1, true))

    -- Ended settlement confirm_lobby
    local vm_end = cs:view_model()
    vm_end.settlement = {ended = true, mode = "arena", round = 10, wins = 10, lives = 3}
    ui_overlays.render_overlays(stage, vm_end, false)
    assert(ov.visible and ov:GetChild("BtnCloseLabel").text == "留在结算")
    assert(string.find(ov:GetChild("GuideBody").text, "回看最后一战", 1, true))

    -- (d) TopHud RoundIcon + concise 第N轮 & tooltip has zero plain-text 金币 / 阶 in Header or hints
    local c_tip = client_mod.new({seed = 814})
    assert(c_tip:start_mode("arena", {seed = 814}))
    c_tip:close_mode_intro()
    ui_shop.render_hud(stage, c_tip:view_model())
    assert(stage:GetChild("TopHud"):GetChild("RoundVal").text == "第1轮", "TopHud RoundVal must be concise 第1轮")
    assert(c_tip:click_shop_slot("pet", 1))
    local tip = c_tip:view_model().shop.tooltip
    assert(tip and tip.hints[1] and not string.find(tip.hints[1], "金币）", 1, true), "tooltip hint must not repeat (N 金币)")
end

function tests.battle_uses_current_lives_and_mode_capacity()
    local c = client_mod.new({seed = 7})
    local battle_ui = require("turtle_ui_battle")
    local common = require("turtle_ui_common")
    local function node()
        local children = {}
        return {
            GetChild = function(_, name)
                if not children[name] then children[name] = node() end
                return children[name]
            end,
            SetActive = function() end,
            SetVisible = function(self, value) self.visible = value end,
            SetAnchoredPosition = function() end,
            SetSizeDelta = function() end,
            SetImage = function(self, _, id) self.imageId = id end,
        }
    end
    local stage, pool = node(), {clear_all = function() end, place = function() end}
    local previous_enum = _G.Enum
    _G.Enum = {ImageSource = {StaticReference = 0}}
    local red, grey = common.hex(common.THEME.heart_on), common.hex(common.THEME.heart_off)
    local heart_mask = common.ICON_ID.heart_mono
    local function render(lives, capacity)
        local vm = c:battle_frame_view_model()
        assert(c.screen == "battle" and vm.battle.active and #vm.battle.board.player > 0)
        assert(vm.hud.lives == lives and vm.hud.max_lives == capacity)
        battle_ui.render(stage, pool, vm, c.pet_index)
    end
    local function check_individual_hearts(lives, capacity)
        for i = 1, 5 do
            local heart = stage:GetChild("Heart" .. i)
            assert(heart.visible == (i <= capacity))
            if heart.visible then
                assert(heart.imageColor == (i <= lives and red or grey))
                assert(heart.imageId == heart_mask)
            end
        end
        assert(not stage:GetChild("WinVal").visible and not stage:GetChild("Summary").visible)
    end

    assert(c:start_mode("arena") and c:buy_pet(1) and c:submit_turn())
    -- Wave 1.2 immutable hud_snapshot: mutating live run.lives must NOT leak into battle frame HUD!
    c.session.run.lives = 4
    render(5, 5)
    check_individual_hearts(5, 5)
    local arena_bvm = c:battle_frame_view_model()
    assert(arena_bvm.battle.hud_snapshot.pre.enemy.lives_unknown == true and arena_bvm.battle.hud_snapshot.pre.enemy.wins_unknown == true,
        "arena must never fabricate enemy lives or wins")
    -- Override hud_snapshot pre lives to verify 4/5 rendering cleanly
    arena_bvm.battle.hud_snapshot.pre.player.lives = 4
    render(4, 5)
    check_individual_hearts(4, 5)

    for _, mode in ipairs({"solo_room", "friend_duel"}) do
        local capacity = mode == "friend_duel" and 3 or 9
        assert(c:start_mode(mode, {starting_lives = capacity}))
        assert(c:buy_pet(1) and c:submit_turn())
        local snapshot = c.session.room:snapshot(c.session.player_id)
        assert(snapshot.battle and snapshot.phase ~= "preparation")
        -- Verify pre-battle lives were captured BEFORE ready settled (zero frame-0 spoiler!)
        local init_bvm = c:battle_frame_view_model()
        assert(init_bvm.battle.hud_phase == "pre" and init_bvm.hud.lives == capacity,
            mode .. " frame 0 must show pre-battle lives (" .. capacity .. "), got " .. tostring(init_bvm.hud.lives))
        for _, lives in ipairs({capacity, 2, 0}) do
            if mode == "solo_room" then
                c.battle_ctrl.meta.hud_snapshot.pre.player.lives = lives
            else
                snapshot.lives, snapshot.pre_lives, snapshot.seats[snapshot.seat].lives = lives, lives, lives
                assert(c:apply_remote_snapshot(snapshot))
            end
            render(lives, capacity)
            if capacity == 3 then
                check_individual_hearts(lives, capacity)
            else
                local full, empty = stage:GetChild("Heart1"), stage:GetChild("Heart2")
                assert(full.visible == (lives > 0) and (lives == 0 or (full.imageColor == red and full.imageId == heart_mask)))
                assert(empty.visible == (lives < capacity) and (lives == capacity or (empty.imageColor == grey and empty.imageId == heart_mask)))
                for i = 3, 5 do assert(not stage:GetChild("Heart" .. i).visible) end
                local full_count, empty_count = stage:GetChild("WinVal"), stage:GetChild("Summary")
                assert(full_count.visible == (lives > 0))
                assert(empty_count.visible == (lives < capacity))
                if full_count.visible then assert(full_count.text == "x" .. lives) end
                if empty_count.visible then assert(empty_count.text == "x" .. (capacity - lives)) end
            end
        end
    end
    _G.Enum = previous_enum
end

tests.ws1_coach_and_tooltip_polish = function()
    local c = client_mod.new({seed = 11})
    assert(c:start_mode("arena"))
    local vm1 = c:view_model()
    assert(vm1.mode_intro_open == nil and vm1.active_overlay == nil)
    assert(vm1.coach.active == true and vm1.coach.step == 1 and vm1.coach.target_kind == "offer" and vm1.coach.can_skip == true)
    assert(#(vm1.coach.target_indices or {}) >= 1)

    -- Selecting an affordable pet switches coach to highlight empty team pads!
    assert(c:select_shop_slot("pet", 1))
    local vm1_sel = c:view_model()
    assert(vm1_sel.coach.active == true and vm1_sel.coach.step == 1 and vm1_sel.coach.target_kind == "team_empty")

    assert(c:buy_pet(1, 1))
    local vm2 = c:view_model()
    assert(vm2.coach.active == true and (vm2.coach.step == 2 or vm2.coach.step == 3))
    if vm2.coach.step == 2 then
        assert(vm2.coach.target_kind == "food" and #(vm2.coach.target_indices or {}) >= 1)
        assert(c:select_shop_slot("food", vm2.coach.target_indices[1]))
        local vm2_sel = c:view_model()
        assert(vm2_sel.coach.active == true and vm2_sel.coach.step == 2
            and (vm2_sel.coach.target_kind == "team_ally" or vm2_sel.coach.target_kind == "food_self"))
        c:clear_selection()
    end

    -- Low-gold edge case: buying 2 more pets leaves 1 gold (< cheapest food 3) -> auto-advances to Step 3!
    assert(c:buy_pet(2, 2))
    assert(c:buy_pet(3, 3))
    local vm_low = c:view_model()
    assert(vm_low.shop.gold == 1, "real economy untouched")
    assert(vm_low.coach.active == true and vm_low.coach.step == 3 and vm_low.coach.target_kind == "battle",
        "low gold auto-advances to step 3 battle target")

    -- Skipping coach hides it cleanly; re-enabling beginner_tips replays it; battle_frame_view_model carries coach!
    assert(c:skip_coach())
    assert(c:view_model().coach.active == false)
    assert(c:update_settings({beginner_tips = true, reduce_flash = true}))
    assert(c:view_model().settings.reduce_flash == true)
    assert(c:view_model().coach.active == true and c:view_model().coach.step == 3)
    assert(c:submit_turn() and c:skip_battle())
    assert(c:view_model().coach.completed == true and c:view_model().coach.active == false)

    for _, mode in ipairs({"arena", "solo_room"}) do
        local skip_client = client_mod.new({seed = 7})
        assert(skip_client:start_mode(mode))
        local shop = skip_client:view_model().shop
        assert(shop.round == 1 and shop.team_size == 0 and not shop.pets[1].empty and shop.pets[1].cost <= shop.gold)
        assert(skip_client:skip_coach())
        assert(skip_client:view_model().hud.beginner_tip == "点选宠物后点草坪空位，或拖宠物上阵。",
            mode .. ": skipped coach must keep the placement tip when a pet is affordable")

        assert(skip_client:replay_coach())
        for _ = 1, shop.gold do assert(skip_client:reroll()) end
        local exhausted = skip_client:view_model()
        assert(exhausted.shop.round == 1 and exhausted.shop.team_size == 0 and exhausted.shop.gold == 0)
        assert(exhausted.coach.active and exhausted.coach.can_skip)
        assert(skip_client:skip_coach())
        local skipped = skip_client:view_model()
        assert(skipped.coach.skipped and skipped.settings.beginner_tips)
        assert(skipped.hud.beginner_tip == nil, mode .. ": skipped coach must clear the placement tip at zero gold")
    end

    -- Dynamic scaled skill previews (Dodo/Crab/Rooster/Leopard) & 0-remaining trigger limit hint
    local petpedia = require("turtle_petpedia")
    local dodo_tip = petpedia.build_tooltip({kind = "team", unit = {id = "dodo", level = 2, attack = 8, health = 4}}, nil, nil, c.pet_index)
    assert(dodo_tip.live_preview and dodo_tip.live_preview:find("攻+8", 1, true))
    local crab_tip = petpedia.build_tooltip({kind = "team", unit = {id = "crab", level = 2, attack = 3, health = 3}, max_other_ally_hp = 12}, nil, nil, c.pet_index)
    assert(crab_tip.live_preview and crab_tip.live_preview:find("命+6", 1, true))
    local rooster_tip = petpedia.build_tooltip({kind = "team", unit = {id = "rooster", level = 2, attack = 10, health = 4}}, nil, nil, c.pet_index)
    assert(rooster_tip.live_preview and rooster_tip.live_preview:find("2 只 攻5 命1 小鸡", 1, true))
    local leopard_tip = petpedia.build_tooltip({kind = "team", unit = {id = "leopard", level = 2, attack = 14, health = 6}}, nil, nil, c.pet_index)
    assert(leopard_tip.live_preview and leopard_tip.live_preview:find("7 点伤害", 1, true))
    local cat_tip = petpedia.build_tooltip({kind = "team", unit = {id = "cat", level = 1, attack = 4, health = 5, triggers_used = 2}}, nil, nil, c.pet_index)
    assert(cat_tip.trigger_exhausted == true and cat_tip.active_desc:find("本回合触发次数已用完", 1, true))

    -- Friendly no-target food guard without spending gold
    local c2 = client_mod.new({seed = 19})
    assert(c2:start_mode("arena"))
    local g_before = c2:view_model().shop.gold
    local ok_feed, reason_feed, msg_feed = c2:drop_shop_item("food", 1, "team", 1)
    assert(not ok_feed and reason_feed == "invalid_position")
    assert(msg_feed and msg_feed:find("未消耗金币", 1, true))
    assert(c2:view_model().shop.gold == g_before, "failed food drop must never spend gold")

    -- Baton 2 regression: warm ochre shadow token present in THEME and applied in battle_ui.render (never #FFFFFF)
    local common = require("turtle_ui_common")
    local battle_ui = require("turtle_ui_battle")
    assert(common.THEME.pad_shadow == "#8C6B1A")
    local function mock_node()
        local children = {}
        return {
            GetChild = function(_, name)
                if not children[name] then children[name] = mock_node() end
                return children[name]
            end,
            SetActive = function() end,
            SetVisible = function(self, value) self.visible = value end,
            SetAnchoredPosition = function() end,
            SetSizeDelta = function() end,
            SetImage = function() end,
        }
    end
    local st_sh, pl_sh = mock_node(), {clear_all = function() end, place = function() end}
    local prev_enum = _G.Enum
    _G.Enum = {ImageSource = {StaticReference = 0}}
    local c_sh = client_mod.new({seed = 10})
    assert(c_sh:start_mode("arena") and c_sh:buy_pet(1) and c_sh:submit_turn())
    battle_ui.render(st_sh, pl_sh, c_sh:battle_frame_view_model(), c_sh.pet_index)
    local bases_sh = st_sh:GetChild("UnitBases")
    assert(bases_sh:GetChild("TeamPad1").imageColor == common.hex("#8C6B1A", 110), "player battle pad must use ochre shadow")
    assert(bases_sh:GetChild("OfferFrame1").imageColor == common.hex("#8C6B1A", 110), "enemy battle pad must use ochre shadow")
    _G.Enum = prev_enum

    -- P1 #2a regression: buying all 3 R1 pets then selling all 3 leaves team_size=0, gold=4, all pets empty -> Step 3!
    local c_empty_pets = client_mod.new({seed = 23})
    assert(c_empty_pets:start_mode("arena"))
    assert(c_empty_pets:buy_pet(1, 1) and c_empty_pets:buy_pet(2, 2) and c_empty_pets:buy_pet(3, 3))
    assert(c_empty_pets:sell_pet(1) and c_empty_pets:sell_pet(2) and c_empty_pets:sell_pet(3))
    local vm_ep = c_empty_pets:view_model()
    assert(vm_ep.shop.team_size == 0 and vm_ep.shop.gold >= 4)
    for _, o in ipairs(vm_ep.shop.pets) do assert(o.empty == true) end
    assert(vm_ep.coach.active == true and vm_ep.coach.step == 3, "empty pet slots must advance coach to Step 3")

    -- P1 #2b regression: buying 1 pet + feeding R1 food (foods[1].empty == true, gold=4) then toggling beginner_tips -> Step 3!
    local c_empty_food = client_mod.new({seed = 29})
    assert(c_empty_food:start_mode("arena"))
    assert(c_empty_food:buy_pet(1, 1))
    assert(c_empty_food:feed_food(1, 1))
    assert(c_empty_food:update_settings({beginner_tips = false}))
    assert(c_empty_food:update_settings({beginner_tips = true}))
    local vm_ef = c_empty_food:view_model()
    assert(vm_ef.shop.gold >= 4 and vm_ef.shop.foods[1].empty == true)
    assert(vm_ef.coach.active == true and vm_ef.coach.step == 3, "empty food slot must advance coach to Step 3, not Step 2")

    -- P1 #3 regression: screen switches clear shop selection & tooltip so returning never triggers unintended buy/feed
    local c_sel = client_mod.new({seed = 31})
    assert(c_sel:start_mode("arena"))
    assert(c_sel:select_shop_slot("pet", 1))
    assert(c_sel:view_model().shop.selection ~= nil and c_sel:view_model().shop.tooltip ~= nil)
    assert(c_sel:open_petpedia() and c_sel:close_petpedia())
    assert(c_sel:view_model().shop.selection == nil and c_sel:view_model().shop.tooltip == nil, "open_petpedia must clear shop selection")

    assert(c_sel:select_shop_slot("pet", 1))
    assert(c_sel:view_model().shop.selection ~= nil)
    assert(c_sel:return_to_lobby() and c_sel:continue_match())
    assert(c_sel:view_model().shop.selection == nil and c_sel:view_model().shop.tooltip == nil, "return_to_lobby must clear shop selection")

    assert(c_sel:buy_pet(1, 1))
    assert(c_sel:select_shop_slot("team", 1))
    assert(c_sel:view_model().shop.selection ~= nil)
    assert(c_sel:navigate("settlement") and c_sel:navigate("shop"))
    assert(c_sel:view_model().shop.selection == nil, "navigate away from shop must clear shop selection")

    assert(c_sel:select_shop_slot("team", 1))
    assert(c_sel:submit_turn())
    assert(c_sel.shop_ctrl.selection == nil, "submit_turn must clear shop selection")
end

-- 11. CP2-B: O6 Almanac (106 items + tier=0 non-tier + Shop round-trip), 8-Row Leaderboard, 2-Layer Settings,
-- O7 Round Settlement (real delta & bye) + 4-State Finale + immutable 5-slot business lineup_snapshot + anti-duplicate accounting.
function tests.cp2b_almanac_leaderboard_settings_settlement()
    local adapter = require("turtle_session_adapter")
    local petpedia = require("turtle_petpedia")
    local common = require("turtle_ui_common")
    local ui_overlays = require("turtle_ui_overlays")
    local ui_shop = require("turtle_ui_shop")

    -- (a) O6 Almanac: 106 entries, tier=1..6, explicit tier=0 non-tier (11 perks, zero fake tiers), clear_tier
    local c = client_mod.new({seed = 101})
    assert(c:start_mode("arena", {seed = 101}))
    assert(c:open_petpedia())
    local pv = c:view_model().petpedia
    assert(pv.counts.all == 106 and pv.counts.pets == 60 and pv.counts.rare == 1
        and pv.counts.tokens == 7 and pv.counts.foods == 27 and pv.counts.perks == 11 and pv.counts.t0 == 11,
        "Almanac must expose exact 106-item category counts and t0=11")
    assert(pv.total == 106 and pv.page_size == 8 and pv.total_pages == 14)
    local seen_ids = {}
    for p = 1, pv.total_pages do
        c:set_petpedia_filter({page = p})
        for _, item in ipairs(c:view_model().petpedia.items) do
            seen_ids[item.kind .. ":" .. item.id] = true
        end
    end
    local count_seen = 0
    for _ in pairs(seen_ids) do count_seen = count_seen + 1 end
    assert(count_seen == 106, "paging eight items per page must reach all 106 entries, reached " .. count_seen)
    assert(seen_ids["rare:sloth"] == true, "Sloth must exist as rare:sloth")
    -- Non-tier filter (tier=0) holds all 11 equipment perks, none with fake tier 1..6
    c:set_petpedia_filter({category = "all", tier = 0})
    local t0 = c:view_model().petpedia
    assert(t0.tier == 0 and t0.total == 11, "tier=0 must filter all 11 non-tier equipment perks")
    for _, item in ipairs(t0.items) do
        assert(item.kind == "perk" and item.tier == 0, "tier=0 item must be real non-tier perk")
    end
    c:set_petpedia_filter({clear_tier = true})
    assert(c:view_model().petpedia.tier == nil and c:view_model().petpedia.total == 106)
    -- Petpedia -> Shop round-trip restores the contextual card and panels
    local function mk_node()
        local ch = {}
        local n = {visible = true, active = true, text = "", x = 0, y = 0, w = 0, h = 0}
        function n:GetChild(name)
            if not ch[name] then ch[name] = mk_node() end
            return ch[name]
        end
        function n:FindChild(path)
            local cur = self
            for part in tostring(path):gmatch("[^/]+") do cur = cur:GetChild(part) end
            return cur
        end
        function n:SetVisible(v) self.visible = v end
        function n:SetActive(v) self.active = v end
        function n:SetAnchoredPosition(x, y) self.x, self.y = x, y end
        function n:SetSizeDelta(w, h) self.w, self.h = w, h end
        function n:SetImage() end
        return n
    end
    local st = mk_node()
    local placed = {}
    local pl = {
        begin_frame = function() placed = {} end,
        end_frame = function() end,
        clear_all = function() placed = {} end,
        place = function(key, id, kind) placed[key] = {id = id, kind = kind} end,
    }
    local prev_enum = _G.Enum
    _G.Enum = {ImageSource = {StaticReference = 0}}
    ui_overlays.render_petpedia(st, pl, c:view_model())
    assert(placed.codex_preview ~= nil and placed.codex_1 ~= nil and placed.codex_8 ~= nil,
        "Almanac must place the independent detail portrait and all eight portrait tiles")
    assert(c:close_petpedia() and c:view_model().screen == "shop")
    ui_shop.render(st, pl, c:view_model())
    _G.Enum = prev_enum
    local tip = st:GetChild("ShopFront"):GetChild("Tooltip")
    assert(not tip.visible, "closing Almanac without a shop target must hide the shared detail card")
    -- Petpedia browsing never emits achievements or scores
    assert(c:view_model().completed_run == nil)

    -- (b) O6 2-Layer Settings & Novice Coach skip/re-enable
    assert(c:open_settings() and c:view_model().settings_open and not c:view_model().settings_more)
    assert(c:toggle_settings_more(true) and c:view_model().settings_more == true)
    assert(c:update_settings({audio_mode = "sfx", screen_shake = false, reduce_flash = true, beginner_tips = false}))
    assert(not c:view_model().coach.active)
    assert(c:update_settings({beginner_tips = true}) and c:view_model().coach.active)
    assert(c:close_settings() and not c:view_model().settings_open and not c:view_model().settings_more)

    -- (c) O6 8-Row Leaderboard & Arena isolation
    assert(c:view_model().hud.mode == "arena" and #c:view_model().standings == 0)
    local room = client_mod.new({seed = 102, player_name = "测试房主"})
    assert(room:start_mode("solo_room", {seed = 102}))
    assert(#room:view_model().standings == 8, "solo_room starts with 8 seats")
    local alive0 = 0
    for _, row in ipairs(room:view_model().standings) do if not row.eliminated then alive0 = alive0 + 1 end end
    assert(alive0 == 8, "all 8 seats start alive")

    -- (d) O7 Round Settlement: real multi-life delta + bye (can_replay_battle=false hides Replay)
    local function mk_bc(has_battle, hud_snap)
        return {
            has_battle = function() return has_battle == true end,
            final_board = function() return {player = {}, enemy = {}} end,
            meta = {hud_snapshot = hud_snap},
        }
    end
    local s_loss2 = adapter.build_settlement({
        mode = "arena", authority = "local", lineup_snapshot = {},
        run = {
            snapshot = function()
                return {round = 5, wins = 2, lives = 3, max_lives = 5, phase = "settlement",
                    battle = {outcome = "loss", opponent_name = "铁甲队"}}
            end,
        },
    }, mk_bc(true, {pre = {player = {lives = 5, wins = 2}}, post = {player = {lives = 3, wins = 2}}}), "测试")
    assert(s_loss2.lives_delta == -2 and s_loss2.pre_lives == 5 and s_loss2.post_lives == 3,
        "classic multi-life loss must report real -2 delta, never hardcoded -1")
    local s_bye = adapter.build_settlement({
        mode = "solo_room", authority = "local_solo_room", lineup_snapshot = {},
        remote_snapshot = {
            round = 3, phase = "settlement", active = true, seat = 1, lives = 4, max_lives = 5,
            seats = {{seat = 1, name = "测试房主", lives = 4, wins = 1, active = true}},
        },
    }, mk_bc(false, nil), "测试房主", true)
    assert(s_bye.bye == true and s_bye.can_replay_battle == false)
    ui_overlays.render_settlement(st, pl, {settlement = s_bye, hud = {mode = "solo_room"}})
    assert(not st:GetChild("SettlementFront"):GetChild("BtnReplayHit").active, "bye settlement must hide Replay")

    -- (e) O7 Immutable 5-slot business lineup_snapshot (empty slots + perk + level preserved, NOT battle summons)
    local c_snap = client_mod.new({seed = 103})
    assert(c_snap:start_mode("arena", {seed = 103}))
    local shop = c_snap.session.run.shop
    shop.team = {}
    shop:summon_shop("deer", 1)
    shop.team[1].perk = "honey"
    shop.team[1].attack, shop.team[1].health = 7, 6
    shop:summon_shop("ant", 2)
    shop.team[2].level, shop.team[2].xp = 2, 2
    assert(c_snap:submit_turn())
    assert(c_snap:skip_battle())
    local snap = c_snap:view_model().settlement.lineup_snapshot
    assert(snap and #snap == 5, "lineup_snapshot must always contain 5 fixed slots")
    assert(snap[1].empty == false and snap[1].id == "deer" and snap[1].perk == "honey" and snap[1].attack == 7)
    assert(snap[2].empty == false and snap[2].id == "ant" and snap[2].level == 2 and snap[2].xp == 2)
    assert(snap[3].empty == true and snap[4].empty == true and snap[5].empty == true, "empty slots 3-5 must be preserved")
    local sparse = adapter.capture_lineup_snapshot({
        team = {
            [1] = {id = "deer", perk = "honey", attack = 7, health = 6, level = 1, xp = 0},
            [3] = {id = "ant", level = 2, xp = 2, attack = 3, health = 2},
        },
    })
    assert(#sparse == 5 and sparse[1].id == "deer" and sparse[2].empty == true and sparse[3].id == "ant"
        and sparse[4].empty == true and sparse[5].empty == true, "sparse empty slot 2 must be preserved")

    -- (f) O7 All 4 Finale states + solo_room eliminated BtnFastForward vs Restart + anti-duplicate accounting
    local finale_cases = {
        {
            want = "arena_victory", mode = "arena",
            ses = {
                mode = "arena", authority = "local", lineup_snapshot = snap,
                run = {snapshot = function() return {round = 12, wins = 10, lives = 3, max_lives = 5, phase = "ended", battle = {outcome = "win"}} end},
            },
        },
        {
            want = "arena_eliminated", mode = "arena",
            ses = {
                mode = "arena", authority = "local", lineup_snapshot = snap,
                run = {snapshot = function() return {round = 7, wins = 4, lives = 0, max_lives = 5, phase = "ended", battle = {outcome = "loss"}} end},
            },
        },
        {
            want = "solo_champion", mode = "solo_room",
            ses = {
                mode = "solo_room", authority = "local_solo_room", lineup_snapshot = snap,
                remote_snapshot = {
                    round = 10, phase = "ended", active = true, seat = 1, lives = 2, max_lives = 5, place = 1,
                    seats = {{seat = 1, name = "测试", lives = 2, wins = 7, active = true, place = 1, outcome = "win"}},
                },
            },
        },
        {
            want = "solo_eliminated", mode = "solo_room",
            ses = {
                mode = "solo_room", authority = "local_solo_room", lineup_snapshot = snap,
                remote_snapshot = {
                    round = 6, phase = "settlement", active = false, seat = 1, lives = 0, max_lives = 5, place = 5,
                    seats = {
                        {seat = 1, name = "测试", lives = 0, wins = 2, active = false, place = 5, outcome = "loss"},
                        {seat = 2, name = "对手", lives = 3, wins = 4, active = true},
                    },
                },
            },
        },
    }
    for _, fc in ipairs(finale_cases) do
        local fin = adapter.build_settlement(fc.ses, mk_bc(true, nil), "测试", false)
        assert(fin.finale_state == fc.want, "expected finale_state=" .. fc.want .. ", got " .. tostring(fin.finale_state))
        ui_overlays.render_settlement(st, pl, {settlement = fin, hud = {mode = fc.mode}, team_name = "星光队"})
        local sf = st:GetChild("SettlementFront")
        assert(semantic_text(sf:GetChild("BtnNextRoundLabel")) == "再来一局", "finale primary button must be 再来一局, never 下一轮")
        if fc.want == "solo_eliminated" then
            assert(sf:GetChild("BtnFastForwardHit").active == true, "solo_eliminated before room end must expose BtnFastForward")
            assert(semantic_text(sf:GetChild("BtnFastForwardLabel")) == "快进查看房间最终排行")
        elseif fc.want == "solo_champion" then
            assert(sf:GetChild("BtnFastForwardHit").active == true, "solo_champion exposes final room standings button")
            assert(semantic_text(sf:GetChild("BtnFastForwardLabel")) == "查看房间最终排行")
        else
            assert(sf:GetChild("BtnFastForwardHit").active == false, "arena finale hides room standings fast-forward")
        end
    end

    -- Anti-duplicate accounting: replay + skip never double-counts wins/lives/completed_run; Restart clears old completed_run
    local r_fin = client_mod.new({seed = 104})
    assert(r_fin:start_mode("solo_room", {seed = 104}))
    local ps = r_fin.session.room.seats[r_fin.session.seat]
    ps.lives = 1
    assert(r_fin:buy_pet(1))
    -- Force player elimination while room still has other players alive
    ps.store.team[1].attack = 1
    ps.store.team[1].health = 1
    local tries = 0
    while r_fin.session and not (r_fin:view_model().settlement and r_fin:view_model().settlement.ended) and tries < 25 do
        tries = tries + 1
        if r_fin.screen == "shop" then
            if #ps.store.team == 0 then r_fin:buy_pet(1) end
            ps.store.team[1].attack = 1
            ps.store.team[1].health = 1
            r_fin:submit_turn()
        elseif r_fin.screen == "battle" then
            r_fin:skip_battle()
        elseif r_fin.screen == "settlement" then
            r_fin:next_round()
        end
    end
    local set1 = r_fin:view_model().settlement
    assert(set1 and set1.ended == true)
    local wins_after, lives_after, round_after, battles_after = set1.wins, set1.lives, set1.round, r_fin.completed_battles
    local run_rec_1 = r_fin.last_completed_run
    assert(run_rec_1 ~= nil and r_fin.session.completed_run_recorded == true)
    local snap_before_replay = r_fin.session.lineup_snapshot
    assert(snap_before_replay and #snap_before_replay == 5)
    if set1.can_replay_battle then
        assert(r_fin:replay_battle() and r_fin.is_replaying_battle == true)
        assert(r_fin:skip_battle() and r_fin.screen == "settlement" and r_fin.is_replaying_battle == true)
        local set2 = r_fin:view_model().settlement
        assert(set2.wins == wins_after and set2.lives == lives_after and set2.round == round_after
            and r_fin.completed_battles == battles_after,
            "replaying finale must NEVER double-count wins, lives, rounds, or completed_battles")
        assert(r_fin.last_completed_run == run_rec_1, "replay must NEVER re-emit completed_run")
        assert(r_fin.session.lineup_snapshot == snap_before_replay, "replay must NEVER overwrite lineup_snapshot")
    end
    assert(not set1.room_ended, "solo_room must still have bots alive after player R1 elimination")
    local exit_before_ff = r_fin:exit_qualification()
    assert(exit_before_ff.rounds == round_after, "exit_qualification().rounds must match elimination round before fast_forward")
    assert(r_fin:fast_forward_room())
    local set_ff = r_fin:view_model().settlement
    local exit_after_ff = r_fin:exit_qualification()
    assert(set_ff.room_ended == true and set_ff.can_fast_forward == false, "fast_forward_room must advance AI room to end")
    assert(r_fin.session.room.round > round_after, "AI room must actually advance beyond eliminated player's round")
    assert(r_fin.completed_battles == battles_after, "fast_forward_room must NEVER double-count completed_battles")
    assert(set_ff.round == round_after, "fast_forward_room must preserve eliminated player's settlement.round")
    assert(r_fin.last_completed_run == run_rec_1 and r_fin.last_completed_run.rounds == round_after,
        "fast_forward_room must preserve last_completed_run.rounds")
    assert(exit_after_ff.rounds == round_after and exit_after_ff.completed_battles == battles_after,
        "fast_forward_room must preserve exit_qualification().rounds and completed_battles")
    assert(set_ff.standings and #set_ff.standings == 8, "fast_forward_room must update final 8-seat standings")
    assert(r_fin.session.lineup_snapshot == snap_before_replay, "fast_forward_room must NEVER overwrite lineup_snapshot")
    assert(r_fin:restart() and r_fin.screen == "shop" and r_fin.is_replaying_battle == false)
    assert(r_fin.last_completed_run == nil, "Restart must clear old completed_run so old scores/achievements are never re-emitted")
    assert(r_fin:view_model().hud.round == 1 and r_fin:view_model().hud.wins == 0)
end

function tests.next_round_reports_local_tier_edges_once()
    local unlocks = {[3] = 2, [5] = 3}
    for _, mode in ipairs({"arena", "solo_room"}) do
        local c = client_mod.new({friend_duel = false, seed = 7})
        assert(c:start_mode(mode) and c:buy_pet(1))
        for round = 1, 5 do
            assert(c:submit_turn())
            if c.screen == "battle" then assert(c:skip_battle()) end
            assert(c.screen == "settlement" and c.last_settlement.round == round)
            if round == 2 then
                local replayed, _, replay_unlock = c:replay_battle()
                assert(replayed and replay_unlock == nil and c:skip_battle())
                assert(c.last_settlement.round == round)
            end
            if round == 5 then
                assert(c.last_settlement.ended)
                assert_chinese_error("match_ended", c:next_round())
                if mode == "solo_room" then
                    local finished, _, fast_forward_unlock = c:fast_forward_room()
                    assert(finished and fast_forward_unlock == nil and c.last_settlement.room_ended)
                end
            else
                local advanced, reason, unlock = c:next_round()
                local next_round = round + 1
                local hud = c:view_model().hud
                assert(advanced and reason == nil and hud.round == next_round)
                if unlocks[next_round] then
                    assert(unlock and unlock.round == hud.round and unlock.tier == hud.tier)
                    assert(unlock.tier == unlocks[next_round])
                else
                    assert(unlock == nil, "a same-tier advance must not emit an unlock")
                end
                assert(c:return_to_lobby())
                local resumed, _, resume_unlock = c:continue_match()
                assert(resumed and resume_unlock == nil and c:view_model().hud.round == next_round)
                assert_chinese_error("wrong_phase", c:next_round())
            end
        end
        local restarted, _, restart_unlock = c:restart({seed = 7})
        local hud = c:view_model().hud
        assert(restarted and restart_unlock == nil and hud.round == 1 and hud.tier == 1)
    end
end

local function blocked(reason, ok, actual)
    assert(not ok and actual == reason, tostring(actual))
end

function tests.lobby_switch_stages_every_controller_before_commit()
    local adapters = require("turtle_session_adapter")
    local shop = require("turtle_shop_controller")
    local battle = require("turtle_battle_controller")
    local faults = {
        {adapters, "create", "injected_construction_failure"},
        {adapters, "create"},
        {shop, "new"},
        {battle, "new"},
    }
    local c = client_mod.new({friend_duel = false, seed = 7})
    assert(c:solo_mode_action("arena") == "start" and c:solo_mode_action("solo_room") == "start")
    c.ready = false
    assert(c:solo_mode_action("arena") == nil and not c:view_model().lobby.modes_ready and c.session == nil)
    blocked("action_in_progress", c:start_mode("arena"))
    c.ready = true
    assert(c:start_mode("arena") and c:buy_pet(1) and c:return_to_lobby())
    assert(c:solo_mode_action("arena") == "resume" and c:solo_mode_action("solo_room") == "confirm")
    c.coach.pending_feed = {round = 1}
    for _, fault in ipairs(faults) do
        assert(c:open_abandon("solo_room"))
        local intent = c.confirm_abandon
        local original_session, original_seed = c.session, c.next_seed
        local original_shop, original_battle, original_coach = c.shop_ctrl, c.battle_ctrl, c.coach
        local original_feedback, original_pending = original_shop.last_feedback, original_coach.pending_feed
        local original_revision, original_previous_screen = c.match_revision, c.previous_screen
        local seen, safe_before_creation = 0, false
        local owner, key, cause = fault[1], fault[2], fault[3]
        local constructor = owner[key]
        owner[key] = function(...)
            seen = seen + 1
            safe_before_creation = c.transitioning and not c:solo_mode_action("arena") and not c:solo_mode_action("solo_room")
                and c.session == original_session and c.shop_ctrl == original_shop and c.battle_ctrl == original_battle
                and c.coach == original_coach and c.next_seed == original_seed and c.match_revision == original_revision
            blocked("action_in_progress", c:start_mode("arena"))
            blocked("action_in_progress", c:confirm_solo_abandon(intent))
            if cause then return nil, cause end
            error("injected initialization error")
        end
        local switched, reason = c:confirm_solo_abandon(intent)
        owner[key] = constructor
        assert(not switched and reason == (cause or "mode_start_failed") and seen == 1 and safe_before_creation)
        assert(not c.transitioning and not c.confirm_abandon and c.screen == "lobby" and c.previous_screen == original_previous_screen)
        assert(c.session == original_session and c.next_seed == original_seed and c.match_revision == original_revision)
        assert(c.shop_ctrl == original_shop and c.battle_ctrl == original_battle and c.coach == original_coach)
        assert(c.shop_ctrl.last_feedback == original_feedback and c.coach.pending_feed == original_pending)
        assert(c:solo_mode_action("arena") == "resume" and c:continue_match())
        local gold = c:view_model().shop.gold
        assert(c:reroll() and c:view_model().shop.gold == gold - 1 and c:view_model().shop.team_size == 1)
        assert(c:return_to_lobby())
    end

    assert(c:open_abandon("solo_room"))
    local stale = c.confirm_abandon
    assert(not c:open_abandon("solo_room") and c.confirm_abandon == stale)
    assert(c:close_abandon() and c:open_abandon("solo_room"))
    local live, seed = c.confirm_abandon, c.next_seed
    blocked("stale_confirmation", c:confirm_solo_abandon(stale))
    assert(c.confirm_abandon == live and c.next_seed == seed)
    assert(c:confirm_solo_abandon(live) and c.session.mode == "solo_room")
    local switched = c.session
    blocked("stale_confirmation", c:confirm_solo_abandon(live))
    assert(c.session == switched and c.next_seed == seed + 1 and not c.transitioning)
    assert(c:view_model().shop.gold == 10 and c:view_model().shop.team_size == 0)
    assert(c:return_to_lobby() and c:open_abandon("arena"))
    local wrong_revision = c.confirm_abandon
    assert(c:start_mode("solo_room") and c:return_to_lobby())
    c.confirm_abandon = wrong_revision
    blocked("stale_confirmation", c:confirm_solo_abandon(wrong_revision))
    assert(c.session.mode == "solo_room" and c.confirm_abandon == nil)
end

function tests.lobby_resumes_and_abandons_each_live_solo_phase()
    for _, mode in ipairs({"arena", "solo_room"}) do
        for _, phase in ipairs({"shop", "battle", "settlement"}) do
            local c = client_mod.new({friend_duel = false, seed = 7})
            assert(c:start_mode(mode) and c:buy_pet(1))
            assert(c:submit_turn() and c:skip_battle() and c:next_round())
            if phase ~= "shop" then assert(c:submit_turn() and c.screen == "battle") end
            if phase == "settlement" then assert(c:skip_battle()) end
            assert(c.screen == phase and c:can_continue())
            local session, controls, settlement = c.session, c.battle_ctrl, c.last_settlement
            if phase == "battle" then assert(c:toggle_confirm_lobby(true)) end
            assert(c:return_to_lobby())
            local lobby = c:view_model().lobby
            assert(lobby.active_mode == mode and lobby.active_round == 2 and lobby.modes_ready)
            assert(c:open_petpedia() and c:close_petpedia() and c:open_settings() and c:close_settings())
            assert(c:solo_mode_action(mode) == "resume" and c:continue_match())
            assert(c.screen == phase and c.session == session and c.battle_ctrl == controls and c.last_settlement == settlement)
            local battle_clock, paused = controls.clock_ms, controls.paused
            if phase == "battle" then assert(not paused, "lobby round-trip must restore the original playing state") end
            if phase == "shop" then assert(c:click_shop_slot("pet", 1)) end
            local selection = c.shop_ctrl.selection
            assert(c:open_abandon())
            local cancelled = c.confirm_abandon
            if phase == "battle" then c:update(1) end
            assert(c:close_abandon())
            blocked("stale_confirmation", c:confirm_solo_abandon(cancelled))
            assert(c.screen == phase and c.session == session and c.battle_ctrl == controls and c.last_settlement == settlement)
            assert(controls.clock_ms == battle_clock and controls.paused == paused and c.shop_ctrl.selection == selection)
            if phase == "shop" then
                local gold = c:view_model().shop.gold
                assert(c:reroll() and c:view_model().shop.gold == gold - 1)
            elseif phase == "battle" then
                c:update(0.3)
                assert(controls.clock_ms > battle_clock)
            else
                local battles = c.completed_battles
                assert(c:replay_battle() and c:return_to_lobby() and c:continue_match() and c.screen == "battle")
                assert(c:skip_battle() and c.screen == "settlement" and c.completed_battles == battles)
            end
            assert(c:open_abandon())
            local intent = c.confirm_abandon
            assert(c:confirm_solo_abandon(intent))
            blocked("stale_confirmation", c:confirm_solo_abandon(intent))
            assert(c.screen == "lobby" and c.session == nil and not c:can_continue() and not c.last_settlement)
            assert(not c.battle_ctrl:has_battle() and not c.coach.active and c:solo_mode_action(mode) == "start")
            assert(c:start_mode(mode) and c.session ~= session and c:view_model().hud.round == 1)
        end
    end
end

function tests.lobby_naming_resumes_but_terminal_settlement_does_not()
    for _, mode in ipairs({"arena", "solo_room"}) do
        local c = client_mod.new({friend_duel = false, seed = 7})
        assert(c:start_mode(mode) and c:buy_pet(1) and c:request_battle())
        assert(c:select_team_name_word("prefix", 1) and c:select_team_name_word("suffix", 2))
        local picker = c:team_name_picker()
        assert(c:return_to_lobby() and c:can_continue() and c:solo_mode_action(mode) == "resume")
        assert(c:continue_match() and c:team_name_picker() == picker and c:confirm_team_name())
        assert(c:skip_battle())
        for _ = 1, 15 do
            if c.last_settlement.ended then break end
            assert(c:next_round() and c:submit_turn())
            if c.screen == "battle" then assert(c:skip_battle()) end
        end
        assert(c.last_settlement.ended and not c:can_continue() and not c:open_abandon())
        assert(c:return_to_lobby())
        local lobby = c:view_model().lobby
        assert(not lobby.can_continue and not lobby.active_mode and not lobby.active_round)
        assert(c:solo_mode_action(mode) == "start")
    end
end

function tests.lobby_preserves_final_original_battle_until_settlement()
    local adapter = require("turtle_session_adapter")
    for _, mode in ipairs({"solo_room", "arena"}) do
        for _, abandon in ipairs({false, true}) do
            local c = client_mod.new({friend_duel = false, seed = 7, auto_enter_settlement = false})
            assert(c:start_mode(mode) and c:buy_pet(1))
            for round = 1, 5 do
                assert(c:submit_turn() and c.screen == "battle" and c.battle_ctrl.round == round)
                if round < 5 then assert(c:skip_battle() and not c.last_settlement.ended and c:next_round()) end
            end
            if mode == "solo_room" then
                local eliminated = adapter.room_snapshot(c.session)
                assert(eliminated.phase == "settlement" and eliminated.active == false,
                    "the room must already know the elimination before the client presents it")
            else
                assert(c.session.run.phase == "battle" and c.session.run.lives == 1 and c.session.run.battle.outcome == "loss")
            end
            local session, playback = c.session, c.battle_ctrl
            assert(not playback.finished and not c.last_settlement and not c.last_completed_run)
            assert(c:can_continue() and c:open_abandon() and c:close_abandon())
            assert(c:replay_battle() and c:can_continue(), "restarting the original playback still has an unsettled result")
            assert(c:return_to_lobby() and c:view_model().lobby.active_mode == mode and c:solo_mode_action(mode) == "resume")
            assert(c:continue_match() and c.screen == "battle" and c.session == session and c.battle_ctrl == playback)
            for _ = 1, 10 do
                if playback.finished then break end
                c:update(10)
            end
            assert(playback.finished and c.screen == "battle" and not c.last_settlement)
            assert(c:return_to_lobby() and c:solo_mode_action(mode) == "resume")
            assert(c:continue_match() and c.screen == "battle" and c.battle_ctrl == playback and playback.finished)
            assert(c:open_abandon())
            if abandon then
                assert(c:confirm_solo_abandon(c.confirm_abandon))
                assert(not c.session and c.screen == "lobby" and not c:can_continue() and c.completed_battles == 4)
                assert(c:solo_mode_action(mode) == "start")
            else
                assert(c:close_abandon() and c:enter_settlement())
                assert(c.last_settlement.ended and c.completed_battles == 5 and c.last_completed_run.rounds == 5)
                assert(not c:can_continue() and not c:open_abandon())
                assert(c:replay_battle() and c.is_replaying_battle and not c:can_continue() and not c:open_abandon())
                assert(c:skip_battle() and c.completed_battles == 5 and c.last_completed_run.rounds == 5)
                assert(c:replay_battle() and c:return_to_lobby())
                assert(not c:view_model().lobby.active_mode and c:solo_mode_action(mode) == "start")
                blocked("no_active_match", c:continue_match())
            end
        end
    end
end

local names = {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
    tests[name]()
    print("PASS: " .. name)
end
print(string.format("ALL %d CLIENT STATE TESTS PASSED (%s)", #names, _VERSION))
