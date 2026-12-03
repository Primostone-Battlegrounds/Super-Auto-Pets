-- Native Miliastra online signal bridge for Turtle Pack v4 (Lobby / 1v1 Duel / 8-Player Room).
-- Pure Lua 5.3/5.4, dot-call facade (0 cross-script warnings).
-- Default wire_profile="release" matches GIL compiled server graphs (autopets.release_data + autopets.battle);
-- optional wire_profile="turtle" supports full 1..106 Turtle Pack wire codec & engine.
local catalog_mod, engine_mod = require("autopets.turtle.catalog"), require("autopets.turtle.engine")
local release_data_mod, release_battle_mod = require("autopets.release_data"), require("autopets.battle")

local M = {}
local MODE_SIGNALS = {room = {"AP_RoomView", "AP_RoomBattle", "AP_RoomReplay"}}
local MODE_IDS, MODE_NAMES = {room = 8, [8] = 8}, {[8] = "room"}
local LEAVE_TO_MODE = {room = 6}
-- BEGIN DIAGNOSTIC DUEL
MODE_SIGNALS.duel = {"AP_DuelSnapshot", "AP_DuelMarket", "AP_DuelReplay"}
MODE_IDS.duel, MODE_IDS[2], MODE_NAMES[2], LEAVE_TO_MODE.duel = 2, 2, "duel", 5
local DUEL_PHASES = {[0] = "preparation", [1] = "settlement", [2] = "ended", [3] = "battle"}
-- END DIAGNOSTIC DUEL
local MODE_LABELS, ENTRY_LABELS = {[2] = "好友 1v1", [8] = "八人吃鸡"}, {[2] = "房间", [3] = "匹配"}
local REFUSAL = {
    [1] = "等待好友进入关卡，两人到齐后再开局。", [2] = "好友 1v1 需要恰好两名玩家，请调整千星房间人数。",
    [3] = "部分玩家仍在加载，可以等待或确认机器人补位。", [4] = "其他玩家仍在对局，暂时无法开始新的联机对局。",
    [5] = "当前人数无法开始这场对局。", [6] = "等待关卡内的发起者开始对局。", [7] = "这次请求已失效，请重新选择。",
    [8] = "开局未完成，已返回大厅，可以重试。", [9] = "对局状态已经变化，请重新选择。",
}
local OUTCOME_TO_CODE = {win = 1, loss = 2, draw = 3}
local CODE_TO_OUTCOME = {[1] = "win", [2] = "loss", [3] = "draw", [4] = "draw"}
local ROOM_PHASES = {[0] = "lobby", [1] = "preparation", [2] = "preparation", [3] = "battle", [4] = "settlement", [5] = "ended", [6] = "settlement"}
local LOBBY_TIMEOUT = 6
local ROUND_RADIX, REROLL_ACTION = 65536, 10
local CANCEL_START, LEAVE_MATCH = 3, 4
local IDLE, STARTING, RUNNING, ENDING = 0, 1, 2, 3
local LOBBY_MAX_ID = 2147483647

local function trace_lobby(request_id, requested)
    return request_id > 0 and (request_id <= 3 or request_id % 16 == 0 or requested ~= 0)
end

local function trace_lobby_filter(trace, id, result, synced)
    if trace then print(string.format("AUTO_PETS_LOBBY CLIENT_RECEIVE_RESULT requestId=%s status=%s synced=%s", tostring(id), result, tostring(synced))) end
end

local function valid_lobby_reply(sel, present, waiting, requested, reason, token, entry, duel, room, latest)
    if (sel ~= 0 and not MODE_NAMES[sel]) or (requested ~= 0 and not MODE_NAMES[requested])
        or present < 1 or waiting < 0 or entry < 0 or entry > 3
        or token < 0 or token > LOBBY_MAX_ID or latest < 0 or latest > LOBBY_MAX_ID then return false end
    if sel ~= 0 then
        if duel ~= 4 or room ~= 4 then return false end
    elseif duel == 6 or room == 6 then
        if duel ~= room then return false end
    else
        local duel_reason = waiting > 2 - present and 2 or (present == 2 and 0 or 1)
        local room_reason = waiting > 8 - present and 5 or (waiting > 0 and 3 or 0)
        if duel ~= duel_reason or room ~= room_reason then return false end
    end
    if requested == 0 then return token > 0 and reason == 0 end
    if reason == 0 then
        if sel ~= requested or (token > 0 and latest ~= token) then return false end
        if sel == 2 then return present == 2 and waiting == 0 end
        return waiting <= 8 - present
    end
    return token > 0 and ((reason == 7 and latest >= token)
        or (latest == token and reason == (requested == 2 and duel or room)))
end

local function valid_lifecycle(sel, requested, reason, token, latest, id, phase, participant)
    if not id or not phase or not participant or id < 0 or participant < 0 or participant > 2
        or phase < IDLE or phase > ENDING or (phase ~= IDLE and id == 0) then return false end
    if (phase == IDLE and sel ~= 0) or (phase ~= IDLE and not MODE_NAMES[sel]) then return false end
    if not MODE_NAMES[requested] and requested ~= 0 and requested ~= CANCEL_START and requested ~= LEAVE_MATCH
        and requested ~= LEAVE_TO_MODE.duel and requested ~= LEAVE_TO_MODE.room then return false end
    if token < 0 or token > LOBBY_MAX_ID or latest < 0 or latest > LOBBY_MAX_ID or reason < 0 or reason > 9 then return false end
    if token == 0 then return requested == sel and MODE_NAMES[sel] ~= nil and reason == 0 end
    if requested == 0 then return reason == 0 or reason == 8 end
    if reason ~= 7 and latest ~= token then return false end
    return reason ~= 0 or not MODE_NAMES[requested] or requested == sel
end

function M.build_wire_codec(source, profile)
    local mode, cat = profile, source
    if source == "release" or source == "turtle" then mode, cat = source, nil end
    if not mode then mode = (type(cat) == "table" and cat.token_by_id ~= nil and cat.perks == nil) and "release" or "turtle" end
    cat = cat or (mode == "release" and release_data_mod or catalog_mod)
    local p2w, w2p, f2w, w2f, k2w, w2k, p, f, k = {}, {}, {}, {}, {}, {}, 0, 0, 0
    for _, def in ipairs(cat.pets or {}) do p = p + 1; p2w[def.id], w2p[p] = p, def.id end
    if mode == "release" and type(cat.token_by_id) == "table" then
        local toks = {}
        for id in pairs(cat.token_by_id) do toks[#toks + 1] = id end
        table.sort(toks)
        for _, id in ipairs(toks) do p = p + 1; p2w[id], w2p[p] = p, id end
    else
        for _, def in ipairs(cat.tokens or {}) do p = p + 1; p2w[def.id], w2p[p] = p, def.id end
    end
    for _, def in ipairs(cat.foods or {}) do f = f + 1; f2w[def.id], w2f[f] = f, def.id end
    for _, def in ipairs(cat.perks or {}) do k = k + 1; k2w[def.id], w2k[k] = k, def.id end
    return {profile = mode, pet_to_wire = p2w, wire_to_pet = w2p, food_to_wire = f2w, wire_to_food = w2f, perk_to_wire = k2w, wire_to_perk = w2k, pet_count = p, food_count = f, perk_count = k, total_count = p + f + k}
end
function M.pack_level_perk(level, perk_id, codec) return math.max(1, math.min(15, level or 1)) + (perk_id and codec and codec.perk_to_wire[perk_id] or 0) * 16 end
function M.unpack_level_perk(packed, codec) local val = packed or 1; local lv, pk = val % 16, val // 16; return lv > 0 and lv or 1, pk > 0 and codec and codec.wire_to_perk[pk] or nil end

function M.encode_formation(team, style, codec)
    local out = style == "room" and {#(team or {})} or {}
    for _, u in ipairs(team or {}) do
        local code = codec.pet_to_wire[u.id]
        if not code then return nil, "unknown_pet_id" end
        out[#out + 1] = code; out[#out + 1] = u.uid or 0; out[#out + 1] = u.attack or 1
        out[#out + 1] = u.health or 1; out[#out + 1] = M.pack_level_perk(u.level or 1, u.perk, codec)
        if style == "room" then out[#out + 1] = u.xp or 0 end
    end
    return out
end

function M.decode_formation(wire, style, codec, max_team)
    if type(wire) ~= "table" then return nil end
    local limit, team = max_team or 5, {}
    local step, start = style == "room" and 6 or 5, style == "room" and 2 or 1
    if style == "room" then
        local cnt = wire[1]
        if math.type(cnt) ~= "integer" or cnt < 0 or cnt > limit or #wire ~= 1 + cnt * 6 then return nil end
    elseif #wire % 5 ~= 0 or #wire > 5 * limit then return nil end
    for at = start, #wire, step do
        local id = codec.wire_to_pet[wire[at]]
        if not id then return nil end
        local lv, perk = M.unpack_level_perk(wire[at + 4], codec)
        local raw_uid = wire[at + 1]
        team[#team + 1] = {id = id, uid = (raw_uid and raw_uid > 0) and raw_uid or nil, attack = wire[at + 2], health = wire[at + 3], level = lv, xp = style == "room" and wire[at + 5] or 0, perk = perk}
    end
    return team
end

function M.decode_shop_wire(raw, codec, rules, catalog)
    if type(raw) ~= "table" then return nil end
    local r = rules or {}
    local p_slots, f_slots, t_size = r.pet_slots or 3, r.food_slots or 2, r.team_size or 5
    local p_cost, f_cost = r.pet_cost or 3, r.food_cost or 3
    local reward_at = 7 + p_slots + f_slots + t_size * 6
    if #raw < reward_at - 1 then return nil end
    local cat = catalog or catalog_mod
    local snap = {round = raw[1], tier = raw[2], gold = raw[3], shop_buff_atk = 0, shop_buff_hp = 0, pet_slots = p_slots, food_slots = f_slots, pets = {}, foods = {}, team = {}, rewards = {}}
    local at = 7
    for i = 1, p_slots do
        local code = raw[at]; at = at + 1
        local id = code ~= 0 and codec.wire_to_pet[math.abs(code)] or nil
        if id then snap.pets[i] = {id = id, cost = p_cost, base_cost = p_cost, frozen = code < 0} end
    end
    for i = 1, f_slots do
        local code = raw[at]; at = at + 1
        local id = code ~= 0 and codec.wire_to_food[math.abs(code)] or nil
        if id then
            local cost = (cat.food_by_id and cat.food_by_id[id] and cat.food_by_id[id].cost) or f_cost
            snap.foods[i] = {id = id, cost = cost, base_cost = cost, frozen = code < 0}
        end
    end
    for i = 1, math.min(raw[6] or 0, t_size) do
        local id = codec.wire_to_pet[raw[at]]
        if id then
            local lv, perk = M.unpack_level_perk(raw[at + 4], codec)
            snap.team[i] = {uid = raw[at + 1], id = id, attack = raw[at + 2], health = raw[at + 3], base_atk = raw[at + 2], base_hp = raw[at + 3], temp_atk = 0, temp_hp = 0, level = lv, xp = raw[at + 5], perk = perk}
        end
        at = at + 6
    end
    for i = reward_at, #raw do
        local id = codec.wire_to_pet[math.abs(raw[i] or 0)]
        if id then snap.rewards[#snap.rewards + 1] = {id = id, cost = p_cost, base_cost = p_cost, frozen = false} end
    end
    return snap
end

function M.encode_shop_action(action, cmd)
    cmd = cmd or {}
    if action == "reroll" then return REROLL_ACTION, 0, 0, 0
    elseif action == "buy" then return 11, cmd.offer or 0, cmd.target or 0, cmd.reward and 1 or 0
    elseif action == "combine" then return 12, cmd.offer or 0, cmd.target or 0, cmd.reward and 1 or 0
    elseif action == "sell" then return 13, 0, cmd.target or 0, 0
    elseif action == "move" then return 14, cmd.from or 0, cmd.to or 0, 0
    elseif action == "merge" then return 15, cmd.from or 0, cmd.to or 0, 0
    elseif action == "feed" then return 16, cmd.offer or 0, cmd.target or 0, 0
    elseif action == "freeze" then
        if cmd.kind ~= "pet" and cmd.kind ~= "food" then return nil, "unsupported_reward_freeze", "升级奖励暂不支持冻结" end
        return 17, cmd.offer or 0, cmd.kind == "food" and 1 or 0, cmd.frozen == nil and 0 or (cmd.frozen and 1 or 2)
    end
    return nil, "invalid_action"
end

local function make_native_transport(script_obj, game_obj)
    local g = game_obj or _G.game
    if not script_obj or not g or type(g.ServerSignal) ~= "function" then return nil end
    return {
        register = function(name, cb) script_obj:RegisterServerSignalHandler(name, cb) end,
        unregister = function(name) script_obj:UnregisterServerSignalHandler(name) end,
        send = function(name, fields)
            local sig = g.ServerSignal(name)
            for _, f in ipairs(fields) do if f[1] == "bool" then sig:AddBool(f[2] == true) else sig:AddInt(f[2] or 0) end end
            sig:SendSignal()
        end,
    }
end

function M.new(opts)
    opts = opts or {}
    local wire_profile = opts.wire_profile or (opts.codec and opts.codec.profile) or "release"
    local is_rel = wire_profile == "release"
    local catalog = opts.catalog or (is_rel and release_data_mod or catalog_mod)
    local resolver = opts.resolver or (is_rel and release_battle_mod.resolve or engine_mod.resolve)
    local codec = opts.codec or M.build_wire_codec(catalog, wire_profile)
    local shop_rules = opts.shop_rules or {pet_slots = 3, food_slots = 2, team_size = 5, pet_cost = 3, food_cost = 3}
    local transport = opts.transport or make_native_transport(opts.script, opts.game)
    local connected, disconnected, reg_sigs, saw_malformed = false, false, {}, false
    local lobby_time, lobby_requests = 0, {}
    local room_wins_by_seat = {}
    local lb = {
        synced = false, mode_id = 0, present = 0, waiting = 0, entry = 0, duel_reason = 0, room_reason = 0,
        last_choice = 0, request_id = 0, last_view = 0, pending = nil, confirm_fill = false,
        lifecycle = false, match_id = 0, phase = IDLE, participant = 0,
        snapshot_age = 0, poll_elapsed = 0, status_text = "正在连接千星关卡", feedback_text = "", last_reason = 0,
    }
    local match, shop_snap, last_replay, last_mismatch, pending_act, last_rej, handlers
    local mismatch_count, act_token, last_rev, last_ver, replays_by_round, snapshots_by_round = 0, 0, 0, 0, {}, {}
    local session_tok, pending_bgm, announced, terminal_mode, retired_match_id
    local ready_receipts = {}
    local maybe_enter
    local function notify(kind, payload) if opts.on_update then opts.on_update(kind, payload) end end
    local function reg_sig(name) if connected and transport and not reg_sigs[name] then reg_sigs[name] = true; transport.register(name, handlers[name]) end end
    local function ensure_mode_sigs(m)
        local signals = MODE_SIGNALS[m]
        if signals then for _, name in ipairs(signals) do reg_sig(name) end end
    end
    local function unreg_all() if transport then for n in pairs(reg_sigs) do transport.unregister(n) end end; reg_sigs = {} end
    local function transmit(name, fields) if not transport then return nil, "no_transport" end transport.send(name, fields); return true end
    local function send_auth(kind, p1, p2, p3, p4, p5, p6, p7)
        if not session_tok then return nil end
        return transmit("AP_AuthAction", {
            {"int", session_tok.a}, {"int", session_tok.b}, {"int", session_tok.epoch}, {"int", kind},
            {"int", p1 or 0}, {"int", p2 or 0}, {"int", p3 or 0}, {"int", p4 or 0},
            {"int", p5 or 0}, {"int", p6 or 0}, {"int", p7 or 0},
        })
    end
    local function send_req(m, act, rnd, seq, tok, from, to, flag)
        if lb.lifecycle then
            if lb.phase ~= RUNNING or lb.participant ~= 1 or MODE_NAMES[lb.mode_id] ~= m then return nil, "wrong_phase" end
            rnd = lb.match_id * ROUND_RADIX + rnd
        end
        -- BEGIN DIAGNOSTIC DUEL
        if m == "duel" then
            if session_tok then return send_auth(2, act, rnd, seq, tok, from, to, flag) end
            return transmit("AP_DuelRequest", {{"int", act}, {"int", rnd}, {"int", seq}, {"int", tok}, {"int", from}, {"int", to}, {"int", flag}})
        end
        -- END DIAGNOSTIC DUEL
        if session_tok then return send_auth(3, act, rnd, seq, from, to, flag, tok) end
        return transmit("AP_RoomRequest", {{"int", act}, {"int", rnd}, {"int", seq}, {"int", from}, {"int", to}, {"int", flag}, {"int", tok}})
    end
    local function sync_now(retransmit)
        local m = MODE_NAMES[lb.mode_id] or (match and match.mode)
        if not m then return nil, "not_in_room" end
        ensure_mode_sigs(m)
        if retransmit and pending_act then
            local p = pending_act
            local receipt = ready_receipts[p.token]
            if receipt then receipt.retransmitted = true end
            return send_req(m, p.action, p.round, p.sequence, p.token, p.from, p.to, p.flag)
        end
        return send_req(m, 0, m == "duel" and (match and match.round or 0) or 0, 0, 0, 0, 0, 0)
    end
    local function send_lobby(requested, fill, on_leave_ack)
        local generation = requested ~= 0 and lb.match_id or 0
        if not connected then return nil, "not_connected" end
        if lb.request_id >= LOBBY_MAX_ID then return nil, "request_exhausted" end
        for id, request in pairs(lobby_requests) do
            if request.expires <= lobby_time then lobby_requests[id] = nil end
        end
        lb.request_id = lb.request_id + 1
        local id = lb.request_id
        lobby_requests[id] = {requested = requested, fill = fill, expires = lobby_time + LOBBY_TIMEOUT}
        local trace = trace_lobby(id, requested)
        if trace then
            print(string.format("AUTO_PETS_LOBBY CLIENT_SEND requestId=%d mode=%d fill=%s matchId=%d", id, requested, tostring(fill), generation))
        end
        if requested ~= 0 then
            lb.pending = {choice = requested, token = id, match_id = generation, elapsed = 0,
                on_leave_ack = on_leave_ack}
            lb.last_reason = 0
            lb.feedback_text = MODE_LABELS[requested] and ("正在发起" .. MODE_LABELS[requested] .. "…")
                or (requested == CANCEL_START and "正在取消开局…" or "正在放弃本局…")
            notify("lobby", lb)
        end
        local invoked, result
        if session_tok then
            invoked, result = pcall(transport.send, "AP_AuthAction", {
                {"int", session_tok.a}, {"int", session_tok.b}, {"int", session_tok.epoch}, {"int", 1},
                {"int", requested}, {"int", fill and 1 or 0}, {"int", id},
                {"int", generation}, {"int", 0}, {"int", 0}, {"int", 0},
            })
        else
            invoked, result = pcall(transport.send, "AP_GameChooseMode",
                {{"int", requested}, {"bool", fill}, {"int", id}, {"int", generation}})
        end
        if invoked and result ~= false then
            if trace then print(string.format("AUTO_PETS_LOBBY CLIENT_SEND_RESULT requestId=%d status=invoked", id)) end
            return true
        end
        lobby_requests[id] = nil
        if trace then print(string.format("AUTO_PETS_LOBBY CLIENT_SEND_RESULT requestId=%d status=failed", id)) end
        if lb.pending and lb.pending.token == id then
            lb.pending, lb.feedback_text = nil, "请求未能发出，可以重试。"
            notify("lobby", lb)
        end
        return nil, "send_failed", lb.feedback_text
    end
    local function query_lobby()
        return send_lobby(0, false)
    end
    local function malformed_lobby(values)
        if saw_malformed then return end
        saw_malformed = true
        local id = type(values) == "table" and math.type(values[6]) == "integer" and values[6] or "unknown"
        trace_lobby_filter(true, id, "malformed", lb.synced)
    end
    local function reset_match()
        match, shop_snap, last_replay, last_mismatch, pending_act, last_rej = nil, nil, nil, nil, nil, nil
        last_rev, last_ver, replays_by_round, snapshots_by_round = 0, 0, {}, {}
        announced, terminal_mode = nil, nil
        ready_receipts = {}
        room_wins_by_seat = {}
    end
    local function accept_round(mode, value, final)
        local wire = type(value) == "number" and math.tointeger(value)
        if not wire or wire < 0 then return nil end
        if not lb.lifecycle then return wire end
        if wire // ROUND_RADIX ~= lb.match_id or retired_match_id == lb.match_id then return nil end
        local live = MODE_NAMES[lb.mode_id] == mode and lb.participant == 1 and lb.phase ~= IDLE
        if not live and not (final and terminal_mode == mode) then return nil end
        return wire % ROUND_RADIX
    end
    maybe_enter = function()
        if not lb.lifecycle or announced or lb.phase ~= RUNNING or lb.participant ~= 1
            or not match or match.seat <= 0 or not match.shop then return end
        announced = true
        if opts.on_mode_started then opts.on_mode_started(match.mode, lb) end
    end
    local function on_lobby(_, values)
        if not connected then return end
        if type(values) ~= "table" then malformed_lobby(values); return end
        for i = 1, 10 do
            if type(values[i]) ~= "number" or not math.tointeger(values[i]) then malformed_lobby(values); return end
        end
        local sel, present, waiting, requested, reason, token, entry, d_reason, r_reason, latest = table.unpack(values, 1, 10)
        local life = values[11] ~= nil
        local generation = life and type(values[11]) == "number" and math.tointeger(values[11])
        local phase = life and type(values[12]) == "number" and math.tointeger(values[12])
        local participant = life and type(values[13]) == "number" and math.tointeger(values[13])
        local trace = trace_lobby(token, requested) or (token == 0 and lb.mode_id == 0 and MODE_LABELS[sel] ~= nil)
        if trace then
            print(string.format("AUTO_PETS_LOBBY CLIENT_RECEIVE requestId=%d mode=%d present=%d waiting=%d requested=%d reason=%d entry=%d duelReason=%d roomReason=%d lastChoice=%d matchId=%d phase=%d",
                token, sel, present, waiting, requested, reason, entry, d_reason, r_reason, latest, generation or 0, phase or 0))
        end
        local valid = life and present > 0 and waiting >= 0 and entry >= 0 and entry <= 3
            and (d_reason == 0 or d_reason == 1 or d_reason == 2 or d_reason == 4 or d_reason == 6)
            and (r_reason == 0 or r_reason == 3 or r_reason == 4 or r_reason == 5 or r_reason == 6)
            and valid_lifecycle(sel, requested, reason, token, latest, generation, phase, participant)
        if not life and not lb.lifecycle and not opts.require_lifecycle then
            valid = (lb.mode_id == 0 or sel == lb.mode_id)
                and valid_lobby_reply(sel, present, waiting, requested, reason, token, entry, d_reason, r_reason, latest)
        end
        if not valid then
            trace_lobby_filter(trace, token, "invalid_state", lb.synced)
            return
        end
        local request = lobby_requests[token]
        local pending = lb.pending
        local matched = pending and token == pending.token
        local leave_ack = matched and (requested == LEAVE_MATCH or requested == LEAVE_TO_MODE.duel
            or requested == LEAVE_TO_MODE.room)
        local fresh = token > lb.last_view
        if token ~= 0 then
            if not request or request.expires <= lobby_time or request.requested ~= requested then
                trace_lobby_filter(trace, token, "no_matching_request", lb.synced)
                return
            end
            if requested == 8 and reason == 0 and waiting > 0 and not request.fill then
                trace_lobby_filter(trace, token, "invalid_state", lb.synced)
                return
            end
            if leave_ack and (not life or (generation ~= pending.match_id and reason ~= 9)) then
                trace_lobby_filter(trace, token, "wrong_leave_generation", lb.synced)
                return
            end
            lobby_requests[token] = nil
        elseif not (lb.synced and MODE_LABELS[sel] and requested == sel and reason == 0) then
            trace_lobby_filter(trace, token, "unsolicited", lb.synced)
            return
        end
        -- Only the matched ACK can resolve a leave. Its snapshot can still be stale.
        local left = leave_ack and reason == 0
        if leave_ack then
            lb.pending, lb.last_reason = nil, reason
            lb.feedback_text = left and "" or (REFUSAL[reason] or REFUSAL[7])
            if left and generation == lb.match_id then
                retired_match_id = generation
                if match then match.phase, match.active = "ended", false end
                reset_match()
            end
            if pending.on_leave_ack then pending.on_leave_ack(left) end
        end
        local progressed, stale_generation = false, false
        if life then
            local before = lb.phase == IDLE and lb.match_id > 0 and 4 or lb.phase
            local after = phase == IDLE and generation > 0 and 4 or phase
            local same = generation == lb.match_id
            stale_generation = generation < lb.match_id
                or (same and (after < before or (after == before and lb.participant == 2 and participant == 1)))
            progressed = not same or after ~= before or participant ~= lb.participant
        end
        local stale_view = token ~= 0 and not fresh and (leave_ack or not progressed)
            and not (not life and matched and MODE_LABELS[sel])
        if stale_generation or stale_view then
            if leave_ack then
                notify("lobby", lb)
            elseif not stale_generation and matched and reason ~= 0 then
                lb.pending, lb.last_reason, lb.feedback_text = nil, reason, REFUSAL[reason] or REFUSAL[7]
                notify("lobby", lb)
            end
            trace_lobby_filter(trace, token, stale_generation and "stale_generation" or "stale_view", lb.synced)
            return
        end
        if token == 0 and life and not progressed then return end
        if fresh then lb.last_view = token end
        lb.request_id = math.max(lb.request_id, latest)
        if lb.confirm_fill and (r_reason ~= 3 or lb.waiting ~= waiting) then lb.confirm_fill = false end
        local prev_phase, prev_participant = lb.phase, lb.participant
        local changed_generation = life and generation ~= lb.match_id
        local failed_start = reason == 8 and (progressed or not lb.synced)
        local changed = not lb.synced or progressed or lb.mode_id ~= sel or lb.present ~= present
            or lb.waiting ~= waiting or lb.entry ~= entry or lb.duel_reason ~= d_reason or lb.room_reason ~= r_reason or matched
        local legacy_entering = not life and lb.mode_id == 0 and MODE_NAMES[sel] ~= nil
        local terminal = life and phase == IDLE and generation == lb.match_id and prev_phase ~= IDLE
            and prev_participant == 1 and match and announced
        local superseded = changed_generation and match and announced
        if terminal or superseded then match.phase, match.active = "ended", false end
        if terminal then
            terminal_mode, pending_act, shop_snap = match.mode, nil, nil
        elseif life and not left and (changed_generation
            or (participant == 2 and prev_participant ~= 2) or (phase == IDLE and progressed)) then
            reset_match()
        end
        lb.synced, lb.snapshot_age, lb.mode_id, lb.present, lb.waiting, lb.entry = true, 0, sel, present, waiting, entry
        lb.duel_reason, lb.room_reason, lb.last_choice = d_reason, r_reason, latest
        if life then
            lb.lifecycle, lb.match_id, lb.phase, lb.participant = true, generation, phase, participant
        end
        if matched or (MODE_NAMES[sel] and lb.pending and MODE_NAMES[lb.pending.choice]) then lb.pending = nil end
        local cnt = string.format("已进入 %d 人", present) .. (waiting > 0 and string.format(" · %d 人加载中", waiting) or "")
        if ENTRY_LABELS[entry] then cnt = ENTRY_LABELS[entry] .. " · " .. cnt end
        lb.status_text = phase == STARTING and "正在开局…"
            or (phase == ENDING and "正在清理对局…")
            or (MODE_LABELS[sel] and ("当前对局 · " .. MODE_LABELS[sel])) or cnt
        if (matched and reason > 0) or failed_start then
            lb.feedback_text, lb.last_reason = REFUSAL[reason] or REFUSAL[7], reason
        elseif matched or progressed or (not life and MODE_NAMES[sel]) then
            lb.feedback_text, lb.last_reason = "", 0
        end
        trace_lobby_filter(trace, token, "accepted", lb.synced)
        if MODE_NAMES[sel] and (not life or participant == 1) then ensure_mode_sigs(MODE_NAMES[sel]) end
        if changed or not life then notify("lobby", lb) end
        if terminal or superseded then notify("match", match) end
        if legacy_entering then
            sync_now(false)
            if opts.on_mode_started then opts.on_mode_started(MODE_NAMES[sel], lb) end
        elseif life and phase == RUNNING and participant == 1
            and (changed_generation or prev_phase ~= RUNNING or prev_participant ~= 1) then
            maybe_enter()
            if not announced then sync_now(false) end
        end
    end
    local function record_mismatch(mode_name, round, reason, outcome, computed, seed)
        mismatch_count = mismatch_count + 1
        last_mismatch = {mode = mode_name, round = round, reason = reason, expected = outcome, computed = computed, seed = seed}
        print(string.format("AUTO_PETS_TURTLE replay_mismatch mode=%s round=%d reason=%s expected=%s computed=%s", mode_name, round, reason, tostring(outcome), tostring(computed)))
        if opts.on_replay_mismatch then opts.on_replay_mismatch(last_mismatch) end
    end
    local function verify_replay(mode_name, round, left, right, outcome, seed, first, second)
        if not match or round < match.round - 1 or replays_by_round[round] then return end
        if mode_name == "room" and match.seat ~= left and match.seat ~= right then return end
        local style = mode_name == "room" and "room" or "duel"
        local lt, rt = M.decode_formation(first, style, codec, shop_rules.team_size), M.decode_formation(second, style, codec, shop_rules.team_size)
        if not lt or not rt then record_mismatch(mode_name, round, "invalid_formation", outcome, nil, seed); return end
        local ok, res = pcall(resolver, lt, rt, seed, catalog)
        local computed = ok and res and (res.status == "strike_limit" and 4 or OUTCOME_TO_CODE[res.outcome]) or nil
        if not ok or computed ~= outcome then record_mismatch(mode_name, round, "outcome_mismatch", outcome, computed, seed); return end
        local rec = {round = round, left = left, right = right, seed = seed, outcome = outcome, outcome_name = res.outcome, events = res.events, verified = true}
        replays_by_round[round], last_replay = rec, rec
        if match.round == round then match.battle = rec end
        if snapshots_by_round[round] then snapshots_by_round[round].battle = rec end
        if opts.on_replay then opts.on_replay(rec) end
        notify("replay", rec)
    end
    local function wrong_pending_ready_seat(mode, seat)
        if not lb.lifecycle or lb.match_id <= 0 or lb.phase ~= RUNNING or lb.participant ~= 1 then return false end
        local receipt = pending_act and ready_receipts[pending_act.token]
        return receipt and receipt.callback and receipt.mode == mode and receipt.match_id == lb.match_id
            and seat ~= receipt.seat
    end

    -- Resolve an exact READY receipt without letting an old packet roll back the view.
    local function accept_ready_receipt(mode, round, seat, revision, ack, sequence, ready, ready_phase)
        local receipt = ready_receipts[ack]
        if not receipt or not receipt.callback or receipt.mode ~= mode or round ~= 1 or seat ~= receipt.seat
            or receipt.match_id ~= lb.match_id or revision <= receipt.revision then return false end
        local callback = receipt.callback
        if ready == true and ready_phase and sequence == receipt.sequence + 1 then
            receipt.callback = nil
            -- An earlier choice at the same sequence may have set READY before this echo.
            return not receipt.ambiguous and callback(true)
        end
        if ready == false and sequence == receipt.sequence then
            receipt.callback = nil
            if not receipt.retransmitted then ready_receipts[ack] = nil end
            return callback(false)
        end
        return false
    end

    -- BEGIN DIAGNOSTIC DUEL
    local function on_duel_snapshot(_, v)
        local players, seat, round, phase_id, is_ready, continued, settlements, version, next_seq, winner, reason, remaining, ack, lives, opp_lives, outcome = table.unpack(v)
        round = accept_round("duel", round, phase_id == 2)
        if not round or wrong_pending_ready_seat("duel", seat) then return end
        local ready_accepted = accept_ready_receipt("duel", round, seat, version, ack, next_seq, is_ready,
            phase_id == 0 or phase_id == 3)
        local acked = pending_act and pending_act.token == ack
        local rejected = acked and round == pending_act.round and next_seq == pending_act.sequence
        if acked then pending_act = nil end
        if match and (round < match.round or version <= last_ver) then
            if rejected then last_rej = {round = round, reason = "action_rejected"}; notify("rejected", last_rej)
            elseif ready_accepted then notify("match", match) end
            return
        end
        if pending_act and (round > pending_act.round or next_seq > pending_act.sequence or phase_id == 2) then pending_act = nil end
        last_rej, last_ver, disconnected = rejected and {round = round, reason = "action_rejected"} or nil, version, false
        local phase, seats = DUEL_PHASES[phase_id] or "preparation", {}
        if seat > 0 then
            local opp = seat == 1 and 2 or 1
            local my_out = outcome == 3 and "draw" or (outcome == seat and "win" or (outcome > 0 and "loss" or nil))
            local opp_out = outcome == 3 and "draw" or (outcome == opp and "win" or (outcome > 0 and "loss" or nil))
            seats[seat] = {seat = seat, kind = "human", lives = lives, wins = 0, active = lives > 0 and phase ~= "ended", ready = is_ready, opponent = opp, outcome = my_out, place = phase == "ended" and (winner == seat and 1 or 2) or nil}
            seats[opp] = {seat = opp, kind = "human", lives = opp_lives, wins = 0, active = opp_lives > 0 and phase ~= "ended", ready = false, opponent = seat, outcome = opp_out, place = phase == "ended" and (winner == opp and 1 or 2) or nil}
        end
        match = {
            authority = "server", mode = "duel", match_id = lb.match_id, capacity = 2, players = players, seat = seat, round = round, phase = phase,
            phase_id = phase_id, version = version, next_sequence = next_seq, ready = is_ready, continued = continued,
            settlements = settlements, lives = lives, opponent_lives = opp_lives, active = seat > 0 and lives > 0 and phase ~= "ended",
            winner = winner > 0 and winner or nil, place = phase == "ended" and (winner == seat and 1 or 2) or nil, reason = reason,
            remaining = remaining, seats = seats, shop = shop_snap and shop_snap.round == round and shop_snap or nil, battle = replays_by_round[round],
        }
        maybe_enter()
        notify("match", match)
    end
    local function on_duel_market(_, v)
        local m_round, version, raw = table.unpack(v)
        m_round = accept_round("duel", m_round)
        if not m_round then return end
        if (match and m_round < match.round) or (shop_snap and shop_snap.version and version <= shop_snap.version) then return end
        local decoded = M.decode_shop_wire(raw, codec, shop_rules, catalog)
        if not decoded then return end
        decoded.round, decoded.version, shop_snap = m_round, version, decoded
        if match and match.round == m_round then match.shop = decoded end
        maybe_enter()
        notify("shop", decoded)
    end
    -- END DIAGNOSTIC DUEL
    local function assign_room_offer_identity(decoded, previous, revision, rerolled)
        for _, shelf in ipairs({"pets", "foods"}) do
            for index, offer in pairs(decoded[shelf]) do
                local old = previous and previous[shelf][index]
                if old and old.id == offer.id and (not rerolled or (old.frozen and offer.frozen)) then
                    offer.offer_uid = old.offer_uid
                else
                    offer.offer_uid = revision
                end
            end
        end
    end
    local function on_room_view(_, v)
        local revision, phase_id, round, seat, next_seq, humans, winner, is_ready, lives, places, opponents, results, raw, ack, remaining = table.unpack(v)
        round = accept_round("room", round, phase_id == 5)
        if not round or wrong_pending_ready_seat("room", seat) then return end
        local ready_accepted = accept_ready_receipt("room", round, seat, revision, ack, next_seq, is_ready, phase_id == 2)
        if match and round < match.round then
            if ready_accepted then notify("match", match) end
            return
        end
        local acked = pending_act and round == pending_act.round and ack == pending_act.token
        if revision <= last_rev then
            if acked then pending_act = nil end
            if acked or ready_accepted then notify("match", match) end
            return
        end
        -- The private sequence can confirm this submitted command before its ACK arrives.
        local rerolled = pending_act and pending_act.action == REROLL_ACTION
            and match and seat == match.seat and round == pending_act.round and next_seq > pending_act.sequence
        local rejected = acked and next_seq == pending_act.sequence and match and match.phase_id == phase_id
        if acked or (pending_act and (next_seq > pending_act.sequence or (match and (round ~= match.round or phase_id ~= match.phase_id)))) then pending_act = nil end
        last_rej, last_rev, disconnected = rejected and {round = round, reason = "action_rejected"} or nil, revision, false
        local decoded = M.decode_shop_wire(raw, codec, shop_rules, catalog)
        local previous = match and match.seat == seat and shop_snap and shop_snap.round == round and shop_snap or nil
        -- Prior stock may carry wins, but only current stock can populate this round's market.
        if decoded and decoded.round == round then
            assign_room_offer_identity(decoded, previous, revision, rerolled or (previous and previous.reroll_pending))
            shop_snap = decoded
        else
            shop_snap = previous
            if rerolled and previous then previous.reroll_pending = true end
        end
        local own_wins, own_wins_unknown
        if seat >= 1 and seat <= 8 then
            -- nil is unknown, false is confirmed legacy, a number is authoritative.
            local cached = room_wins_by_seat[seat]
            if decoded then
                local stock_round = type(raw[1]) == "number" and math.tointeger(raw[1])
                -- Opening and forced ranking can send the prior stock. Eliminated seats keep their last stock.
                local prior_stock = (lives and lives[seat] == 0)
                    or (stock_round == round - 1 and (phase_id == 1 or phase_id == 5 or phase_id == 6))
                if stock_round and stock_round >= 1
                    and (stock_round == round or (stock_round < round and prior_stock)) then
                    local encoded = type(raw[5]) == "number" and math.tointeger(raw[5])
                    if encoded == 0 and cached == nil then
                        cached = false
                    elseif encoded and encoded >= 1 and encoded <= stock_round + 1 then
                        cached = math.max(cached or 0, encoded - 1)
                    end
                end
            end
            room_wins_by_seat[seat] = cached
            own_wins = cached or nil
            own_wins_unknown = cached == nil or nil
        end
        local seats, count = {}, phase_id >= 1 and 8 or humans
        for i = 1, count do
            local lf, pl, opp, rc = lives and lives[i] or 0, places and places[i] or 0, opponents and opponents[i] or 0, results and results[i] or 0
            local out = CODE_TO_OUTCOME[rc] or ((phase_id == 3 or phase_id == 4) and lf > 0 and opp == 0 and "bye" or nil)
            seats[i] = {seat = i, kind = i <= humans and "human" or "bot", lives = lf, wins = 0, place = pl > 0 and pl or nil, active = lf > 0 and phase_id ~= 5, ready = i == seat and is_ready == true, opponent = opp > 0 and opp or nil, outcome = out}
        end
        local my_life, my_place = seat > 0 and lives and lives[seat] or 0, seat > 0 and places and places[seat] or 0
        match = {
            authority = "server", mode = "room", match_id = lb.match_id, capacity = 8, seat = seat, round = round, phase = ROOM_PHASES[phase_id] or "preparation",
            phase_id = phase_id, revision = revision, next_sequence = next_seq, human_count = humans, bot_count = phase_id >= 1 and (8 - humans) or 0,
            ready = is_ready == true, lives = my_life, place = my_place > 0 and my_place or nil, active = seat > 0 and my_life > 0 and phase_id ~= 5,
            winner = winner > 0 and winner or nil, remaining = remaining, seats = seats,
            own_wins = own_wins, own_wins_unknown = own_wins_unknown,
            shop = shop_snap, battle = replays_by_round[round],
        }
        snapshots_by_round[round] = match
        maybe_enter()
        notify("match", match)
    end
    local function on_session_token(_, v)
        if not connected or type(v) ~= "table" then return end
        local a, b, ep = math.tointeger(v[1]), math.tointeger(v[2]), math.tointeger(v[3])
        if not a or not b or not ep or a <= 0 or b <= 0 or ep <= 0 then return end
        local changed = not session_tok or session_tok.a ~= a or session_tok.b ~= b or session_tok.epoch ~= ep
        session_tok = {a = a, b = b, epoch = ep}
        if changed then
            print(string.format("AUTO_PETS_AUTH CLIENT_TOKEN_READY epoch=%d", ep))
            if lb.mode_id == 0 and not lb.synced then query_lobby() elseif lb.mode_id ~= 0 then sync_now(false) end
            if pending_bgm ~= nil then
                local enabled = pending_bgm
                pending_bgm = nil
                send_auth(4, enabled and 1 or 0)
            end
        end
    end
    handlers = {
        AP_SessionToken = on_session_token,
        AP_GameLobby = on_lobby,
        -- BEGIN DIAGNOSTIC DUEL
        AP_DuelSnapshot = on_duel_snapshot, AP_DuelMarket = on_duel_market,
        AP_DuelReplay = function(_, v)
            local r, s, o, a, b = table.unpack(v)
            r = accept_round("duel", r, true)
            if r then verify_replay("duel", r, 1, 2, o, s, a, b) end
        end,
        -- END DIAGNOSTIC DUEL
        AP_RoomView = on_room_view, AP_RoomBattle = function() end,
        AP_RoomReplay = function(_, v)
            local r, l, rt, o, s, a, b = table.unpack(v)
            r = accept_round("room", r, true)
            if r then verify_replay("room", r, l, rt, o, s, a, b) end
        end,
    }
    local function send_mutating(action, from, to, flag, ready_request)
        if not match or match.seat <= 0 then return nil, "not_in_room" end
        if disconnected then return nil, "disconnected" elseif pending_act then return nil, "action_in_progress" elseif match.next_sequence == 0 then return nil, "wrong_phase" end
        act_token = act_token % 2147483646 + 1
        pending_act = {action = action, round = match.round, sequence = match.next_sequence, token = act_token, from = from or 0, to = to or 0, flag = flag or 0, age = 0, retried = false}
        local token = act_token
        if ready_request then
            local scope, sequence = ready_request.scope, pending_act.sequence
            local ambiguous = false
            for _, earlier in pairs(ready_receipts) do
                if earlier.match_id == scope.match_id and earlier.seat == scope.seat and earlier.sequence == sequence
                    and earlier.choice ~= ready_request.choice then
                    ambiguous = true
                    break
                end
            end
            ready_receipts[token] = {mode = match.mode, match_id = scope.match_id, seat = scope.seat,
                sequence = sequence, revision = match.mode == "room" and last_rev or last_ver,
                choice = ready_request.choice, callback = ready_request.on_result, ambiguous = ambiguous}
        end
        local ok, err = send_req(match.mode, action, pending_act.round, pending_act.sequence, token, pending_act.from, pending_act.to, pending_act.flag)
        if not ok then pending_act, ready_receipts[token] = nil, nil; return nil, err end
        return true, token
    end
    local api = {}
    local function bind_active()
        if not transport then return nil, "no_transport" end
        if not connected then
            connected = true; reg_sig("AP_SessionToken"); reg_sig("AP_GameLobby")
            local m = MODE_NAMES[lb.mode_id] or (match and match.mode); if m then ensure_mode_sigs(m) end
        end
        if lb.mode_id == 0 or lb.lifecycle then query_lobby() end
        if lb.mode_id ~= 0 then sync_now(false) end
        return true
    end
    function api.connect() if connected then return true end return bind_active() end
    api.attach = bind_active
    function api.detach()
        unreg_all()
        connected, lb.pending, pending_act = false, nil, nil
        -- An active Room waits for a fresh view after the handlers are rebound.
        if match and match.mode == "room" and match.active then disconnected = true end
        -- Reattaching to the same generation must still reject older or duplicate views.
        if not lb.lifecycle then last_rev, last_ver = 0, 0 end
        lobby_requests = {}
        if lb.mode_id == 0 then
            lb.synced, lb.confirm_fill, lb.snapshot_age, lb.poll_elapsed = false, false, 0, 0
        end
    end
    api.destroy = api.detach
    function api.set_bgm(enabled, explicit)
        if not connected then return nil, "not_connected" end
        if session_tok then return send_auth(4, enabled == true and 1 or 0) end
        if explicit ~= false then pending_bgm = enabled == true end
        return transmit("AP_AudioBgm", {{"bool", enabled == true}})
    end
    function api.request_exit_stage()
        if not connected then return false, "offline" end
        local ok, err
        if session_tok then ok, err = send_auth(5) else ok, err = transmit("AP_StageExit", {}) end
        if not ok then return false, err end
        print("AUTO_PETS_LOBBY exit_stage_requested"); return true
    end
    function api.set_feedback(message)
        lb.feedback_text = message or ""
        notify("lobby", lb)
    end
    function api.check_mode(mode_in, req_opts)
        local choice = MODE_IDS[mode_in]
        if not choice then return nil, "invalid_mode" end
        if lb.pending or lb.phase == ENDING then return nil, "action_in_progress", "正在处理对局请求，请稍候。" end
        if not lb.synced then
            lb.poll_elapsed = 0
            api.set_feedback("正在连接千星关卡，已重试同步，请稍候…")
            query_lobby()
            return nil, "lobby_unsynced", lb.feedback_text
        end
        local reason = choice == 2 and lb.duel_reason or lb.room_reason
        local want_fill, explicit_fill = choice == 8 and reason == 3, req_opts and req_opts.fill == true
        if want_fill and not explicit_fill and not lb.confirm_fill then
            lb.confirm_fill = true
            api.set_feedback("部分玩家仍在加载，再点一次确认由机器人补位开局。")
            return false, "confirm_bot_fill", lb.feedback_text
        end
        if reason ~= 0 and not want_fill then
            api.set_feedback(REFUSAL[reason] or REFUSAL[5])
            return nil, "lobby_rejected", lb.feedback_text
        end
        return true, want_fill
    end
    function api.request_mode(mode_in, req_opts)
        local ok, fill, message = api.check_mode(mode_in, req_opts)
        if not ok then return ok, fill, message end
        if lb.lifecycle and lb.phase ~= IDLE then
            api.set_feedback("请先结束当前对局，再开始新的一局。")
            return nil, "match_active", lb.feedback_text
        end
        lb.confirm_fill = false
        return send_lobby(MODE_IDS[mode_in], fill)
    end
    function api.leave_match(target, fill, on_ack)
        if lb.pending or lb.phase ~= RUNNING or lb.participant ~= 1 then return nil, "wrong_phase" end
        return send_lobby(LEAVE_TO_MODE[target] or LEAVE_MATCH, fill == true, on_ack)
    end
    function api.send_shop_action(action, cmd)
        if not match or match.phase ~= "preparation" or match.ready or not match.active then return nil, "wrong_phase" end
        local code, from, to, flag = M.encode_shop_action(action, cmd); if not code then return nil, from, to end
        return send_mutating(code, from, to, flag)
    end
    function api.send_ready(ready_request)
        if not match or match.phase ~= "preparation" or match.ready or not match.active then return nil, "wrong_phase" end
        if ready_request then
            local scope = ready_request.scope
            if match.round ~= 1 or not scope or match.match_id ~= scope.match_id or match.seat ~= scope.seat then
                return nil, "wrong_phase"
            end
        end
        if not shop_snap or #(shop_snap.team or {}) == 0 then return nil, "empty_team" end
        return send_mutating(1, 0, 0, 0, ready_request)
    end
    function api.send_advance()
        if not match then return nil, "not_in_room" end
        if match.mode == "duel" and match.phase == "settlement" and not match.continued then return send_mutating(2, 0, 0, 0) end
        if match.mode == "room" and match.active and not match.ready
            and (match.phase == "settlement" or (match.phase == "preparation" and match.human_count == 1)) then
            return send_mutating(2, 0, 0, 0)
        end
        return sync_now(false)
    end
    function api.send_forfeit()
        if lb.lifecycle then return api.leave_match() end
        if not match or not match.active then return nil, "wrong_phase" end
        return send_mutating(match.mode == "duel" and 6 or 3, 0, 0, 0)
    end
    function api.update(dt, poll_live)
        local delta = math.max(0, tonumber(dt) or 0)
        lobby_time = lobby_time + delta
        local monitor = lb.lifecycle and (lb.phase ~= RUNNING or not announced or lb.pending or poll_live ~= false)
        if connected and (lb.mode_id == 0 or monitor) then
            lb.poll_elapsed, lb.snapshot_age = lb.poll_elapsed + delta, lb.snapshot_age + delta
            if lb.pending then
                lb.pending.elapsed = lb.pending.elapsed + delta
                if lb.pending.elapsed >= LOBBY_TIMEOUT then lb.pending, lb.poll_elapsed, lb.feedback_text = nil, 0, "尚未收到关卡回应，可以重试。"; print("AUTO_PETS_LOBBY mode_timeout"); query_lobby(); notify("lobby", lb) end
            end
            if lb.snapshot_age >= LOBBY_TIMEOUT then
                local msg = "正在连接千星关卡（自动重试中）"
                if lb.synced or lb.status_text ~= msg then lb.synced, lb.confirm_fill, lb.status_text = false, false, msg; notify("lobby", lb) end
            end
            local interval = lb.phase == RUNNING and 3 or (lb.synced and 2 or 1)
            if lb.lifecycle and session_tok and lb.present > 1 then interval = interval + (session_tok.a % 7) * 0.29 end
            if lb.poll_elapsed >= interval then lb.poll_elapsed = 0; query_lobby() end
        end
        if pending_act and connected then
            pending_act.age = pending_act.age + delta
            if pending_act.age >= 5.5 then pending_act = nil; print("AUTO_PETS_LOBBY action_timeout"); sync_now(false); notify("action_timeout", "操作超时，已恢复输入，请重试")
            elseif pending_act.age >= 2.5 and not pending_act.retried then pending_act.retried = true; print("AUTO_PETS_LOBBY action_retry"); sync_now(true) end
        end
        if match and match.remaining and match.remaining > 0 and (match.phase == "preparation" or match.phase == "settlement") then match.remaining = math.max(0, match.remaining - delta) end
    end
    function api.lobby_state()
        return {
            authority = "server", connected = connected, synced = lb.synced, mode = MODE_NAMES[lb.mode_id], mode_id = lb.mode_id,
            present = lb.present, waiting = lb.waiting, entry = lb.entry, duel_reason = lb.duel_reason, room_reason = lb.room_reason,
            can_start_duel = lb.synced and lb.mode_id == 0 and lb.duel_reason == 0,
            can_start_room = lb.synced and lb.mode_id == 0 and (lb.room_reason == 0 or lb.room_reason == 3),
            needs_fill_confirm = lb.synced and lb.room_reason == 3,
            match_id = lb.match_id, phase = lb.phase, participant = lb.participant, lifecycle = lb.lifecycle,
            starting = lb.phase == STARTING, ending = lb.phase == ENDING,
            can_resume = lb.lifecycle and lb.phase == RUNNING and lb.participant == 1 and announced == true
                and match and (match.active == true or (match.mode == "room" and match.phase ~= "ended")) or false,
            start_pending = lb.pending ~= nil and MODE_NAMES[lb.pending.choice] ~= nil,
            confirm_fill = lb.confirm_fill, pending = lb.pending ~= nil, status_text = lb.status_text, feedback_text = lb.feedback_text, last_reason = lb.last_reason,
        }
    end
    api.is_connected, api.authority, api.codec, api.query_lobby = function() return connected end, function() return "server" end, function() return codec end, query_lobby
    api.wire_profile = function() return wire_profile end
    api.mode = function()
        if lb.lifecycle and (lb.phase ~= RUNNING or lb.participant ~= 1) then return nil end
        return MODE_NAMES[lb.mode_id] or (match and match.mode)
    end
    function api.cancel_pending()
        if not lb.lifecycle then
            lb.pending, lb.feedback_text = nil, "已停止等待。"; notify("lobby", lb); return true
        end
        if lb.phase == STARTING and lb.participant == 1 and not lb.pending then return send_lobby(CANCEL_START, false) end
        api.set_feedback("正在确认开局状态，请稍候。")
        return query_lobby()
    end
    api.confirm_bot_fill, api.sync = function() return api.request_mode("room", {fill = true}) end, function(r) return sync_now(r == true) end
    api.mark_disconnected, api.reconnect = function() disconnected, pending_act = true, nil; notify("disconnected", true); return true end,
        function() if lb.lifecycle then query_lobby() end; return sync_now(false) end
    api.match_state, api.room_snapshot, api.shop_snapshot = function() return match end, function() return match end, function() return match and match.shop or shop_snap end
    api.round_snapshot = function(r) return (r and snapshots_by_round[r]) or match end
    api.replay_for_round = function(r) return r and replays_by_round[r] or nil end
    api.last_replay, api.last_replay_mismatch, api.replay_mismatch_count = function() return last_replay end, function() return last_mismatch end, function() return mismatch_count end
    api.pending_action, api.last_rejection, api.is_disconnected = function() return pending_act end, function() return last_rej end, function() return disconnected end
    return api
end
return M
