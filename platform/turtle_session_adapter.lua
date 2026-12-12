-- Authoritative mode session adapter (Arena / Solo 1+7 AI Room / Optional Friend 1v1 Duel),
-- standings, and settlement ViewModels.
-- Public 8-player online matchmaking is permanently disabled:
--   - "arena": local 10-win Arena on full Turtle Pack catalog (authority = "local_arena")
--   - "solo_room": local 1 human + 7 AI 8-seat Battle Royale on full Turtle Pack catalog (authority = "local_solo_room")
--   - "friend_duel": optional 2-player real-time Friend 1v1 via native Miliastra graphs (authority = "server")
local run_mod = require("autopets.turtle.run")
local mp_mod = require("autopets.turtle.multiplayer")
local native_starting_lives = require("autopets.data").rules.start_lives
-- BEGIN FRIEND DUEL
local bridge_mod
-- END FRIEND DUEL

local adapter = {}

adapter.SOLO_MODES = {
    {id = "arena", title = "单人竞技场", subtitle = "十胜夺冠，五颗心容错，自由配队闯关", seats = 1},
    {id = "solo_room", title = "八人锦标赛", subtitle = "1真人 + 7 AI 同场混战，八席角逐冠军", seats = 8},
}

adapter.MODES = {
    adapter.SOLO_MODES[1],
    adapter.SOLO_MODES[2],
    -- BEGIN FRIEND DUEL
    {id = "friend_duel", title = "好友 1v1", subtitle = "双人实时对决，五颗心决胜", seats = 2},
    -- END FRIEND DUEL
}

adapter.GUIDE_STEPS = {
    "【招宠布阵】点选或拖动小动物上阵，右侧靠前先交锋",
    "【合体升星】同名动物叠放升级，解锁更强技能与奖励",
    "【食物冻结】给主力喂食增益，心仪货位可冻结留到下轮",
    "【自动交锋】点击出战自动对决，支持倍速、暂停与回看",
}

adapter.OUTCOME_LABELS = {
    win = "本轮胜利", loss = "本轮落败", draw = "本轮平局", bye = "本轮轮空",
}

adapter.AUTHORITY_LABELS = {
    server = "好友 1v1",
    local_arena = "单人竞技场",
    local_solo_room = "八人锦标赛",
    local_offline = "本地练习",
}

local BOT_STYLES = {"召唤流机器人", "养成流机器人", "狙击流机器人", "均衡流机器人"}

function adapter.is_solo_mode(mode)
    return mode == "arena" or mode == "solo_room"
end

function adapter.seat_name(seat_info, my_seat, player_name)
    if seat_info.seat == my_seat then return player_name or "我" end
    if seat_info.kind == "human" then return "好友 " .. tostring(seat_info.seat) .. " 号" end
    return string.format("%s #%d", BOT_STYLES[(seat_info.seat - 1) % #BOT_STYLES + 1], seat_info.seat)
end

function adapter.find_seat(seats, index)
    for _, s in ipairs(seats or {}) do
        if s.seat == index then return s end
    end
end

function adapter.authority(ses)
    if not ses then return "local_offline" end
    if ses.authority then return ses.authority end
    if ses.mode == "arena" then return "local_arena" end
    if ses.mode == "solo_room" then return "local_solo_room" end
    return ses.online_bridge and "server" or "local_offline"
end

function adapter.is_server_authoritative(ses)
    return adapter.authority(ses) == "server"
end

local function rank_standings(rows)
    table.sort(rows, function(a, b)
        if a.active ~= b.active then return a.active end
        if a.place and b.place and a.place ~= b.place then return a.place < b.place end
        if a.lives ~= b.lives then return a.lives > b.lives end
        if a.wins ~= b.wins then return a.wins > b.wins end
        return a.seat < b.seat
    end)
    for i, row in ipairs(rows) do row.rank = row.place or i end
end

function adapter.build_standings(pub, my_seat, player_name)
    if not pub or not pub.seats then return {} end
    local rows = {}
    for _, s in ipairs(pub.seats) do
        rows[#rows + 1] = {
            seat = s.seat, name = adapter.seat_name(s, my_seat, player_name),
            is_self = s.seat == my_seat, kind = s.kind, lives = s.lives or 0, wins = s.wins or 0,
            place = s.place, active = s.active == true, ready = s.ready == true,
            byes = s.byes or 0, outcome = s.outcome, opponent = s.opponent,
            elimination_reason = s.elimination_reason, disconnected = s.disconnected == true,
        }
    end
    rank_standings(rows)
    return rows
end

-- BEGIN FRIEND DUEL
local function resolve_online_bridge(opts, catalog, engine)
    if opts.online_bridge then return opts.online_bridge end
    if opts.transport or opts.script then
        if not bridge_mod then
            local mod_name = "turtle_online_bridge"
            local ok, loaded = pcall(require, mod_name)
            if ok then bridge_mod = loaded end
        end
        if not bridge_mod then return nil end
        local wp = opts.wire_profile or "release"
        return bridge_mod.new({
            transport = opts.transport, script = opts.script, game = opts.game,
            wire_profile = wp,
            catalog = opts.bridge_catalog or (wp == "turtle" and catalog or nil),
            resolver = opts.resolver or (wp == "turtle" and engine and engine.resolve or nil),
            codec = opts.codec, shop_rules = opts.shop_rules,
            on_update = opts.on_update, on_replay = opts.on_replay,
            on_replay_mismatch = opts.on_replay_mismatch, on_mode_started = opts.on_mode_started,
        })
    end
    return nil
end
-- END FRIEND DUEL

function adapter.create(mode, seed, player_id, catalog, engine, opts)
    opts = opts or {}
    local grace = opts.grace_seconds or 30
    local ses = {
        mode = mode, seed = seed, player_id = player_id, opts = opts,
        waiting_opponent = false, room_clock = 0, authority = "local_offline",
    }
    -- 1. Single-player Arena: 100% local on full Turtle catalog, zero bridge consultation.
    if mode == "arena" then
        ses.authority = "local_arena"
        ses.ghost_pool = opts.ghost_pool or mp_mod.new_ghost_pool(seed, catalog)
        ses.run = run_mod.new(seed, catalog, engine, {
            ghosts = ses.ghost_pool, player_id = player_id, damage_mode = opts.damage_mode or "flat",
        })
        return ses
    end
    -- 2. Local 1 human + 7 AI 8-seat Battle Royale: 100% local on full Turtle catalog, zero bridge consultation.
    if mode == "solo_room" then
        ses.authority = "local_solo_room"
        local room = mp_mod.new_room(seed, {
            seats = 8, starting_lives = opts.starting_lives or 5, replay_player = player_id,
            grace_seconds = grace, on_timeout = "bot_takeover", catalog = catalog,
        })
        ses.seat = assert(room:join(player_id))
        assert(room:start())
        ses.room = room
        return ses
    end
    -- 3. Optional Friend 1v1 Duel (controlled by compile-time switch).
    if mode == "friend_duel" then
        -- BEGIN FRIEND DUEL
        local bridge = resolve_online_bridge(opts, catalog, engine)
        if bridge then
            if not bridge.is_connected() then
                local ok, err = bridge.connect()
                if not ok then return nil, err or "no_transport" end
            end
            ses.authority = "server"
            ses.online_bridge = bridge
            local lobby = bridge.lobby_state and bridge.lobby_state()
            if lobby and lobby.lifecycle then ses.match_id = lobby.match_id end
            ses.starting_lives = opts.starting_lives or native_starting_lives
            local active_mode = bridge.mode()
            if active_mode and active_mode ~= "friend_duel" then return nil, "wrong_mode" end
            if active_mode == nil and opts.auto_request_mode == true then
                local req_ok, req_reason = bridge.request_mode("friend_duel")
                if not req_ok then return nil, req_reason end
            elseif active_mode == "friend_duel" then
                if not ses.match_id then bridge.sync(false) end
            elseif opts.require_online == true then
                return nil, "lobby_unsynced"
            end
            return ses
        end
        if opts.require_online == true then
            return nil, "no_transport"
        end
        -- Offline 2-seat simulation (pure Lua rules testing only)
        ses.authority = "local_offline"
        local room = mp_mod.new_room(seed, {
            seats = 2, starting_lives = opts.starting_lives or 5,
            grace_seconds = grace, on_timeout = "bot_takeover", catalog = catalog,
        })
        ses.seat = assert(room:join(player_id))
        ses.opponent_id = opts.opponent_id or "rival_bot"
        ses.remote_opponent = opts.remote_opponent == true
        assert(room:join(ses.opponent_id))
        assert(room:start())
        if not ses.remote_opponent then
            assert(room:disconnect(2, 0))
            assert(room:advance_clock(grace))
            ses.room_clock = grace
        end
        ses.room = room
        if true then return ses end
        -- END FRIEND DUEL
        return nil, "mode_unavailable"
    end
    return nil, "invalid_mode"
end

function adapter.room_snapshot(ses)
    if not ses then return nil end
    if ses.authority == "server" and ses.online_bridge then
        local snap = ses.online_bridge.room_snapshot()
        if not ses.match_id then return snap end
        if snap and snap.match_id == ses.match_id then ses.last_server_snapshot = snap end
        return ses.last_server_snapshot
    end
    if ses.remote_snapshot then return ses.remote_snapshot end
    if ses.room then return ses.room:snapshot(ses.player_id) end
    return nil
end

function adapter.round_snapshot(ses, round)
    if not ses then return nil end
    if ses.authority == "server" and ses.online_bridge and ses.online_bridge.round_snapshot then
        local snap = ses.online_bridge.round_snapshot(round)
        if not ses.match_id or (snap and snap.match_id == ses.match_id) then return snap end
    end
    return adapter.room_snapshot(ses)
end

function adapter.replay_for_round(ses, round)
    if not ses or not round then return nil end
    if ses.authority == "server" and ses.online_bridge and ses.online_bridge.replay_for_round then
        if not ses.match_id or ses.online_bridge.lobby_state().match_id == ses.match_id then
            return ses.online_bridge.replay_for_round(round)
        end
    end
    local snap = adapter.room_snapshot(ses)
    return snap and snap.battle and snap.battle.round == round and snap.battle or nil
end

-- Mark live local shop offers only in the UI snapshot. Weak keys let replaced offers be collected.
local local_offer_uids, next_local_offer_uid = setmetatable({}, {__mode = "k"}), 1
local function local_shop_snapshot(store)
    local snap = store:snapshot()
    for _, shelf in ipairs({"pets", "foods", "rewards"}) do
        for index, offer in pairs(snap[shelf]) do
            if offer then
                local live = store[shelf][index]
                local uid = local_offer_uids[live]
                if not uid then
                    uid, next_local_offer_uid = next_local_offer_uid, next_local_offer_uid + 1
                    local_offer_uids[live] = uid
                end
                offer.offer_uid = uid
            end
        end
    end
    return snap
end

local function local_room(ses)
    return ses.mode == "solo_room" and not ses.remote_snapshot and ses.room
end

local function room_shop_snapshot(ses)
    local room = local_room(ses)
    if not room then
        local snap = adapter.room_snapshot(ses)
        return snap and snap.shop or nil
    end
    local seat = room.seats[room.players[ses.player_id]]
    if not seat or not seat.store then return nil end
    -- Match room:snapshot's private shop fields without copying the replay or standings.
    local shop = seat.store:snapshot()
    shop.rng_state, shop.next_uid = nil, nil
    return shop
end

function adapter.shop_snapshot(ses, for_view)
    if not ses then return nil end
    if ses.mode == "arena" then
        local store = ses.run.shop
        return for_view and local_shop_snapshot(store) or store:snapshot()
    end
    if ses.authority == "server" and ses.online_bridge then
        if not ses.match_id then return ses.online_bridge.shop_snapshot() end
        local snap = adapter.room_snapshot(ses)
        return snap and snap.shop or nil
    end
    if ses.room and for_view then
        local seat = ses.room.seats[ses.seat]
        if seat and seat.store then return local_shop_snapshot(seat.store) end
    end
    return room_shop_snapshot(ses)
end

function adapter.lobby_state(ses_or_bridge)
    local bridge = ses_or_bridge and (ses_or_bridge.online_bridge or (ses_or_bridge.lobby_state and ses_or_bridge))
    if bridge then return bridge.lobby_state() end
    return {authority = "local_offline", connected = false, synced = false, mode = nil}
end

-- Local score readers never need to copy the shop or the replay's per-event boards.
local function room_scores(ses)
    if not local_room(ses) then return adapter.room_snapshot(ses) end
    local view = ses.room:public_snapshot()
    local me = ses.room.seats[ses.seat]
    view.seat, view.lives, view.place, view.active = ses.seat, me.lives, me.place, me.active
    return view
end

function adapter.is_ended(ses)
    if not ses then return true end
    if ses.mode == "arena" then return ses.run.phase == "ended" end
    if ses.authority == "server" and ses.match_id then
        local lb = ses.online_bridge.lobby_state()
        if lb.match_id ~= ses.match_id or lb.participant ~= 1 or lb.phase ~= 2 then return true end
    end
    local snap = room_scores(ses)
    if not snap then
        return ses.authority ~= "server"
    end
    return snap.phase == "ended" or snap.active == false
end

function adapter.can_resume(ses)
    if not ses then return false end
    return not adapter.is_ended(ses)
end

local function server_action(ses, method, ...)
    local bridge = ses.online_bridge
    if ses.match_id and bridge.lobby_state().match_id ~= ses.match_id then return nil, "wrong_phase" end
    return bridge[method](...)
end

local function request_state(ses)
    if not ses.room then return nil end
    local room = local_room(ses)
    if not room then return ses.room:snapshot(ses.player_id) end
    local seat = room.seats[room.players[ses.player_id]]
    if not seat then return nil end
    return {phase = room.phase, round = room.round, next_sequence = seat.sequence + 1}
end

function adapter.apply_shop(ses, action, cmd)
    if not ses then return nil, "wrong_phase" end
    if ses.mode == "arena" then
        if ses.run.phase ~= "preparation" then return nil, "wrong_phase" end
        if action == "buy" then return ses.run:shop_action("buy", cmd.offer, cmd.target, cmd.reward)
        elseif action == "combine" then return ses.run:shop_action("combine", cmd.offer, cmd.target, cmd.reward)
        elseif action == "merge" then return ses.run:shop_action("merge", cmd.from, cmd.to)
        elseif action == "sell" then return ses.run:shop_action("sell", cmd.target)
        elseif action == "move" then return ses.run:shop_action("move", cmd.from, cmd.to)
        elseif action == "reroll" then return ses.run:shop_action("reroll")
        elseif action == "feed" then return ses.run:shop_action("feed", cmd.offer, cmd.target)
        elseif action == "freeze" then return ses.run:shop_action("freeze", cmd.kind, cmd.offer, cmd.frozen) end
        return nil, "invalid_action"
    end
    if ses.authority == "server" and ses.online_bridge then
        return server_action(ses, "send_shop_action", action, cmd)
    end
    local snap = request_state(ses)
    if not snap or snap.phase ~= "preparation" then return nil, "wrong_phase" end
    local req_cmd = {action = action}
    for k, v in pairs(cmd or {}) do req_cmd[k] = v end
    return ses.room:request(ses.player_id, {
        round = snap.round, sequence = snap.next_sequence, action = "shop", command = req_cmd,
    })
end

function adapter.submit_ready(ses, on_ready_receipt)
    if not ses then return nil, "wrong_phase" end
    if ses.authority == "server" and ses.online_bridge then
        local ok, res = server_action(ses, "send_ready", on_ready_receipt)
        if ok then ses.waiting_opponent = true end
        return ok, res
    end
    local snap = request_state(ses)
    if not snap then return nil, "wrong_phase" end
    return ses.room:request(ses.player_id, {round = snap.round, sequence = snap.next_sequence, action = "ready"})
end

function adapter.advance_round(ses)
    if not ses then return nil, "wrong_phase" end
    if ses.authority == "server" and ses.online_bridge then return server_action(ses, "send_advance") end
    if ses.mode == "arena" then return ses.run:advance() end
    if ses.room then return ses.room:advance() end
    return nil, "wrong_phase"
end

function adapter.forfeit(ses)
    if not ses then return nil, "wrong_phase" end
    if ses.authority == "server" and ses.online_bridge then return server_action(ses, "send_forfeit") end
    return nil, "unsupported_offline"
end

function adapter.sync(ses, retransmit)
    if ses and ses.authority == "server" and ses.online_bridge then return server_action(ses, "sync", retransmit) end
    return true
end

function adapter.disconnect(ses, now)
    if not ses then return nil, "wrong_phase" end
    if ses.authority == "server" and ses.online_bridge then return server_action(ses, "mark_disconnected") end
    if not ses.room then return nil, "wrong_phase" end
    local t = now or ses.room_clock
    ses.room_clock = math.max(ses.room_clock, t)
    return ses.room:disconnect(ses.seat, t)
end

function adapter.reconnect(ses, now)
    if not ses then return nil, "wrong_phase" end
    if ses.authority == "server" and ses.online_bridge then return server_action(ses, "reconnect") end
    if not ses.room then return nil, "wrong_phase" end
    local t = now or ses.room_clock
    ses.room_clock = math.max(ses.room_clock, t)
    return ses.room:reconnect(ses.seat, t)
end

function adapter.update(ses, dt)
    if ses and ses.authority == "server" and ses.online_bridge then ses.online_bridge.update(dt) end
end

function adapter.own_wins(ses, _current, fallback)
    if ses and ses.authority == "server" and ses.mode == "friend_duel" then
        return 0, true, 0
    end
    return fallback
end

function adapter.battle_score(ses)
    if not ses then return 0, 0 end
    if ses.mode == "arena" and ses.run then return ses.run.wins or 0, ses.run.lives or 0 end
    if local_room(ses) then
        local me = ses.room.seats[ses.seat]
        return me.wins, me.lives
    end
    local snap = adapter.room_snapshot(ses)
    if not snap then return 0, 0 end
    local me = adapter.find_seat(snap.seats, snap.seat)
    local wins, unknown = adapter.own_wins(ses, snap, me and me.wins or 0)
    return wins, snap.lives or 0, unknown
end

function adapter.capture_lineup_snapshot(shop_snap)
    local team = shop_snap and shop_snap.team or {}
    local slots = {}
    for i = 1, 5 do
        local u = team[i]
        if u and not u.empty and u.id then
            slots[i] = {
                slot = i, empty = false, id = u.id, uid = u.uid,
                art_id = u.art_id or u.id, art_kind = u.art_kind or "pet",
                level = u.level or 1, xp = u.xp or 0,
                attack = u.attack or 1, health = u.health or 1,
                perk = u.perk,
            }
        else
            slots[i] = {slot = i, empty = true}
        end
    end
    return slots
end

local function resolve_deltas(hud, cur_lives, cur_wins, is_bye)
    if is_bye then
        return cur_lives, cur_lives, 0, cur_wins, cur_wins, 0
    end
    local pre_p = hud and hud.pre and hud.pre.player
    local post_p = hud and hud.post and hud.post.player
    local pre_l = (pre_p and pre_p.lives ~= nil) and pre_p.lives or cur_lives
    local post_l = (post_p and post_p.lives ~= nil) and post_p.lives or cur_lives
    local pre_w = (pre_p and pre_p.wins ~= nil) and pre_p.wins or cur_wins
    local post_w = (post_p and post_p.wins ~= nil) and post_p.wins or cur_wins
    local dl = (pre_l ~= nil and post_l ~= nil) and (post_l - pre_l) or 0
    local dw = (pre_w ~= nil and post_w ~= nil) and (post_w - pre_w) or 0
    return pre_l, post_l, dl, pre_w, post_w, dw
end

local function settlement_scores(ses, round_hint)
    local latest = room_scores(ses) or {round = 1, seats = {}, seat = 0, lives = 0, phase = "settlement"}
    if local_room(ses) then return latest, latest end
    return latest, (round_hint and adapter.round_snapshot(ses, round_hint)) or latest
end

local function replay_outcome(ses, round, seat)
    if local_room(ses) then return end
    local replay = adapter.replay_for_round(ses, round)
    local outcome = replay and replay.outcome_name or nil
    if outcome and replay.right == seat then
        return outcome == "win" and "loss" or (outcome == "loss" and "win" or outcome)
    end
    return outcome
end

function adapter.build_settlement(ses, battle_ctrl, player_name, bye_flag, round_hint)
    local final_board = battle_ctrl:has_battle() and battle_ctrl:final_board() or {player = {}, enemy = {}}
    local auth = adapter.authority(ses)
    local meta = battle_ctrl.meta
    local hud = meta and meta.hud_snapshot
    local lineup = ses.lineup_snapshot
    if not lineup then
        local live_shop = adapter.shop_snapshot(ses)
        if live_shop then lineup = adapter.capture_lineup_snapshot(live_shop) end
    end
    if ses.mode == "arena" then
        local snap = ses.run:snapshot("scores")
        local outcome = snap.battle and snap.battle.outcome or "draw"
        local ended = snap.phase == "ended"
        local victory = ended and snap.wins >= 10
        local title = ended and (victory and "十胜夺冠！" or "征程结束") or adapter.OUTCOME_LABELS[outcome]
        local pre_l, post_l, dl, pre_w, post_w, dw = resolve_deltas(hud, snap.lives, snap.wins, false)
        return {
            mode = "arena", authority = auth, authority_label = adapter.AUTHORITY_LABELS[auth],
            round = snap.round, outcome = outcome,
            outcome_label = adapter.OUTCOME_LABELS[outcome] or tostring(outcome),
            final_title = title, finale_state = ended and (victory and "arena_victory" or "arena_eliminated") or nil,
            bye = false, ended = ended, victory = victory,
            wins = snap.wins, max_wins = 10, lives = snap.lives, max_lives = 5,
            pre_lives = pre_l, post_lives = post_l, lives_delta = dl,
            pre_wins = pre_w, post_wins = post_w, wins_delta = dw,
            place = ended and (victory and 1 or nil) or nil,
            lineup_snapshot = lineup,
            surviving_team = final_board.player, enemy_surviving_team = final_board.enemy,
            standings = {}, can_replay_battle = battle_ctrl:has_battle(),
            can_next_round = not ended, can_fast_forward = false, can_restart = true,
        }
    end
    local latest, snap = settlement_scores(ses, round_hint)
    local me = adapter.find_seat(snap.seats, snap.seat) or {}
    local duel_hud = hud and hud.duel_scope and hud.round == round_hint and not bye_flag and hud
    local round = duel_hud and duel_hud.round or snap.round
    local historical_duel = duel_hud and latest.round > round
    local replay_out = replay_outcome(ses, round, snap.seat)
    local outcome = bye_flag and "bye" or (duel_hud and meta.outcome) or me.outcome or replay_out or "draw"
    local standings = adapter.build_standings(latest, latest.seat, player_name)
    local lives = latest.lives or snap.lives or 0
    if duel_hud then
        lives = duel_hud.post.player.lives
        for _, row in ipairs(standings) do
            local side = row.is_self and duel_hud.post.player or duel_hud.post.enemy
            row.lives = side.lives
            if historical_duel then
                row.place, row.wins = nil, 0
                row.active = (row.lives or 0) > 0
            end
        end
        if historical_duel then
            if duel_hud.post.player.lives ~= nil and duel_hud.post.enemy.lives ~= nil then
                rank_standings(standings)
            else
                table.sort(standings, function(a, b) return a.seat < b.seat end)
                for _, row in ipairs(standings) do
                    row.rank, row.rank_unknown = nil, true
                end
            end
        end
    end
    local room_ended = latest.phase == "ended"
    local player_ended = room_ended or latest.active == false
    local place = latest.place or snap.place
    local victory = player_ended and place == 1
    local show_finale = player_ended and not historical_duel
    local title = show_finale
        and (victory and (ses.mode == "friend_duel" and "1v1 决斗获胜！" or "八人锦标赛夺冠！")
            or string.format("止步第 %d 名", place or #standings))
        or adapter.OUTCOME_LABELS[outcome]
    local finale_state = nil
    if show_finale then
        if ses.mode == "friend_duel" then
            finale_state = victory and "duel_victory" or "duel_eliminated"
        else
            finale_state = victory and "solo_champion" or "solo_eliminated"
        end
    end
    local is_server = auth == "server"
    local wins, wins_unknown, own_wins = adapter.own_wins(ses, latest, me.wins or 0)
    local can_next = not player_ended and (not is_server or (ses.mode == "friend_duel" and not latest.continued))
    local pre_l, post_l, dl, pre_w, post_w, dw = resolve_deltas(hud, lives, wins, outcome == "bye")
    return {
        mode = ses.mode, authority = auth, authority_label = adapter.AUTHORITY_LABELS[auth],
        round = (player_ended and ses.eliminated_round) or round, outcome = outcome,
        outcome_label = adapter.OUTCOME_LABELS[outcome] or tostring(outcome),
        final_title = title, finale_state = finale_state,
        historical_duel = historical_duel, bye = outcome == "bye", ended = player_ended,
        room_ended = room_ended, victory = victory,
        wins = wins, wins_unknown = wins_unknown, own_wins = own_wins, lives = lives,
        pre_lives = pre_l, post_lives = post_l, lives_delta = dl,
        pre_wins = pre_w, post_wins = post_w, wins_delta = dw,
        max_lives = ses.room and ses.room.starting_lives or ses.starting_lives or 5,
        place = place, winner_seat = latest.winner or snap.winner, reason = latest.reason or snap.reason,
        remaining = latest.remaining,
        lineup_snapshot = lineup,
        surviving_team = outcome == "bye" and {} or final_board.player,
        enemy_surviving_team = outcome == "bye" and {} or final_board.enemy,
        standings = standings, can_replay_battle = outcome ~= "bye" and battle_ctrl:has_battle(),
        can_next_round = can_next, can_fast_forward = (not is_server) and player_ended and not room_ended,
        can_restart = not is_server,
    }
end

function adapter.max_lives(ses)
    if ses.mode == "arena" then return 5 end
    return ses.room and ses.room.starting_lives or ses.starting_lives or native_starting_lives
end

function adapter.build_hud(ses, shop_vm, player_name)
    if not ses then return nil, {} end
    local auth = adapter.authority(ses)
    if ses.mode == "arena" then
        local snap = ses.run:snapshot("scores")
        return {
            mode = "arena", authority = auth, authority_label = adapter.AUTHORITY_LABELS[auth],
            round = snap.round, tier = snap.shop.tier, gold = snap.shop.gold,
            wins = snap.wins, max_wins = 10, lives = snap.lives, max_lives = adapter.max_lives(ses), capacity = 1,
        }, {}
    end
    local snap = room_scores(ses)
    local me = snap and adapter.find_seat(snap.seats, snap.seat) or {}
    local standings = adapter.build_standings(snap, snap and snap.seat, player_name)
    local alive = 0
    for _, row in ipairs(standings) do if row.active then alive = alive + 1 end end
    local bridge = ses.online_bridge
    local wins, wins_unknown, own_wins = adapter.own_wins(ses, snap, me.wins or 0)
    return {
        mode = ses.mode, authority = auth, authority_label = adapter.AUTHORITY_LABELS[auth],
        round = snap and snap.round or 1, tier = shop_vm and shop_vm.tier or 1,
        gold = shop_vm and shop_vm.gold or 0, lives = snap and snap.lives or 0,
        wins = wins, wins_unknown = wins_unknown, own_wins = own_wins,
        max_lives = adapter.max_lives(ses),
        place = snap and snap.place, alive_count = alive,
        capacity = snap and snap.capacity or (ses.mode == "solo_room" and 8 or 2),
        remaining = snap and snap.remaining or nil,
        pending_action = bridge and (bridge.pending_action() ~= nil) or false,
        replay_mismatch_count = bridge and bridge.replay_mismatch_count() or 0,
        disconnected = (bridge and bridge.is_disconnected()) or me.disconnected == true,
    }, standings
end

adapter.EXIT_QUALIFICATION_RULES = {
    min_completed_battles = 1,
    min_play_seconds = 60,
}

local function non_neg_int(v)
    local n = math.floor(tonumber(v) or 0)
    return n > 0 and n or 0
end

local function clamp_placement(v)
    local n = math.floor(tonumber(v) or 0)
    if n >= 1 and n <= 8 then return n end
    return 0
end

local function extract_session_exit_stats(ses, last_settlement)
    if not ses then return nil end
    if ses.mode == "arena" and ses.run then
        local snap = ses.run:snapshot("scores")
        local ended = snap.phase == "ended"
        local victory = ended and (snap.wins or 0) >= 10
        local outcome_code = ended and (victory and 1 or 2) or 0
        return {
            outcome_code = outcome_code,
            wins = non_neg_int(snap.wins),
            rounds = non_neg_int(snap.round),
            placement = victory and 1 or 0,
            ended = ended,
        }
    end
    local snap = room_scores(ses)
    if snap then
        local me = adapter.find_seat(snap.seats, snap.seat) or {}
        local ended = snap.phase == "ended" or snap.active == false
        local place = clamp_placement(snap.place or me.place or (last_settlement and last_settlement.place))
        local victory = ended and place == 1
        local outcome_code = ended and (victory and 1 or 2) or 0
        local wins = non_neg_int(me.wins or (last_settlement and last_settlement.wins) or 0)
        return {
            outcome_code = outcome_code,
            wins = wins,
            rounds = non_neg_int((ended and ses.eliminated_round) or snap.round),
            placement = ended and place or 0,
            ended = ended,
        }
    end
    return nil
end

function adapter.evaluate_exit_qualification(state, rules_override)
    state = type(state) == "table" and state or {}
    local rules = type(rules_override) == "table" and rules_override or state.rules or adapter.EXIT_QUALIFICATION_RULES
    local min_battles = math.max(1, non_neg_int(rules.min_completed_battles or adapter.EXIT_QUALIFICATION_RULES.min_completed_battles))
    local min_seconds = math.max(1, tonumber(rules.min_play_seconds) or adapter.EXIT_QUALIFICATION_RULES.min_play_seconds)

    local completed_battles = non_neg_int(state.completed_battles)
    local play_seconds = math.max(0, tonumber(state.play_seconds) or 0)

    local outcome_code, wins, rounds, placement = 0, 0, 0, 0
    local ses_stats = extract_session_exit_stats(state.session, state.last_settlement)
    if ses_stats then
        outcome_code = ses_stats.outcome_code
        wins = ses_stats.wins
        rounds = ses_stats.rounds
        placement = ses_stats.placement
    elseif type(state.last_completed_run) == "table" then
        local rec = state.last_completed_run
        local raw_code = math.floor(tonumber(rec.outcome_code) or 0)
        outcome_code = (raw_code == 1 or raw_code == 2) and raw_code or 0
        wins = non_neg_int(rec.wins)
        rounds = non_neg_int(rec.rounds)
        placement = clamp_placement(rec.placement)
    else
        local raw_code = math.floor(tonumber(state.outcome_code) or 0)
        outcome_code = (raw_code == 1 or raw_code == 2) and raw_code or 0
        wins = non_neg_int(state.wins)
        rounds = non_neg_int(state.rounds)
        placement = clamp_placement(state.placement)
    end

    local qualified = outcome_code ~= 0
        or completed_battles >= min_battles
        or play_seconds >= min_seconds
    local early_exit = outcome_code == 0 and (not qualified)

    local warning_text
    if outcome_code == 1 then
        warning_text = "恭喜取得本局胜利！\n\n点击「确认退出」将向千星提交正式胜利结算与本局战绩，并结束当前关卡。"
    elseif outcome_code == 2 then
        warning_text = "本局征程已结束。\n\n点击「确认退出」将向千星提交本局结算与战绩记录，并结束当前关卡。"
    elseif qualified then
        warning_text = "已完成有效对局体验，现在退出将按正常中途离场结算（不会记为逃跑，也不会误判胜利）。\n\n点击「确认退出」可立即结束当前关卡，也可按 ESC 键退出。"
    else
        warning_text = string.format(
            "提示：本局尚未完成 %d 场有效战斗（或游玩未满 %d 秒），现在离开将向千星标记为提前离场，可能不计入有效对局。\n\n你仍可点击「确认退出」立即离开，或点「留在这里」继续游玩。",
            min_battles, math.floor(min_seconds)
        )
    end

    return {
        qualified = qualified,
        early_exit = early_exit,
        outcome_code = outcome_code,
        wins = wins,
        rounds = rounds,
        placement = placement,
        completed_battles = completed_battles,
        play_seconds = play_seconds,
        warning_text = warning_text,
    }
end

return adapter
