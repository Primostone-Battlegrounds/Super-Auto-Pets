-- Native Miliastra online signal bridge for Turtle Pack v4 Friend 1v1 Duel.
-- Pure Lua 5.3/5.4, dot-call facade (0 cross-script warnings).
-- Only bundled when compile-time switch friendDuel = true.
-- Public 8-player online matchmaking is permanently removed; arena and solo_room run 100% locally.
local catalog_mod, engine_mod = require("autopets.turtle.catalog"), require("autopets.turtle.engine")
local release_data_mod, release_battle_mod = require("autopets.release_data"), require("autopets.battle")
local board = require("autopets.turtle.board")
local team_size = require("autopets.turtle.constants").TEAM_SIZE

local M = {}
local MODE_SIGNALS = {friend_duel = {"AP_DuelSnapshot", "AP_DuelMarket", "AP_DuelReplay"}}
local MODE_IDS, MODE_NAMES = {friend_duel = 2, [2] = 2}, {[2] = "friend_duel"}
local LEAVE_TO_MODE = {friend_duel = 5}
local DUEL_PHASES = {[0] = "preparation", [1] = "settlement", [2] = "ended", [3] = "battle"}
local MODE_LABELS, ENTRY_LABELS = {[2] = "好友 1v1"}, {[2] = "房间", [3] = "匹配"}
local REFUSAL = {
    [1] = "等待好友进入关卡，两人到齐后再开局。",
    [2] = "好友 1v1 需要恰好两名玩家，请调整千星房间人数。",
    [3] = "等待好友加载完成。",
    [4] = "当前已有进行中的联机对局。",
    [5] = "当前模式或人数不可用。",
    [6] = "等待双方确认准备。",
    [7] = "这次请求已失效，请重新选择。",
    [8] = "开局未完成，已返回大厅，可以重试。",
    [9] = "对局状态已经变化，请重新选择。",
    [10] = "已准备，等待好友确认 1v1 准备。",
}
local OUTCOME_TO_CODE = {win = 1, loss = 2, draw = 3}
local LOBBY_TIMEOUT = 6
local LOBBY_RETRY_FEEDBACK = "正在连接千星关卡，已重试同步，请稍候…"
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

local function valid_lobby_reply(sel, present, waiting, requested, reason, token, entry, duel, _room, latest)
    if (sel ~= 0 and not MODE_NAMES[sel]) or (requested ~= 0 and not MODE_NAMES[requested])
        or present < 1 or waiting < 0 or entry < 0 or entry > 3
        or token < 0 or token > LOBBY_MAX_ID or latest < 0 or latest > LOBBY_MAX_ID then return false end
    if sel ~= 0 then
        if duel ~= 4 then return false end
    elseif duel ~= 6 then
        local duel_reason = waiting > 2 - present and 2 or ((present == 2 and waiting == 0) and 0 or 1)
        if duel ~= duel_reason then return false end
    end
    if requested == 0 then return token > 0 and reason == 0 end
    if reason == 0 then
        if sel ~= requested or (token > 0 and latest ~= token) then return false end
        return sel == 2 and present == 2 and waiting == 0
    end
    return token > 0 and ((reason == 7 and latest >= token)
        or (latest == token and (reason == duel or reason == 10)))
end

local function valid_lifecycle(sel, requested, reason, token, latest, id, phase, participant)
    if not id or not phase or not participant or id < 0 or participant < 0 or participant > 2
        or phase < IDLE or phase > ENDING or (phase ~= IDLE and id == 0) then return false end
    if (phase == IDLE and sel ~= 0) or (phase ~= IDLE and not MODE_NAMES[sel]) then return false end
    if not MODE_NAMES[requested] and requested ~= 0 and requested ~= CANCEL_START
        and requested ~= LEAVE_MATCH and requested ~= LEAVE_TO_MODE.friend_duel then return false end
    if token < 0 or token > LOBBY_MAX_ID or latest < 0 or latest > LOBBY_MAX_ID or reason < 0 or reason > 10 then return false end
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

-- Dense legacy formations keep their existing wire bytes. An all-zero row
-- denotes an empty physical slot before the final occupied slot.
function M.encode_formation(team, style, codec)
    team = team or {}
    for key in pairs(team) do
        if not board.valid_slot(key) then return nil, "invalid_formation_slot" end
    end
    local slots, last = {}, 0
    for i = 1, team_size do
        local unit = team[i]
        if unit then
            local slot = unit.slot or i
            if not board.valid_slot(slot) or slots[slot] then return nil, "invalid_formation_slot" end
            slots[slot] = unit
            last = math.max(last, slot)
        end
    end
    local is_room = style == "room"
    local out = is_room and {last} or {}
    for slot = 1, last do
        local unit = slots[slot]
        if unit then
            local code = codec.pet_to_wire[unit.id]
            if not code then return nil, "unknown_pet_id" end
            out[#out + 1] = code
            out[#out + 1] = unit.uid or 0
            out[#out + 1] = unit.attack or 1
            out[#out + 1] = unit.health or 1
            out[#out + 1] = M.pack_level_perk(unit.level or 1, unit.perk, codec)
            if is_room then out[#out + 1] = unit.xp or 0 end
        else
            for _ = 1, is_room and 6 or 5 do out[#out + 1] = 0 end
        end
    end
    return out
end

function M.decode_formation(wire, style, codec, max_team)
    if type(wire) ~= "table" then return nil end
    local limit, team = max_team or team_size, {}
    local is_room = style == "room"
    local step, start = is_room and 6 or 5, is_room and 2 or 1
    if is_room then
        local rows = wire[1]
        if math.type(rows) ~= "integer" or rows < 0 or rows > limit or #wire ~= 1 + rows * step then return nil end
    elseif #wire % step ~= 0 or #wire > step * limit then return nil end
    for at = start, #wire, step do
        local code = wire[at]
        if code == 0 then
            for i = at + 1, at + step - 1 do if wire[i] ~= 0 then return nil end end
        else
            local id = codec.wire_to_pet[code]
            if not id then return nil end
            local slot = 1 + (at - start) // step
            local lv, perk = M.unpack_level_perk(wire[at + 4], codec)
            local raw_uid = wire[at + 1]
            team[slot] = {id = id, uid = (raw_uid and raw_uid > 0) and raw_uid or nil,
                slot = slot, attack = wire[at + 2], health = wire[at + 3], level = lv,
                xp = is_room and wire[at + 5] or 0, perk = perk}
        end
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
    local cat = catalog or (codec and codec.profile == "release" and release_data_mod or catalog_mod)
    local snap = {round = raw[1], tier = raw[2], gold = raw[3], shop_buff_atk = 0, shop_buff_hp = 0, pet_slots = p_slots, food_slots = f_slots, pets = {}, foods = {}, team = {}, rewards = {}}
    local at = 7
    for i = 1, p_slots do
        local c = raw[at]; at = at + 1
        if c and c ~= 0 then
            local id = codec.wire_to_pet[math.abs(c)]; if not id then return nil, "unknown_pet_code" end
            snap.pets[i] = {id = id, cost = p_cost, base_cost = p_cost, frozen = c < 0}
        end
    end
    for i = 1, f_slots do
        local c = raw[at]; at = at + 1
        if c and c ~= 0 then
            local id = codec.wire_to_food[math.abs(c)]; if not id then return nil, "unknown_food_code" end
            local cost = (cat.food_by_id and cat.food_by_id[id] and cat.food_by_id[id].cost) or f_cost
            snap.foods[i] = {id = id, cost = cost, base_cost = cost, frozen = c < 0}
        end
    end
    for i = 1, math.min(raw[6] or 0, t_size) do
        local c = raw[at]; local id = c and c > 0 and codec.wire_to_pet[c] or nil
        if not id then return nil, "unknown_team_pet_code" end
        local lv, perk = M.unpack_level_perk(raw[at + 4], codec)
        snap.team[i] = {uid = raw[at + 1], id = id, attack = raw[at + 2], health = raw[at + 3], base_atk = raw[at + 2], base_hp = raw[at + 3], temp_atk = 0, temp_hp = 0, level = lv, xp = raw[at + 5], perk = perk}
        at = at + 6
    end
    for i = reward_at, #raw do
        local c = raw[i]
        if c and c ~= 0 then
            local id = codec.wire_to_pet[math.abs(c)]; if not id then return nil, "unknown_reward_pet_code" end
            snap.rewards[#snap.rewards + 1] = {id = id, cost = p_cost, base_cost = p_cost, frozen = false}
        end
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
    local lb = {
        synced = false, mode_id = 0, present = 0, waiting = 0, entry = 0, duel_reason = 0, room_reason = 4,
        last_choice = 0, request_id = 0, last_view = 0, pending = nil, friend_ready = false,
        lifecycle = false, match_id = 0, phase = IDLE, participant = 0,
        snapshot_age = 0, poll_elapsed = 0, status_text = "正在连接千星关卡", feedback_text = "", last_reason = 0,
    }
    local match, shop_snap, last_replay, last_mismatch, pending_act, last_rej, handlers
    local mismatch_count, act_token, last_ver, replays_by_round, snapshots_by_round = 0, 0, 0, {}, {}
    local stock_recovery
    local session_tok, pending_bgm, announced, terminal_mode, retired_match_id, ci, is_starter
    local ready_receipts = {}
    local maybe_enter
    local function ci_hit(g) return ci ~= nil and g ~= nil and g > 0 and (ci.id and g == ci.id or (ci.after and g > ci.after) or false) end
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
        if m ~= "friend_duel" then return nil, "invalid_mode" end
        if lb.lifecycle then
            if lb.phase ~= RUNNING or lb.participant ~= 1 or MODE_NAMES[lb.mode_id] ~= m then return nil, "wrong_phase" end
            rnd = lb.match_id * ROUND_RADIX + rnd
        end
        if session_tok then return send_auth(2, act, rnd, seq, tok, from, to, flag) end
        return transmit("AP_DuelRequest", {{"int", act}, {"int", rnd}, {"int", seq}, {"int", tok}, {"int", from}, {"int", to}, {"int", flag}})
    end
    local function next_action_token()
        act_token = act_token % 2147483646 + 1
        return act_token
    end
    local function begin_stock_recovery()
        if match and match.mode == "friend_duel" and match.active then
            stock_recovery = {token = next_action_token(), seat = match.seat, retry_at = lobby_time}
        end
    end
    local function confirm_stock_recovery()
        local version = stock_recovery and stock_recovery.version
        if not version or not match or match.seat ~= stock_recovery.seat or not match.shop
            or match.shop.version < math.max(version, match.stock_required_version or 0) then return false end
        stock_recovery = nil
        return true
    end
    local function sync_now(retransmit)
        local m = MODE_NAMES[lb.mode_id] or (match and match.mode)
        if m ~= "friend_duel" then return nil, "not_in_room" end
        ensure_mode_sigs(m)
        if retransmit and pending_act then
            local p = pending_act
            local receipt = ready_receipts[p.token]
            if receipt then receipt.retransmitted = true end
            return send_req(m, p.action, p.round, p.sequence, p.token, p.from, p.to, p.flag)
        end
        local token = stock_recovery and stock_recovery.token or 0
        if stock_recovery then stock_recovery.retry_at = lobby_time + 2.5 end
        return send_req(m, 0, match and match.round or 0, 0, token, 0, 0, 0)
    end
    local function send_lobby(requested, fill, on_leave_ack, from_cancel)
        local generation = requested ~= 0 and lb.match_id or 0
        if not connected then return nil, "not_connected" end
        if lb.request_id >= LOBBY_MAX_ID then return nil, "request_exhausted" end
        for id, request in pairs(lobby_requests) do
            if request.expires <= lobby_time then lobby_requests[id] = nil end
        end
        lb.request_id = lb.request_id + 1
        local id = lb.request_id
        lobby_requests[id] = {requested = requested, fill = fill == true, expires = lobby_time + LOBBY_TIMEOUT}
        local trace = trace_lobby(id, requested)
        if trace then
            print(string.format("AUTO_PETS_LOBBY CLIENT_SEND requestId=%d mode=%d fill=%s matchId=%d", id, requested, tostring(fill == true), generation))
        end
        if requested ~= 0 then
            lb.pending = {choice = requested, token = id, match_id = generation, elapsed = 0,
                on_leave_ack = on_leave_ack, from_cancel = from_cancel == true}
            lb.last_reason = 0
            lb.feedback_text = MODE_LABELS[requested] and ("正在发起" .. MODE_LABELS[requested] .. "…")
                or ((requested == CANCEL_START or from_cancel) and (lb.phase == IDLE and "正在取消准备…" or "正在取消开局…") or "正在放弃本局…")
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
                {{"int", requested}, {"bool", fill == true}, {"int", id}, {"int", generation}})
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
    local function resolve_ci()
        if not ci or not lb.lifecycle then return end
        if lb.phase == IDLE then
            if lb.friend_ready and not lb.pending then
                lb.friend_ready = false
                send_lobby(CANCEL_START, false, nil, true)
                return
            end
            if not lb.pending then ci = nil; notify("lobby", lb) end
            return
        end
        if not ci_hit(lb.match_id) then return end
        if lb.phase == ENDING or lb.participant == 2 then
            ci = nil; notify("lobby", lb); return
        end
        if lb.participant == 1 then
            ci.id = lb.match_id
            if not lb.pending then
                if lb.phase == STARTING then send_lobby(CANCEL_START, false)
                elseif lb.phase == RUNNING then send_lobby(LEAVE_MATCH, false, nil, true) end
            end
        end
    end
    local function malformed_lobby(values)
        if saw_malformed then return end
        saw_malformed = true
        local id = type(values) == "table" and math.type(values[6]) == "integer" and values[6] or "unknown"
        trace_lobby_filter(true, id, "malformed", lb.synced)
    end
    local function reset_match()
        match, shop_snap, last_replay, last_mismatch, pending_act, last_rej = nil, nil, nil, nil, nil, nil
        last_ver, replays_by_round, snapshots_by_round, stock_recovery = 0, {}, {}, nil
        announced, terminal_mode = nil, nil
        ready_receipts = {}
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
            or ci_hit(lb.match_id) or not match or match.seat <= 0 or not match.shop then return end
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
        local leave_ack = matched and (requested == LEAVE_MATCH or requested == LEAVE_TO_MODE.friend_duel)
        local fresh = token > lb.last_view
        if token ~= 0 then
            if not request or request.expires <= lobby_time or request.requested ~= requested then
                trace_lobby_filter(trace, token, "no_matching_request", lb.synced)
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
        local left = leave_ack and reason == 0
        if leave_ack then
            lb.pending, lb.last_reason = nil, reason
            if ci and (pending.from_cancel or ci_hit(generation)) then ci = nil end
            lb.feedback_text = left and (pending.from_cancel and "已取消开局。" or "") or (REFUSAL[reason] or REFUSAL[7])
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
            elseif matched then
                lb.pending = nil
                if not stale_generation and reason ~= 0 then
                    lb.last_reason, lb.feedback_text = reason, REFUSAL[reason] or REFUSAL[7]
                end
                if requested == CANCEL_START then
                    if not (reason ~= 0 and lb.phase == RUNNING) then ci = nil end
                    if reason ~= 0 and lb.phase == STARTING then is_starter = false end
                elseif ci and MODE_NAMES[requested] and lb.phase == IDLE then
                    ci = nil
                end
                notify("lobby", lb); resolve_ci()
            end
            trace_lobby_filter(trace, token, stale_generation and "stale_generation" or "stale_view", lb.synced)
            return
        end
        if token == 0 and life and not progressed then return end
        if fresh then lb.last_view = token end
        lb.request_id = math.max(lb.request_id, latest)
        local prev_phase, prev_participant = lb.phase, lb.participant
        local changed_generation = life and generation ~= lb.match_id
        local failed_start = reason == 8 and (progressed or not lb.synced)
        local recovered_retry = life and not lb.synced and requested == 0 and reason == 0
            and lb.feedback_text == LOBBY_RETRY_FEEDBACK
        local changed = not lb.synced or progressed or lb.mode_id ~= sel or lb.present ~= present
            or lb.waiting ~= waiting or lb.entry ~= entry or lb.duel_reason ~= d_reason or matched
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
        lb.duel_reason, lb.room_reason, lb.last_choice = d_reason, 4, latest
        if life then
            lb.lifecycle, lb.match_id, lb.phase, lb.participant = true, generation, phase, participant
        end
        if matched and requested == 2 and reason == 10 then
            lb.friend_ready = true
        elseif present ~= 2 or waiting > 0 or (life and phase ~= IDLE) or (matched and requested == CANCEL_START and reason == 0)
            or (matched and requested == 2 and reason == 0) then
            lb.friend_ready = false
        end
        if phase == IDLE then
            is_starter = d_reason ~= 6
        elseif matched and MODE_NAMES[requested] and reason == 0 then
            is_starter = true
        elseif changed_generation and prev_phase ~= IDLE then
            is_starter = nil
        end
        if matched or (lb.pending and ((MODE_NAMES[sel] and MODE_NAMES[lb.pending.choice])
            or (lb.pending.choice == CANCEL_START and (phase == ENDING or phase == IDLE)))) then
            lb.pending = nil
        end
        if life and ci then
            local prev_ci = ci
            if matched and requested == CANCEL_START then
                if reason == 0 or phase ~= RUNNING then ci = nil end
                if reason ~= 0 and phase == STARTING then is_starter = false end
            elseif matched and MODE_NAMES[requested] and reason ~= 0 and reason ~= 10 and phase == IDLE then
                ci = nil
            elseif (phase == IDLE and not lb.pending and not lb.friend_ready)
                or (ci_hit(generation) and (phase == ENDING or participant == 2)) then
                ci = nil
            end
            if prev_ci and not ci then changed = true end
        end
        local cnt = string.format("已进入 %d 人", present) .. (waiting > 0 and string.format("，%d 人加载中", waiting) or "")
        if ENTRY_LABELS[entry] then cnt = ENTRY_LABELS[entry] .. "：" .. cnt end
        lb.status_text = phase == STARTING and "正在开局…"
            or (phase == ENDING and "正在清理对局…")
            or (lb.friend_ready and "已准备，等待好友确认 1v1")
            or (MODE_LABELS[sel] and ("当前对局：" .. MODE_LABELS[sel])) or cnt
        if (matched and reason > 0) or failed_start then
            lb.feedback_text, lb.last_reason = REFUSAL[reason] or REFUSAL[7], reason
        elseif left and pending.from_cancel then
            lb.feedback_text, lb.last_reason = "已取消开局。", 0
        elseif matched or progressed or recovered_retry or (not life and MODE_NAMES[sel]) then
            lb.feedback_text, lb.last_reason = "", 0
        end
        trace_lobby_filter(trace, token, "accepted", lb.synced)
        if MODE_NAMES[sel] and (not life or participant == 1) then ensure_mode_sigs(MODE_NAMES[sel]) end
        if changed or not life then notify("lobby", lb) end
        if terminal or superseded then notify("match", match) end
        if legacy_entering then
            sync_now(false)
            if opts.on_mode_started then opts.on_mode_started(MODE_NAMES[sel], lb) end
        elseif life and phase == RUNNING and participant == 1 and not ci_hit(generation)
            and (changed_generation or prev_phase ~= RUNNING or prev_participant ~= 1) then
            maybe_enter()
            if not announced then sync_now(false) end
        end
        resolve_ci()
    end
    local function record_mismatch(mode_name, round, reason, outcome, computed, seed)
        mismatch_count = mismatch_count + 1
        last_mismatch = {mode = mode_name, round = round, reason = reason, expected = outcome, computed = computed, seed = seed}
        print(string.format("AUTO_PETS_TURTLE replay_mismatch mode=%s round=%d reason=%s expected=%s computed=%s", mode_name, round, reason, tostring(outcome), tostring(computed)))
        if opts.on_replay_mismatch then opts.on_replay_mismatch(last_mismatch) end
    end
    local function verify_replay(mode_name, round, left, right, outcome, seed, first, second)
        if not match or round < match.round - 1 or replays_by_round[round] then return end
        local lt, rt = M.decode_formation(first, "duel", codec, shop_rules.team_size), M.decode_formation(second, "duel", codec, shop_rules.team_size)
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
    local function accept_ready_receipt(mode, round, seat, revision, ack, sequence, ready, ready_phase)
        local receipt = ready_receipts[ack]
        if not receipt or not receipt.callback or receipt.mode ~= mode or round ~= 1 or seat ~= receipt.seat
            or receipt.match_id ~= lb.match_id or revision <= receipt.revision then return false end
        local callback = receipt.callback
        if ready == true and ready_phase and sequence == receipt.sequence + 1 then
            receipt.callback = nil
            return not receipt.ambiguous and callback(true)
        end
        if ready == false and sequence == receipt.sequence then
            receipt.callback = nil
            if not receipt.retransmitted then ready_receipts[ack] = nil end
            return callback(false)
        end
        return false
    end

    local function assign_duel_offer_identity(decoded, previous, version, rerolled)
        for _, shelf in ipairs({"pets", "foods"}) do
            for index, offer in pairs(decoded[shelf]) do
                local old = previous and previous[shelf][index]
                if old and old.id == offer.id and (not rerolled or (old.frozen and offer.frozen)) then
                    offer.offer_uid = old.offer_uid
                else
                    offer.offer_uid = version
                end
            end
        end
    end

    local function on_duel_snapshot(_, v)
        local players, seat, round, phase_id, is_ready, continued, settlements, version, next_seq, winner, reason, remaining, ack, lives, opp_lives, outcome = table.unpack(v)
        round = accept_round("friend_duel", round, phase_id == 2)
        if not round or wrong_pending_ready_seat("friend_duel", seat) then return end
        local ready_accepted = accept_ready_receipt("friend_duel", round, seat, version, ack, next_seq, is_ready,
            phase_id == 0 or phase_id == 3)
        local acked = pending_act and pending_act.token == ack
        local rerolled = pending_act and pending_act.action == REROLL_ACTION
            and match and seat == match.seat and round == pending_act.round and next_seq > pending_act.sequence
        local rejected = acked and round == pending_act.round and next_seq == pending_act.sequence
        -- The native action-0 reply echoes its request token and publishes private stock at the same version.
        if stock_recovery and ack == stock_recovery.token and seat == stock_recovery.seat and next_seq > 0 then
            stock_recovery.version = math.min(stock_recovery.version or version, version)
        end
        if acked then pending_act = nil end
        if match and (round < match.round or version <= last_ver) then
            -- A delayed action snapshot can identify inventory for the already accepted sequence.
            local confirmed_earlier = round == match.round and seat == match.seat and next_seq == match.next_sequence
                and match.stock_required_version and version < match.stock_required_version
            if confirmed_earlier then match.stock_required_version = version end
            local recovered = confirm_stock_recovery()
            if rejected then last_rej = {round = round, reason = "action_rejected"}; notify("rejected", last_rej)
            elseif ready_accepted or confirmed_earlier or recovered then notify("match", match) end
            return
        end
        if pending_act and (round > pending_act.round or next_seq > pending_act.sequence or phase_id == 2) then pending_act = nil end
        if rerolled and shop_snap and shop_snap.round == round then
            if shop_snap.version and shop_snap.version >= version then
                assign_duel_offer_identity(shop_snap, shop_snap, version, true)
            else
                shop_snap.reroll_pending = true
            end
        end
        last_rej, last_ver, disconnected = rejected and {round = round, reason = "action_rejected"} or nil, version, false
        local phase, seats = DUEL_PHASES[phase_id] or "preparation", {}
        if seat > 0 then
            local opp = seat == 1 and 2 or 1
            local my_out = outcome == 3 and "draw" or (outcome == seat and "win" or (outcome > 0 and "loss" or nil))
            local opp_out = outcome == 3 and "draw" or (outcome == opp and "win" or (outcome > 0 and "loss" or nil))
            seats[seat] = {seat = seat, kind = "human", lives = lives, wins = 0, active = lives > 0 and phase ~= "ended", ready = is_ready, opponent = opp, outcome = my_out, place = phase == "ended" and (winner == seat and 1 or 2) or nil}
            seats[opp] = {seat = opp, kind = "human", lives = opp_lives, wins = 0, active = opp_lives > 0 and phase ~= "ended", ready = false, opponent = seat, outcome = opp_out, place = phase == "ended" and (winner == opp and 1 or 2) or nil}
        end
        local stock_required_version
        if match and seat == match.seat and round == match.round then
            -- Same-sequence snapshots can arrive while this private inventory is still in flight.
            stock_required_version = next_seq > match.next_sequence and version or match.stock_required_version
        end
        local prev_round_snap = snapshots_by_round[round]
        local pre_lives = (phase == "preparation") and lives or (prev_round_snap and prev_round_snap.pre_lives) or nil
        local pre_opp_lives = (phase == "preparation") and opp_lives or (prev_round_snap and prev_round_snap.pre_opponent_lives) or nil
        match = {
            authority = "server", mode = "friend_duel", match_id = lb.match_id, capacity = 2, players = players, seat = seat, round = round, phase = phase,
            phase_id = phase_id, version = version, next_sequence = next_seq, stock_required_version = stock_required_version,
            ready = is_ready, continued = continued,
            settlements = settlements, lives = lives, opponent_lives = opp_lives, pre_lives = pre_lives, pre_opponent_lives = pre_opp_lives,
            active = seat > 0 and lives > 0 and phase ~= "ended",
            winner = winner > 0 and winner or nil, place = phase == "ended" and (winner == seat and 1 or 2) or nil, reason = reason,
            remaining = remaining, seats = seats, shop = shop_snap and shop_snap.round == round and shop_snap or nil, battle = replays_by_round[round],
        }
        snapshots_by_round[round] = match
        confirm_stock_recovery()
        maybe_enter()
        notify("match", match)
    end
    local function on_duel_market(_, v)
        local m_round, version, raw = table.unpack(v)
        m_round = accept_round("friend_duel", m_round)
        if not m_round then return end
        if (match and m_round < match.round) or (shop_snap and shop_snap.version and version <= shop_snap.version) then return end
        local decoded = M.decode_shop_wire(raw, codec, shop_rules, catalog)
        if not decoded then return end
        local previous = shop_snap and shop_snap.round == m_round and shop_snap or nil
        assign_duel_offer_identity(decoded, previous, version, previous and previous.reroll_pending)
        decoded.round, decoded.version, shop_snap = m_round, version, decoded
        if match and match.round == m_round then match.shop = decoded end
        confirm_stock_recovery()
        maybe_enter()
        notify("shop", decoded)
    end
    local function on_session_token(_, v)
        if not connected or type(v) ~= "table" then return end
        local a, b, ep = math.tointeger(v[1]), math.tointeger(v[2]), math.tointeger(v[3])
        if not a or not b or not ep or a <= 0 or b <= 0 or ep <= 0 then return end
        local changed = not session_tok or session_tok.a ~= a or session_tok.b ~= b or session_tok.epoch ~= ep
        session_tok = {a = a, b = b, epoch = ep}
        if changed then
            print(string.format("AUTO_PETS_AUTH CLIENT_TOKEN_READY epoch=%d", ep))
            if lb.lifecycle or (lb.mode_id == 0 and not lb.synced) then query_lobby() end
            if lb.mode_id ~= 0 then sync_now(false) end
            if pending_bgm ~= nil then
                local bgm = pending_bgm
                pending_bgm = nil
                send_auth(4, bgm.enabled and 1 or 0, bgm.track_id or 0)
            end
        end
    end
    handlers = {
        AP_SessionToken = on_session_token,
        AP_GameLobby = on_lobby,
        AP_DuelSnapshot = on_duel_snapshot,
        AP_DuelMarket = on_duel_market,
        AP_DuelReplay = function(_, v)
            local r, s, o, a, b = table.unpack(v)
            r = accept_round("friend_duel", r, true)
            if r then verify_replay("friend_duel", r, 1, 2, o, s, a, b) end
        end,
    }
    local function send_mutating(action, from, to, flag, ready_request)
        if not match or match.seat <= 0 then return nil, "not_in_room" end
        if disconnected then return nil, "disconnected" elseif pending_act then return nil, "action_in_progress" elseif match.next_sequence == 0 then return nil, "wrong_phase" end
        local token = next_action_token()
        pending_act = {action = action, round = match.round, sequence = match.next_sequence, token = token, from = from or 0, to = to or 0, flag = flag or 0, age = 0, retried = false}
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
                sequence = sequence, revision = last_ver,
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
        connected, lb.pending, pending_act, ci, is_starter = false, nil, nil, nil, nil
        -- An active Friend Duel waits for a fresh snapshot after the handlers are rebound.
        if match and match.mode == "friend_duel" and match.active then
            disconnected = true
            begin_stock_recovery()
        end
        -- Reattaching to the same generation must still reject older or duplicate views.
        if not lb.lifecycle then last_ver = 0 end
        lobby_requests = {}
        if lb.mode_id == 0 then
            lb.synced, lb.friend_ready, lb.snapshot_age, lb.poll_elapsed = false, false, 0, 0
        end
    end
    api.destroy = api.detach
    function api.set_bgm(enabled, explicit, track_id)
        if not connected then return nil, "not_connected" end
        local tid = math.floor(tonumber(track_id) or 0)
        if tid < 0 or tid > 2 then tid = 0 end
        if session_tok then return send_auth(4, enabled == true and 1 or 0, tid) end
        if explicit ~= false then pending_bgm = {enabled = enabled == true, track_id = tid} end
        return transmit("AP_AudioBgm", {{"bool", enabled == true}, {"int", tid}})
    end
    function api.request_exit_stage(exit_info)
        if not connected then return false, "offline" end
        local info = type(exit_info) == "table" and exit_info or {}
        local outcome_code = math.floor(tonumber(info.outcome_code) or 0)
        if outcome_code ~= 1 and outcome_code ~= 2 then outcome_code = 0 end
        local qualified = info.qualified == true or outcome_code ~= 0
        local wins = math.max(0, math.floor(tonumber(info.wins) or 0))
        local rounds = math.max(0, math.floor(tonumber(info.rounds) or 0))
        local placement = math.floor(tonumber(info.placement) or 0)
        if placement < 1 or placement > 8 then placement = 0 end
        local ok, err
        if session_tok then
            ok, err = send_auth(5, outcome_code, qualified and 1 or 0, wins, rounds, placement)
        else
            ok, err = transmit("AP_StageExit", {
                {"int", outcome_code}, {"bool", qualified}, {"int", wins}, {"int", rounds}, {"int", placement},
            })
        end
        if not ok then return false, err end
        print("AUTO_PETS_LOBBY exit_stage_requested"); return true
    end
    function api.unlock_achievement(slot_index)
        if not connected then return false, "offline" end
        local slot = math.floor(tonumber(slot_index) or 0)
        if slot < 1 or slot > 5 then return false, "invalid_slot" end
        if session_tok then return send_auth(6, slot) end
        return transmit("AP_AchievementUnlock", {{"int", slot}})
    end
    function api.set_feedback(message)
        lb.feedback_text = message or ""
        notify("lobby", lb)
    end
    function api.check_mode(mode_in, _req_opts)
        local choice = MODE_IDS[mode_in]
        if not choice then return nil, "invalid_mode" end
        if lb.pending or lb.phase == ENDING then return nil, "action_in_progress", "正在处理对局请求，请稍候。" end
        if not lb.synced then
            lb.poll_elapsed = 0
            api.set_feedback(LOBBY_RETRY_FEEDBACK)
            query_lobby()
            return nil, "lobby_unsynced", lb.feedback_text
        end
        if lb.present ~= 2 or lb.waiting > 0 then
            local reason = lb.present > 2 and 2 or 1
            api.set_feedback(REFUSAL[reason])
            return nil, "lobby_rejected", lb.feedback_text
        end
        if lb.duel_reason ~= 0 then
            api.set_feedback(REFUSAL[lb.duel_reason] or REFUSAL[5])
            return nil, "lobby_rejected", lb.feedback_text
        end
        return true, false
    end
    function api.request_mode(mode_in, req_opts)
        local ok, fill, message = api.check_mode(mode_in, req_opts)
        if not ok then return ok, fill, message end
        if lb.lifecycle and lb.phase ~= IDLE then
            api.set_feedback("请先结束当前对局，再开始新的一局。")
            return nil, "match_active", lb.feedback_text
        end
        ci = nil
        return send_lobby(MODE_IDS[mode_in], false)
    end
    function api.leave_match(target, _fill, on_ack)
        if lb.pending or lb.phase ~= RUNNING or lb.participant ~= 1 then return nil, "wrong_phase" end
        return send_lobby(LEAVE_TO_MODE[target] or LEAVE_MATCH, false, on_ack)
    end
    function api.send_shop_action(action, cmd)
        if stock_recovery then return nil, "disconnected" end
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
        if not shop_snap or board.count(shop_snap.team or {}) == 0 then return nil, "empty_team" end
        return send_mutating(1, 0, 0, 0, ready_request)
    end
    function api.send_advance()
        if not match then return nil, "not_in_room" end
        if match.mode == "friend_duel" and match.phase == "settlement" and not match.continued then return send_mutating(2, 0, 0, 0) end
        return sync_now(false)
    end
    function api.send_forfeit()
        if lb.lifecycle then return api.leave_match() end
        if not match or not match.active then return nil, "wrong_phase" end
        return send_mutating(6, 0, 0, 0)
    end
    function api.update(dt, poll_live)
        local delta = math.max(0, tonumber(dt) or 0)
        lobby_time = lobby_time + delta
        local monitor = lb.lifecycle and (lb.phase ~= RUNNING or not announced or lb.pending or lb.friend_ready or ci ~= nil or poll_live ~= false)
        if connected and (lb.mode_id == 0 or monitor) then
            lb.poll_elapsed, lb.snapshot_age = lb.poll_elapsed + delta, lb.snapshot_age + delta
            if lb.pending then
                lb.pending.elapsed = lb.pending.elapsed + delta
                if lb.pending.elapsed >= LOBBY_TIMEOUT then lb.pending, lb.poll_elapsed, lb.feedback_text = nil, 0, "尚未收到关卡回应，可以重试。"; print("AUTO_PETS_LOBBY mode_timeout"); query_lobby(); notify("lobby", lb) end
            end
            if lb.snapshot_age >= LOBBY_TIMEOUT then
                local msg = "正在连接千星关卡（自动重试中）"
                if lb.synced or lb.status_text ~= msg then lb.synced, lb.friend_ready, lb.status_text = false, false, msg; notify("lobby", lb) end
            end
            local interval = lb.phase == RUNNING and 3 or (lb.synced and 2 or 1)
            if lb.lifecycle and session_tok and lb.present > 1 then interval = interval + (session_tok.a % 7) * 0.29 end
            if lb.poll_elapsed >= interval then lb.poll_elapsed = 0; query_lobby() end
        end
        if stock_recovery and connected and lobby_time >= stock_recovery.retry_at then sync_now(false) end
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
            present = lb.present, waiting = lb.waiting, entry = lb.entry, duel_reason = lb.duel_reason, room_reason = 4,
            can_start_duel = lb.synced and lb.mode_id == 0 and lb.duel_reason == 0 and lb.present == 2 and lb.waiting == 0,
            can_start_room = false,
            needs_fill_confirm = false,
            friend_ready = lb.friend_ready == true,
            match_id = lb.match_id, phase = lb.phase, participant = lb.participant, lifecycle = lb.lifecycle,
            starting = lb.phase == STARTING, ending = lb.phase == ENDING,
            can_resume = lb.lifecycle and lb.phase == RUNNING and lb.participant == 1 and announced == true
                and not ci_hit(lb.match_id)
                and match and match.active == true or false,
            start_pending = lb.pending ~= nil and MODE_NAMES[lb.pending.choice] ~= nil,
            pending_mode = lb.pending and MODE_NAMES[lb.pending.choice] or nil,
            can_cancel_start = (lb.phase == STARTING and lb.participant == 1 and is_starter ~= false)
                or (lb.pending ~= nil and MODE_NAMES[lb.pending.choice] ~= nil),
            cancel_pending = ci ~= nil or (lb.pending ~= nil and lb.pending.choice == CANCEL_START),
            confirm_fill = false, pending = lb.pending ~= nil, status_text = lb.status_text, feedback_text = lb.feedback_text, last_reason = lb.last_reason,
        }
    end
    api.is_connected, api.authority, api.codec, api.query_lobby = function() return connected end, function() return "server" end, function() return codec end, query_lobby
    api.wire_profile = function() return wire_profile end
    api.has_session_token = function() return session_tok ~= nil end
    api.mode = function()
        if lb.lifecycle and (lb.phase ~= RUNNING or lb.participant ~= 1) then return nil end
        return MODE_NAMES[lb.mode_id] or (match and match.mode)
    end
    function api.cancel_pending()
        if not lb.lifecycle then
            lb.pending, lb.friend_ready, lb.feedback_text = nil, false, "已停止等待。"; notify("lobby", lb); return true
        end
        if lb.pending and MODE_NAMES[lb.pending.choice] then ci = {after = lb.pending.match_id}; api.set_feedback("正在取消开局…"); return true end
        if lb.phase == IDLE and lb.friend_ready and not lb.pending then
            lb.friend_ready = false
            return send_lobby(CANCEL_START, false)
        end
        if lb.phase == STARTING and lb.participant == 1 and is_starter == false then
            api.set_feedback(REFUSAL[6]); return false
        end
        if lb.phase == STARTING and lb.participant == 1 and not lb.pending then ci = {id = lb.match_id}; return send_lobby(CANCEL_START, false) end
        if (lb.pending and lb.pending.choice == CANCEL_START) or (lb.phase == STARTING and lb.participant == 1) then
            ci = ci or {id = lb.pending and lb.pending.match_id or lb.match_id}; api.set_feedback("正在取消开局…"); return true
        end
        api.set_feedback("正在确认开局状态，请稍候。"); return query_lobby()
    end
    api.sync = function(r) return sync_now(r == true) end
    function api.mark_disconnected()
        disconnected, pending_act = true, nil
        begin_stock_recovery()
        notify("disconnected", true)
        return true
    end
    function api.reconnect()
        if lb.lifecycle then query_lobby() end
        return sync_now(false)
    end
    function api.is_shop_stock_current()
        if disconnected or stock_recovery then return false end
        if not match or not match.stock_required_version then return true end
        return match.shop ~= nil and match.shop.version >= match.stock_required_version
    end
    api.match_state, api.room_snapshot, api.shop_snapshot = function() return match end, function() return match end, function() return match and match.shop or shop_snap end
    api.round_snapshot = function(r) return (r and snapshots_by_round[r]) or match end
    api.replay_for_round = function(r) return r and replays_by_round[r] or nil end
    api.last_replay, api.last_replay_mismatch, api.replay_mismatch_count = function() return last_replay end, function() return last_mismatch end, function() return mismatch_count end
    api.pending_action, api.last_rejection, api.is_disconnected = function() return pending_act end, function() return last_rej end, function() return disconnected end
    return api
end
return M
