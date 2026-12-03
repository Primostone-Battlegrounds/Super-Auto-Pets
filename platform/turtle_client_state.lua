-- Unified Turtle Pack client state machine and ViewModel generator (5 screens + Overlays).
local catalog_mod = require("autopets.turtle.catalog")
local engine_mod = require("autopets.turtle.engine")
local art_mod = require("autopets.art_turtle")
local petpedia = require("turtle_petpedia")
local battle_ctrl_mod = require("turtle_battle_controller")
local shop_ctrl_mod = require("turtle_shop_controller")
local session_mod = require("turtle_session_adapter")
local team_name = require("turtle_team_name")

local client = {}
client.__index = client
local FORMAL_MODES = {}
for _, mode in ipairs(session_mod.MODES) do
    if mode.id == "room" then FORMAL_MODES[1] = mode end
end
local FORMAL_GUIDE_STEPS = {
    session_mod.GUIDE_STEPS[1], session_mod.GUIDE_STEPS[2],
    "3. 食物：选择食物后指定友军。部分食物也会强化相邻友军；可冻结货位留到下回合。",
    session_mod.GUIDE_STEPS[4],
}

local function normalize_audio_mode(s_in)
    local m = s_in.audio_mode == "sfx_only" and "sfx" or s_in.audio_mode
    if m == "all" or m == "sfx" or m == "mute" then return m end
    if s_in.sound_enabled == false then return "mute" end
    if s_in.bgm_enabled == false then return "sfx" end
    return "all"
end

local function beginner_tip(self, shop_vm)
    if not self.settings.beginner_tips then return nil end
    if self.screen == "lobby" then
        return self.formal and "点击「开始对局」进入八人淘汰赛。" or "欢迎来到小动物自走棋，选择模式开启你的动物梦之队之旅！"
    end
    if self.screen == "shop" and shop_vm then
        if shop_vm.team_size == 0 then return "点选宠物后点空位，或拖宠物入阵。空阵容无法出战。" end
        if #shop_vm.rewards > 0 then return "提示：升级奖励货位已解锁更高阶宠物，点击即可查看或购买！" end
        if shop_vm.gold >= 3 then return "提示：拖拽同名动物可合并升星，或给主力喂食、冻结心仪货位。" end
        return "提示：金币不足购买时可刷新或冻结商品，准备好即可点击出战！"
    end
    if self.screen == "battle" then return "提示：战斗中可随时切换 1x/2x/3x 倍速、暂停步进或跳过直达结算。" end
    return nil
end

local function fail(self, reason, custom_msg)
    local msg = custom_msg or shop_ctrl_mod.error_message(reason)
    self.shop_ctrl:emit_feedback({kind = "error", reason = reason, text = msg})
    return nil, reason, msg
end
local function clear_overlays(self)
    self.settings_open, self.guide_open, self.exit_open, self.confirm_lobby_open, self.mode_intro_open = false, false, false, false, nil
    self.confirm_abandon = nil
end
local function new_battle_ctrl(self)
    return battle_ctrl_mod.new({
        speed = self.settings.default_speed, sound_enabled = self.settings.sound_enabled,
        screen_shake = self.settings.screen_shake, pet_index = self.pet_index,
    })
end

function client.new(opts)
    opts = opts or {}
    local catalog, art = opts.catalog or catalog_mod, opts.art or art_mod
    local formal = opts.formal == true
    local pet_index, s_in = petpedia.build_index(catalog, art, formal), opts.settings or {}
    local speed = (s_in.default_speed == 1 or s_in.default_speed == 2 or s_in.default_speed == 3) and s_in.default_speed or 1
    local amode = normalize_audio_mode(s_in)
    local self = setmetatable({
        catalog = catalog, engine = opts.engine or engine_mod, art = art, pet_index = pet_index,
        formal = formal,
        player_id = opts.player_id or "player_1", player_name = opts.player_name or "我",
        next_seed = opts.seed or 7, auto_enter_settlement = opts.auto_enter_settlement ~= false,
        screen = "lobby", previous_screen = "lobby",
        settings_open = false, guide_open = false, exit_open = false, confirm_lobby_open = false,
        seen_mode_intros = {arena = false, duel = false, room = false}, mode_intro_open = nil,
        settings = {
            audio_mode = amode, sound_enabled = amode ~= "mute", bgm_enabled = amode == "all",
            screen_shake = s_in.screen_shake ~= false, default_speed = speed, beginner_tips = s_in.beginner_tips ~= false,
        },
        petpedia_state = {category = formal and "pets" or "all", tier = 0, search = "", page = 1, page_size = 12, selected_id = nil, selected_kind = nil},
        session = nil, last_settlement = nil,
        shop_ctrl = shop_ctrl_mod.new({catalog = catalog, art = art, pet_index = pet_index}),
    }, client)
    self.battle_ctrl = new_battle_ctrl(self)
    self.backend = {
        get_shop_snapshot = function() return session_mod.shop_snapshot(self.session) end,
        apply_shop_action = function(action, cmd) return session_mod.apply_shop(self.session, action, cmd) end,
        is_server_authoritative = function() return session_mod.is_server_authoritative(self.session) end,
    }
    return self
end

local function capture_name_scope(ses, snap)
    if not ses.team_name_scope and session_mod.is_server_authoritative(ses)
        and snap and type(snap.seat) == "number" and snap.seat > 0 then
        ses.team_name_scope = {match_id = snap.match_id or 0, seat = snap.seat}
    end
    return ses.team_name_scope
end

local function name_scope_matches(ses, snap)
    local scope = ses.team_name_scope
    return not scope or (snap and scope.match_id == (snap.match_id or 0) and scope.seat == snap.seat)
end

function client:start_mode(mode, opts)
    if self.formal and mode ~= "room" then return fail(self, "mode_unavailable", "正式版仅开放八人吃鸡。") end
    opts = opts or {}
    local seed = opts.seed or self.next_seed
    local ses, reason = session_mod.create(mode, seed, opts.player_id or self.player_id, self.catalog, self.engine, opts)
    if not ses then return fail(self, reason, "不支持的游戏模式：" .. tostring(mode)) end
    if session_mod.is_server_authoritative(ses) then capture_name_scope(ses, session_mod.room_snapshot(ses)) end
    self.next_seed, self.session, self.last_settlement = seed + 1, ses, nil
    self.shop_ctrl:reset_round(); self.battle_ctrl = new_battle_ctrl(self)
    self.screen, self.previous_screen = "shop", "shop"; clear_overlays(self)
    if self.settings.beginner_tips ~= false and self.seen_mode_intros[mode] == false then
        self.mode_intro_open, self.seen_mode_intros[mode] = mode, true
    end
    return true
end
function client:restart(opts)
    local mode, merged = self.session and self.session.mode or "arena", {}
    if self.session and self.session.opts then
        for k, v in pairs(self.session.opts) do if k ~= "seed" then merged[k] = v end end
    end
    for k, v in pairs(opts or {}) do merged[k] = v end
    return self:start_mode(mode, merged)
end
function client:return_to_lobby() clear_overlays(self); self.screen = "lobby"; return true end
function client:can_continue() return session_mod.can_resume(self.session) end
function client:open_abandon(target, fill)
    clear_overlays(self)
    self.confirm_abandon = {target = target, fill = fill == true}
    return true
end
function client:close_abandon() self.confirm_abandon = nil; return true end
function client:abandon_match()
    self.session, self.last_settlement = nil, nil
    self.shop_ctrl:reset_round()
    self.battle_ctrl = new_battle_ctrl(self)
    return self:return_to_lobby()
end

local function completed_settlement_round(self)
    local settlement = self.last_settlement
    if settlement and not settlement.waiting_for_shop then return settlement.round end
end

local function room_shop_ready(ses, snap)
    if snap.phase_id ~= 2 or not snap.shop then return false end
    local bridge = ses.online_bridge
    local pending = bridge.pending_action()
    if pending and pending.action == 2 then return false end
    local entry = ses.room_shop_entry
    if not entry or entry.round ~= snap.round or not entry.sequence then return true end

    -- A stale receipt can clear the bridge's pending action without updating the view.
    local rejection = bridge.last_rejection()
    return snap.revision > entry.revision and (snap.next_sequence > entry.sequence
        or (rejection and rejection.round == snap.round))
end

local function open_room_shop(self, ses, snap)
    local settled_round = completed_settlement_round(self)
    if settled_round and settled_round < snap.round then self:ack_settlement() end
    ses.room_shop_entry, ses.last_seen_round = nil, snap.round
    self.shop_ctrl:reset_round()
    self.last_settlement, self.screen = nil, "shop"
    return true
end

local function enter_room_shop(self, ses, snap, retry)
    local bridge, entry = ses.online_bridge, ses.room_shop_entry
    local ready = room_shop_ready(ses, snap)
    if ready and (entry.sequence or entry.resume or entry.sent_in_settlement or snap.human_count ~= 1 or snap.ready) then
        return open_room_shop(self, ses, snap)
    end
    if (not ready and not retry) or snap.phase_id ~= 2 or not snap.shop or bridge.pending_action() then
        return true, "waiting_next_round"
    end

    local ok, reason = session_mod.advance_round(ses)
    if not ok then return nil, reason end
    -- Legacy rooms without a match ID keep their immediate entry.
    if not ses.match_id then return open_room_shop(self, ses, snap) end
    entry.sequence, entry.revision = snap.next_sequence, snap.revision
    return true, "waiting_next_round"
end

function client:continue_match()
    if not self:can_continue() then return fail(self, "no_active_match", "当前没有可继续的对局。") end
    clear_overlays(self)
    local ses = self.session
    if ses.mode == "arena" then
        self.screen = ses.run.phase == "preparation" and "shop" or ses.run.phase == "battle" and "battle" or "settlement"
    else
        local snap = session_mod.room_snapshot(ses)
        local watching = self.battle_ctrl:has_battle() and not self.battle_ctrl.finished
        if not watching and ses.mode == "room" and ses.online_bridge and snap and snap.active ~= false
            and snap.phase == "preparation" then
            local entry = ses.room_shop_entry
            local same_round = entry and entry.round == snap.round
            if same_round or not room_shop_ready(ses, snap) then
                if not same_round then
                    entry = {round = snap.round, resume = true}
                    local pending = ses.online_bridge.pending_action()
                    if pending and pending.action == 2 and pending.round == snap.round then
                        entry.sequence, entry.revision = pending.sequence, snap.revision
                    end
                    ses.room_shop_entry = entry
                end
                if not self.last_settlement then
                    self:enter_settlement()
                    local waiting = self.last_settlement
                    waiting.waiting_for_shop = true
                    waiting.final_title, waiting.outcome = "正在准备商店", nil
                    waiting.can_next_round = entry.sequence ~= nil
                end
                self.screen = "settlement"
                return enter_room_shop(self, ses, snap, false)
            end
        end
        self.screen = watching and "battle"
            or (snap and snap.active ~= false and (snap.phase == "preparation" or snap.phase == "battle")) and "shop" or "settlement"
    end
    return true
end
function client:open_petpedia(opts)
    if self.screen ~= "petpedia" then self.previous_screen = self.screen end
    clear_overlays(self); self.screen = "petpedia"
    if opts then self:set_petpedia_filter(opts) end
    return true
end
function client:close_petpedia()
    if self.screen == "petpedia" then self.screen = self.previous_screen or "lobby" end; return true
end
function client:set_petpedia_filter(opts)
    opts = opts or {}
    local st, reset = self.petpedia_state, false
    local previous_page, previous_size = st.page, st.page_size
    if opts.category ~= nil and opts.category ~= st.category then st.category, reset = opts.category, true end
    if opts.tier ~= nil and opts.tier ~= st.tier then st.tier, reset = opts.tier, true end
    if opts.search ~= nil and opts.search ~= st.search then st.search, reset = opts.search, true end
    if opts.page_size ~= nil then st.page_size = math.max(1, math.tointeger(opts.page_size) or st.page_size) end
    if opts.page ~= nil then st.page = math.max(1, math.tointeger(opts.page) or 1) elseif reset then st.page = 1 end
    if self.formal and (reset or st.page ~= previous_page or st.page_size ~= previous_size) then
        st.selected_id, st.selected_kind = nil, nil
    end
    return true
end
function client:select_petpedia_item(id, kind)
    local entry = petpedia.get(id, kind, self.pet_index)
    if self.formal and (not entry or (entry.kind ~= "pet" and entry.kind ~= "food")) then return false end
    self.petpedia_state.selected_id, self.petpedia_state.selected_kind = id, kind
    return entry ~= nil
end
local function toggle_flag(self, field, open)
    local next_on = open == nil and (not self[field]) or (open == true)
    if next_on then clear_overlays(self) end
    self[field] = next_on; return next_on
end
function client:open_settings() clear_overlays(self); self.settings_open = true; return true end
function client:close_settings() self.settings_open = false; return true end
function client:toggle_settings() return toggle_flag(self, "settings_open", nil) end
function client:toggle_guide(open) return toggle_flag(self, "guide_open", open) end
function client:toggle_exit(open) return toggle_flag(self, "exit_open", open) end
function client:toggle_confirm_lobby(open) return toggle_flag(self, "confirm_lobby_open", open) end
function client:close_mode_intro() self.mode_intro_open = nil; return true end
function client:update_settings(patch)
    if type(patch) ~= "table" then return fail(self, "invalid_settings", "设置参数无效。") end
    if patch.default_speed ~= nil then
        local sp = patch.default_speed
        if sp ~= 1 and sp ~= 2 and sp ~= 3 then return fail(self, "invalid_speed", "默认倍速只能设为 1x、2x 或 3x。") end
        self.settings.default_speed = sp
    end
    if patch.audio_mode ~= nil then
        local m = patch.audio_mode == "sfx_only" and "sfx" or patch.audio_mode
        if m ~= "all" and m ~= "sfx" and m ~= "mute" then return fail(self, "invalid_settings", "音频模式参数无效。") end
        self.settings.audio_mode, self.settings.sound_enabled, self.settings.bgm_enabled = m, m ~= "mute", m == "all"
    elseif patch.sound_enabled ~= nil or patch.bgm_enabled ~= nil then
        local snd, bgm = self.settings.sound_enabled, self.settings.bgm_enabled
        if patch.sound_enabled ~= nil then snd = patch.sound_enabled == true end
        if patch.bgm_enabled ~= nil then bgm = patch.bgm_enabled == true elseif patch.sound_enabled == true then bgm = true end
        if not snd then bgm = false end
        self.settings.sound_enabled, self.settings.bgm_enabled = snd, bgm
        self.settings.audio_mode = not snd and "mute" or (bgm and "all" or "sfx")
    end
    if patch.screen_shake ~= nil then self.settings.screen_shake = patch.screen_shake == true end
    if patch.beginner_tips ~= nil then
        self.settings.beginner_tips = patch.beginner_tips == true
        if not self.settings.beginner_tips then self.mode_intro_open = nil end
    end
    self.battle_ctrl:set_options(self.settings); return true
end
function client:navigate(target)
    if target == "settings" then return self:open_settings() end
    if target == "petpedia" then return self:open_petpedia() end
    if target == "lobby" then return self:return_to_lobby() end
    if target == "shop" or target == "battle" or target == "settlement" then clear_overlays(self); self.screen = target; return true end
    return fail(self, "invalid_screen", "未知页面：" .. tostring(target))
end

-- Shop actions
function client:buy_pet(i, pos, rw) return self.shop_ctrl:execute(self.backend, "buy", {offer = i, target = pos, reward = rw == true}) end
function client:combine_pet(i, pos, rw) return self.shop_ctrl:execute(self.backend, "combine", {offer = i, target = pos, reward = rw == true}) end
function client:merge_team_pets(a, b) return self.shop_ctrl:execute(self.backend, "merge", {from = a, to = b}) end
function client:move_pet(a, b) return self.shop_ctrl:execute(self.backend, "move", {from = a, to = b}) end
function client:sell_pet(pos) return self.shop_ctrl:execute(self.backend, "sell", {target = pos}) end
function client:feed_food(i, pos) return self.shop_ctrl:execute(self.backend, "feed", {offer = i, target = pos}) end
function client:reroll() return self.shop_ctrl:execute(self.backend, "reroll", {}) end
function client:toggle_freeze(kind, i) return self.shop_ctrl:execute(self.backend, "freeze", {kind = kind, offer = i}) end
function client:set_freeze(kind, i, fr) return self.shop_ctrl:execute(self.backend, "freeze", {kind = kind, offer = i, frozen = fr == true}) end
function client:select_shop_slot(kind, i) return self.shop_ctrl:select(session_mod.shop_snapshot(self.session), kind, i) end
function client:clear_selection() self.shop_ctrl:reset(); return true end
function client:clear_last_feedback() self.shop_ctrl:clear_last_feedback(); return true end
function client:click_shop_slot(kind, i, opts) return self.shop_ctrl:click_slot(self.backend, kind, i, opts) end
function client:drop_shop_item(sk, si, dk, di, opts) return self.shop_ctrl:drop(self.backend, sk, si, dk, di, opts) end
function client:drain_feedback() return self.shop_ctrl:drain_feedback() end
function client:peek_feedback() return self.shop_ctrl:peek_feedback() end

local function load_room_round_result(self, keep_screen, round_hint)
    local ses = self.session
    local snap = (round_hint and session_mod.round_snapshot(ses, round_hint)) or session_mod.room_snapshot(ses)
    local replay = (round_hint and session_mod.replay_for_round(ses, round_hint)) or (snap and snap.battle)
    local me = session_mod.find_seat(snap and snap.seats, snap and snap.seat) or {}
    ses.waiting_opponent = false
    if me.outcome == "bye" or not replay then
        self.battle_ctrl = new_battle_ctrl(self)
        self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, me.outcome == "bye", snap and snap.round)
        if not keep_screen then self.screen = "settlement" end
        return true, "bye"
    end
    local opp = session_mod.find_seat(snap.seats, me.opponent)
    local opp_label = opp and session_mod.seat_name(opp, snap.seat, self.player_name) or "对手"
    local battle_round = replay.round or snap.round
    local mirrored = replay.right == snap.seat
    local replay_out = replay.outcome_name
    if replay_out and mirrored then
        replay_out = replay_out == "win" and "loss" or (replay_out == "loss" and "win" or replay_out)
    end
    self.battle_ctrl:load(replay.events, {
        mirror = mirrored, round = battle_round,
        outcome = me.outcome or replay_out, opponent_seat = me.opponent, opponent_label = opp_label,
    })
    if not keep_screen then self.screen = "battle" end
    return true
end

local function lock_team_name(ses, prefixId, suffixId)
    if ses.prefixId ~= nil then return end
    ses.prefixId, ses.suffixId, ses.name_picker = prefixId, suffixId, nil
end

local function sync_team_name(ses, snap)
    if not snap or ses.prefixId ~= nil or not name_scope_matches(ses, snap) then return end
    local round = tonumber(snap.round) or 0
    local own = session_mod.find_seat(snap.seats, snap.seat)
    local ready = snap.ready == true or (own and own.ready == true)
    local replay = snap.battle and snap.battle.round == round
    if round >= 1 and (round > 1 or ready or replay
        or snap.phase == "battle" or snap.phase == "settlement" or snap.phase == "ended") then
        local picker = ses.name_picker
        if picker and picker.submission then
            -- Keep the submitted pair for a matching receipt that may arrive after this view.
            picker.closed = true
        else
            lock_team_name(ses, 0, 0)
        end
    end
end

function client:team_name_picker()
    local picker = self.session and self.session.name_picker
    if self.screen == "shop" and picker and not picker.closed then return picker end
end

local function name_ready_pending(ses, picker)
    local bridge = ses.online_bridge
    local action = bridge and bridge.pending_action and bridge.pending_action()
    return picker.sending or (picker.submission and action and action.round == 1 and action.action == 1) or false
end

function client:room_battle_starting()
    local ses = self.session
    if self.screen ~= "shop" or not ses or ses.mode ~= "room"
        or not session_mod.is_server_authoritative(ses) then return false end
    local bridge = ses.online_bridge
    if not bridge.is_connected() or bridge.is_disconnected() then return false end
    local snap = bridge.room_snapshot()
    if not snap or snap.mode ~= "room" or not snap.active
        or (ses.match_id and snap.match_id ~= ses.match_id) then return false end
    return snap.phase == "battle" or (snap.phase == "preparation"
        and (snap.ready == true or ses.waiting_opponent == true)
        and type(snap.remaining) == "number" and snap.remaining <= 0)
end

function client:room_battle_input_blocked()
    local ses = self.session
    if self.screen ~= "shop" or not ses then return true end
    if ses.mode == "room" and ses.online_bridge and ses.online_bridge.is_disconnected() then return true end
    return self:room_battle_starting()
end

function client:request_battle()
    if self:room_battle_input_blocked() then return false end
    local ses = self.session
    local snap = ses.mode ~= "arena" and session_mod.room_snapshot(ses) or nil
    capture_name_scope(ses, snap)
    if not name_scope_matches(ses, snap) then return fail(self, "wrong_phase") end
    sync_team_name(ses, snap)
    if self:team_name_picker() then return false end
    local shop = session_mod.shop_snapshot(ses)
    local phase = ses.mode == "arena" and ses.run.phase or (snap and snap.phase)
    if ses.prefixId == nil and not ses.name_picker and phase == "preparation" and shop and shop.round == 1
        and #(shop.team or {}) > 0 and (not snap or snap.active ~= false) then
        ses.name_picker = team_name.choices(ses.seed)
        ses.name_picker.timed = snap ~= nil and type(snap.remaining) == "number"
        return true
    end
    return self:submit_turn()
end

function client:select_team_name_word(kind, index)
    local picker = self:team_name_picker()
    if not picker or picker.submission then return false end
    if kind == "prefix" and picker.prefixes[index] then
        picker.prefixId = picker.prefixes[index].id
    elseif kind == "suffix" and picker.suffixes[index] then
        picker.suffixId = picker.suffixes[index].id
    else
        return false
    end
    picker.preview = team_name.label(picker.prefixId, picker.suffixId)
    return true
end

function client:confirm_team_name()
    local ses = self.session
    if not ses then return false end
    local snap = ses.mode ~= "arena" and session_mod.room_snapshot(ses) or nil
    sync_team_name(ses, snap)
    local picker = self:team_name_picker()
    if not picker or not picker.preview or name_ready_pending(ses, picker) then return false end
    local online = session_mod.is_server_authoritative(ses)
    local scope = ses.team_name_scope
    if (online and not scope) or not name_scope_matches(ses, snap)
        or (ses.mode ~= "arena" and (not snap or snap.round ~= 1 or snap.phase ~= "preparation" or snap.active == false)) then
        return fail(self, "wrong_phase")
    end

    local submission = picker.submission or {prefixId = picker.prefixId, suffixId = picker.suffixId}
    local previous = submission.latest_request
    local request = {scope = scope, choice = submission}
    submission.latest_request, picker.submission = request, submission
    function request.on_result(accepted)
        if self.session ~= ses or ses.name_picker ~= picker or picker.submission ~= submission then return false end
        if accepted then
            lock_team_name(ses, submission.prefixId, submission.suffixId)
        elseif submission.latest_request == request then
            picker.submission, picker.retry = nil, true
        else
            return false
        end
        return true
    end

    picker.sending = true
    local ok, reason, message = self:submit_turn(online and request or nil)
    picker.sending = nil
    if not ok then
        submission.latest_request = previous
        if not previous then picker.submission = nil end
        picker.retry = true
    elseif not online then
        request.on_result(true)
    end
    return ok, reason, message
end

function client:submit_turn(ready_request)
    local ses = self.session
    if not ses then return fail(self, "wrong_phase") end
    local shop_snap = session_mod.shop_snapshot(ses)
    if not shop_snap or #(shop_snap.team or {}) == 0 then return fail(self, "empty_team") end
    if ses.mode == "arena" then
        local ok, reason = ses.run:submit()
        if not ok then return fail(self, reason) end
        local snap = ses.run:snapshot()
        if ses.ghost_pool and snap.shop and snap.shop.team and #snap.shop.team > 0 then
            pcall(ses.ghost_pool.submit, ses.ghost_pool, snap.round, snap.shop.team, {player_id = ses.player_id})
        end
        self.battle_ctrl:load(snap.battle.events, {round = snap.round, outcome = snap.battle.outcome, opponent_label = "镜像战队"})
        self.screen = "battle"; return true
    end
    if session_mod.is_server_authoritative(ses) then
        local ok, reason = session_mod.submit_ready(ses, ready_request)
        if not ok then return fail(self, reason) end
        return true, "waiting_opponent"
    end
    local snap = ses.room:snapshot(ses.player_id)
    local ok, reason = ses.room:request(ses.player_id, {round = snap.round, sequence = snap.next_sequence, action = "ready"})
    if not ok then return fail(self, reason) end
    if ses.room.phase == "preparation" then ses.waiting_opponent = true; return true, "waiting_opponent" end
    return load_room_round_result(self)
end
client.start_battle = client.submit_turn

function client:enter_settlement()
    local ses = self.session
    if not ses then return fail(self, "wrong_phase") end
    if ses.mode == "arena" and ses.run.phase == "battle" then assert(ses.run:settle()) end
    local round_hint = self.battle_ctrl and self.battle_ctrl:has_battle() and self.battle_ctrl.round or nil
    self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false, round_hint)
    self.screen = "settlement"; return true
end
function client:set_battle_speed(speed)
    local ok, reason = self.battle_ctrl:set_speed(speed)
    if not ok then return fail(self, reason, "战斗倍速只能设为 1x、2x 或 3x。") end
    return true
end
function client:toggle_battle_pause() return self.battle_ctrl:toggle_pause() end
function client:set_battle_paused(paused) return self.battle_ctrl:set_paused(paused) end
function client:step_battle_next() return self.battle_ctrl:step_next() end
function client:step_battle_prev() return self.battle_ctrl:step_prev() end
function client:skip_battle()
    if not self.battle_ctrl:has_battle() then return fail(self, "no_battle", "当前没有进行中的战斗。") end
    self.battle_ctrl:skip_to_end(); return self:enter_settlement()
end
function client:replay_battle()
    if not self.battle_ctrl:has_battle() then return fail(self, "no_battle", "本轮没有可重看的战斗录像。") end
    self.battle_ctrl:restart(); self.screen = "battle"; return true
end
function client:update(dt)
    if self.screen ~= "battle" or not self.battle_ctrl:has_battle() then return nil end
    local frame = self.battle_ctrl:update(dt)
    if self.battle_ctrl.finished and self.auto_enter_settlement then self:enter_settlement() end
    return frame
end
function client:ack_settlement()
    local ses, round = self.session, completed_settlement_round(self)
    if ses and round then
        ses.ack_settlement_round = math.max(ses.ack_settlement_round or 0, round)
    end
    return true
end

function client:next_round()
    local ses = self.session
    if not ses then return fail(self, "wrong_phase") end
    if session_mod.is_ended(ses) then return fail(self, "match_ended") end
    local ok, reason
    if ses.mode == "arena" then
        if ses.run.phase == "battle" then assert(ses.run:settle()) end
        if ses.run.phase == "ended" then return fail(self, "match_ended") end
        ok, reason = ses.run:advance()
    elseif session_mod.is_server_authoritative(ses) then
        local snap = session_mod.room_snapshot(ses)
        local settled_round = completed_settlement_round(self)
        local entry = ses.room_shop_entry
        if ses.mode == "room" and self.screen == "settlement" and snap and snap.active ~= false
            and snap.phase == "preparation"
            and ((settled_round and snap.round > settled_round) or (entry and entry.round == snap.round)) then
            if not entry or entry.round ~= snap.round then
                ses.room_shop_entry = {round = snap.round}
            end
            ok, reason = enter_room_shop(self, ses, snap, true)
            if not ok then return fail(self, reason) end
            return ok, reason
        end
        ok, reason = session_mod.advance_round(ses)
        if not ok then return fail(self, reason) end
        if ses.mode == "room" and settled_round and snap and snap.phase == "settlement" and snap.round == settled_round then
            self:ack_settlement()
            if self.screen == "settlement" then
                ses.room_shop_entry = {round = settled_round + 1, sent_in_settlement = true}
            end
        end
        return true, "waiting_next_round"
    else ok, reason = ses.room:advance() end
    if not ok then return fail(self, reason) end
    self.shop_ctrl:reset_round(); self.last_settlement = nil; self.screen = "shop"; return true
end
function client:fast_forward_room()
    local ses = self.session
    if not ses or not ses.room then return fail(self, "wrong_phase") end
    local guard = 0
    while ses.room.phase == "settlement" and guard < 60 do
        guard = guard + 1
        if not ses.room:advance() then break end
    end
    self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false); return true
end
function client:submit_remote_request(player_id, request)
    local ses = self.session
    if not ses or not ses.room then return nil, "wrong_phase" end
    local ok, reason = ses.room:request(player_id, request)
    if not ok then return nil, reason end
    if ses.waiting_opponent and ses.room.phase ~= "preparation" then return load_room_round_result(self) end
    return true
end
function client:disconnect_player(now) return session_mod.disconnect(self.session, now) end
function client:reconnect_player(now)
    local snap, reason = session_mod.reconnect(self.session, now)
    if not snap then return fail(self, reason) end
    return snap
end
function client:advance_room_clock(now)
    local ses = self.session
    if not ses or not ses.room then return nil, "wrong_phase" end
    ses.room_clock = math.max(ses.room_clock, now)
    return ses.room:advance_clock(now)
end
function client:report_online_error(msg, reason)
    self.shop_ctrl:emit_feedback({kind = "error", reason = reason or "replay_mismatch", text = msg or "联机校验异常。"})
    return true
end
function client:sync_server_state(kind)
    local ses = self.session
    if not ses or not session_mod.is_server_authoritative(ses) then return false end
    if kind == "rejected" then self.shop_ctrl:emit_feedback({kind = "error", reason = "action_rejected", text = "服务器已拒绝该操作，请以最新商店为准。"})
    elseif kind == "disconnected" then self.shop_ctrl:emit_feedback({kind = "error", reason = "disconnected", text = "连接已断开，等待重新同步…"}) end
    local snap = session_mod.room_snapshot(ses)
    if not snap then return false end
    sync_team_name(ses, snap)
    ses.waiting_opponent = snap.phase == "preparation" and snap.ready == true
    local keep = self.screen == "lobby" or self.screen == "petpedia"
    local watching_battle = self.screen == "battle" and self.battle_ctrl:has_battle() and not self.battle_ctrl.finished
    local pending_replay_round = nil
    if snap.battle and ses.last_played_replay_round ~= snap.battle.round then
        pending_replay_round = snap.battle.round
    elseif snap.round and snap.round > 1 then
        local prev_replay = session_mod.replay_for_round(ses, snap.round - 1)
        if prev_replay and (ses.last_played_replay_round or 0) < prev_replay.round then
            pending_replay_round = prev_replay.round
        end
    end
    if pending_replay_round and not watching_battle then
        ses.last_played_replay_round = pending_replay_round
        load_room_round_result(self, keep, pending_replay_round)
        return true
    end
    if snap.phase == "ended" or snap.active == false then
        local round_hint = completed_settlement_round(self)
            or (self.battle_ctrl:has_battle() and self.battle_ctrl.round) or snap.round
        self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false, round_hint)
        if not watching_battle and not keep then self.screen = "settlement" end
        return true
    end
    if snap.phase == "preparation" then
        local settled_round = completed_settlement_round(self)
        local viewing_old_settlement = self.screen == "settlement" and settled_round and snap.round
            and settled_round < snap.round and not self.last_settlement.ended
        if watching_battle then
            return true
        end
        local ready = true
        if ses.mode == "room" then
            local entry = ses.room_shop_entry
            if entry and entry.round == snap.round then
                if keep then return true end
                if self.screen == "settlement" then return enter_room_shop(self, ses, snap, false) end
            end
            ready = room_shop_ready(ses, snap)
        end
        if viewing_old_settlement and (not ready or (ses.ack_settlement_round or 0) < settled_round) then
            self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, self.last_settlement.bye == true, settled_round)
            return true
        end
        if not ready then return true end
        if ses.last_seen_round ~= snap.round then
            ses.last_seen_round = snap.round; self.shop_ctrl:reset_round(); self.last_settlement = nil
        end
        if not keep then self.screen = "shop" end
    elseif snap.phase == "settlement" then
        local round_hint = (watching_battle and self.battle_ctrl.round) or snap.round
        self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false, round_hint)
        if not watching_battle and not keep then self.screen = "settlement" end
    end
    return true
end
function client:apply_remote_snapshot(remote_snap)
    if not self.session or type(remote_snap) ~= "table" then return fail(self, "invalid_snapshot", "远程状态快照无效。") end
    self.session.remote_snapshot = remote_snap
    sync_team_name(self.session, remote_snap)
    if remote_snap.phase == "preparation" then self.shop_ctrl:reset_round(); self.screen = "shop"
    elseif remote_snap.battle then load_room_round_result(self)
    elseif remote_snap.phase == "settlement" or remote_snap.phase == "ended" then
        self.last_settlement = session_mod.build_settlement(self.session, self.battle_ctrl, self.player_name, false)
        self.screen = "settlement"
    end
    return true
end

function client:battle_frame_view_model()
    local ses = self.session
    local wins, lives, wins_unknown = 0, 0, nil
    if ses then
        if ses.mode == "arena" and ses.run then
            wins, lives = ses.run.wins or 0, ses.run.lives or 0
        else
            local snap = session_mod.room_snapshot(ses)
            if snap then
                local me = session_mod.find_seat(snap.seats, snap.seat)
                wins, wins_unknown = session_mod.own_wins(ses, snap, me and me.wins or 0)
                lives = snap.lives or 0
            end
        end
    end
    return {
        paused = self.battle_ctrl and self.battle_ctrl.paused == true,
        battle = self.battle_ctrl:view_model(),
        settings = self.settings,
        hud = {wins = wins, wins_unknown = wins_unknown, lives = lives, max_lives = ses and session_mod.max_lives(ses) or 0},
        team_name = ses and team_name.label(ses.prefixId, ses.suffixId),
    }
end

function client:view_model()
    local ses = self.session
    local shop_vm = ses and self.shop_ctrl:build_view_model(session_mod.shop_snapshot(ses, true)) or nil
    local hud, standings = session_mod.build_hud(ses, shop_vm, self.player_name)
    if hud then hud.beginner_tip = beginner_tip(self, shop_vm) end
    local settlement = self.last_settlement
    if settlement and hud and ses.mode == "room" and session_mod.is_server_authoritative(ses)
        and (settlement.wins ~= hud.wins or settlement.wins_unknown ~= hud.wins_unknown) then
        settlement = {}
        for k, v in pairs(self.last_settlement) do settlement[k] = v end
        settlement.wins, settlement.wins_unknown = hud.wins, hud.wins_unknown
    end
    local ped_vm = petpedia.list(self.petpedia_state, self.pet_index)
    if self.petpedia_state.selected_id then
        ped_vm.selected = petpedia.build_tooltip({
            kind = "petpedia", id = self.petpedia_state.selected_id, entry_kind = self.petpedia_state.selected_kind,
        }, self.catalog, self.art, self.pet_index)
    end
    local ov = self.settings_open and "settings" or (self.confirm_abandon and "confirm_abandon")
        or (self.confirm_lobby_open and "confirm_lobby")
        or (self.exit_open and "exit") or (self.guide_open and "guide")
        or (self.mode_intro_open and "mode_intro") or nil
    local st, picker = self.settings, self:team_name_picker()
    return {
        screen = self.screen, effective_screen = self.settings_open and "settings" or self.screen,
        active_overlay = ov, settings_open = self.settings_open, guide_open = self.guide_open,
        exit_open = self.exit_open, confirm_lobby_open = self.confirm_lobby_open, confirm_abandon = self.confirm_abandon,
        mode_intro_open = self.mode_intro_open,
        overlays = {mode_intro = self.mode_intro_open, active = ov},
        settings = {audio_mode = st.audio_mode, sound_enabled = st.sound_enabled, bgm_enabled = st.bgm_enabled,
            screen_shake = st.screen_shake, default_speed = st.default_speed, beginner_tips = st.beginner_tips},
        mode = ses and ses.mode or nil, can_continue = self:can_continue(),
        team_name = ses and team_name.label(ses.prefixId, ses.suffixId),
        team_name_picker = picker,
        team_name_busy = picker and name_ready_pending(ses, picker) or false,
        waiting_opponent = ses and ses.waiting_opponent == true or false,
        battle_starting = self:room_battle_starting(),
        lobby = {modes = self.formal and FORMAL_MODES or session_mod.MODES, formal = self.formal, can_continue = self:can_continue(),
            guide_steps = self.formal and FORMAL_GUIDE_STEPS or session_mod.GUIDE_STEPS,
            tip = beginner_tip(self, shop_vm), petpedia_total = ped_vm.counts.all},
        hud = hud, shop = shop_vm, battle = self.battle_ctrl:view_model(),
        settlement = settlement, standings = standings, petpedia = ped_vm,
        ui_feedback_events = self.shop_ctrl:peek_feedback(), last_feedback = self.shop_ctrl.last_feedback,
    }
end

return client
