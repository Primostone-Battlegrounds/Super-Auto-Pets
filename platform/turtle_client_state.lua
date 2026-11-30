-- Unified Turtle Pack client state machine and ViewModel generator (5 screens + Settings overlay).
local catalog_mod = require("autopets.turtle.catalog")
local engine_mod = require("autopets.turtle.engine")
local art_mod = require("autopets.art_turtle")
local petpedia = require("turtle_petpedia")
local battle_ctrl_mod = require("turtle_battle_controller")
local shop_ctrl_mod = require("turtle_shop_controller")
local session_mod = require("turtle_session_adapter")

local client = {}
client.__index = client

local function beginner_tip(self, shop_vm)
    if not self.settings.beginner_tips then return nil end
    if self.screen == "lobby" then return "推荐从单人竞技场熟悉 Turtle Pack，再挑战好友 1v1 或八人吃鸡！" end
    if self.screen == "shop" and shop_vm then
        if shop_vm.team_size == 0 then return "提示：先点选或拖拽下方小动物入阵，空阵容无法出战。" end
        if #shop_vm.rewards > 0 then return "提示：升级奖励货位已解锁更高阶宠物，点击即可查看或购买！" end
        if shop_vm.gold >= 3 then return "提示：可将同名动物合并升星，或给主力喂食/冻结心仪货位。" end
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

local function new_battle_ctrl(self)
    return battle_ctrl_mod.new({
        speed = self.settings.default_speed, sound_enabled = self.settings.sound_enabled,
        screen_shake = self.settings.screen_shake, pet_index = self.pet_index,
    })
end

function client.new(opts)
    opts = opts or {}
    local catalog, art = opts.catalog or catalog_mod, opts.art or art_mod
    local pet_index = petpedia.build_index(catalog, art)
    local s_in = opts.settings or {}
    local speed = (s_in.default_speed == 1 or s_in.default_speed == 2 or s_in.default_speed == 3) and s_in.default_speed or 1
    local self = setmetatable({
        catalog = catalog, engine = opts.engine or engine_mod, art = art, pet_index = pet_index,
        player_id = opts.player_id or "player_1", player_name = opts.player_name or "我",
        next_seed = opts.seed or 7, auto_enter_settlement = opts.auto_enter_settlement ~= false,
        screen = "lobby", previous_screen = "lobby", settings_open = false, guide_open = false,
        settings = {
            sound_enabled = s_in.sound_enabled ~= false, screen_shake = s_in.screen_shake ~= false,
            default_speed = speed, beginner_tips = s_in.beginner_tips ~= false,
        },
        petpedia_state = {category = "all", tier = 0, search = "", page = 1, page_size = 12, selected_id = nil, selected_kind = nil},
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

function client:start_mode(mode, opts)
    opts = opts or {}
    local seed = opts.seed or self.next_seed
    local ses, reason = session_mod.create(mode, seed, opts.player_id or self.player_id, self.catalog, self.engine, opts)
    if not ses then return fail(self, reason, "不支持的游戏模式：" .. tostring(mode)) end
    self.next_seed = seed + 1
    self.session = ses
    self.last_settlement = nil
    self.shop_ctrl:reset_round()
    self.battle_ctrl = new_battle_ctrl(self)
    self.screen, self.previous_screen = "shop", "shop"
    self.settings_open, self.guide_open = false, false
    return true
end

function client:restart(opts)
    local mode = self.session and self.session.mode or "arena"
    local merged = {}
    if self.session and self.session.opts then
        for k, v in pairs(self.session.opts) do if k ~= "seed" then merged[k] = v end end
    end
    for k, v in pairs(opts or {}) do merged[k] = v end
    return self:start_mode(mode, merged)
end

function client:return_to_lobby() self.settings_open = false; self.screen = "lobby"; return true end
function client:can_continue() return self.session ~= nil and not session_mod.is_ended(self.session) end

function client:continue_match()
    if not self:can_continue() then return fail(self, "no_active_match", "当前没有可继续的对局。") end
    self.settings_open, self.guide_open = false, false
    local ses = self.session
    if ses.mode == "arena" then
        self.screen = ses.run.phase == "preparation" and "shop" or ses.run.phase == "battle" and "battle" or "settlement"
    else
        local snap = session_mod.room_snapshot(ses)
        if snap and snap.phase == "preparation" then self.screen = "shop"
        elseif self.battle_ctrl:has_battle() and not self.battle_ctrl.finished then self.screen = "battle"
        else self.screen = "settlement" end
    end
    return true
end

function client:open_petpedia(opts)
    if self.screen ~= "petpedia" then self.previous_screen = self.screen end
    self.settings_open, self.screen = false, "petpedia"
    if opts then self:set_petpedia_filter(opts) end
    return true
end

function client:close_petpedia()
    if self.screen == "petpedia" then self.screen = self.previous_screen or "lobby" end
    return true
end

function client:set_petpedia_filter(opts)
    opts = opts or {}
    local st, reset = self.petpedia_state, false
    if opts.category ~= nil and opts.category ~= st.category then st.category, reset = opts.category, true end
    if opts.tier ~= nil and opts.tier ~= st.tier then st.tier, reset = opts.tier, true end
    if opts.search ~= nil and opts.search ~= st.search then st.search, reset = opts.search, true end
    if opts.page_size ~= nil then st.page_size = math.max(1, math.tointeger(opts.page_size) or st.page_size) end
    if opts.page ~= nil then st.page = math.max(1, math.tointeger(opts.page) or 1)
    elseif reset then st.page = 1 end
    return true
end

function client:select_petpedia_item(id, kind)
    self.petpedia_state.selected_id, self.petpedia_state.selected_kind = id, kind
    return petpedia.get(id, kind, self.pet_index) ~= nil
end

function client:open_settings() self.settings_open = true; return true end
function client:close_settings() self.settings_open = false; return true end
function client:toggle_settings() self.settings_open = not self.settings_open; return self.settings_open end
function client:toggle_guide(open)
    self.guide_open = open == nil and (not self.guide_open) or (open == true)
    return self.guide_open
end

function client:update_settings(patch)
    if type(patch) ~= "table" then return fail(self, "invalid_settings", "设置参数无效。") end
    if patch.default_speed ~= nil then
        local sp = patch.default_speed
        if sp ~= 1 and sp ~= 2 and sp ~= 3 then return fail(self, "invalid_speed", "默认倍速只能设为 1x、2x 或 3x。") end
        self.settings.default_speed = sp
    end
    if patch.sound_enabled ~= nil then self.settings.sound_enabled = patch.sound_enabled == true end
    if patch.screen_shake ~= nil then self.settings.screen_shake = patch.screen_shake == true end
    if patch.beginner_tips ~= nil then self.settings.beginner_tips = patch.beginner_tips == true end
    self.battle_ctrl:set_options(self.settings)
    return true
end

function client:navigate(target)
    if target == "settings" then return self:open_settings() end
    if target == "petpedia" then return self:open_petpedia() end
    if target == "lobby" then return self:return_to_lobby() end
    if target == "shop" or target == "battle" or target == "settlement" then
        self.settings_open, self.screen = false, target
        return true
    end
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

local function load_room_round_result(self)
    local ses = self.session
    local snap = session_mod.room_snapshot(ses)
    local me = session_mod.find_seat(snap.seats, snap.seat) or {}
    ses.waiting_opponent = false
    if me.outcome == "bye" or not snap.battle then
        self.battle_ctrl = new_battle_ctrl(self)
        self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, me.outcome == "bye")
        self.screen = "settlement"
        return true, "bye"
    end
    local opp = session_mod.find_seat(snap.seats, me.opponent)
    local opp_label = opp and session_mod.seat_name(opp, snap.seat, self.player_name) or "对手"
    self.battle_ctrl:load(snap.battle.events, {
        mirror = snap.battle.right == snap.seat, round = snap.round,
        outcome = me.outcome, opponent_seat = me.opponent, opponent_label = opp_label,
    })
    self.screen = "battle"
    return true
end

function client:submit_turn()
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
        self.battle_ctrl:load(snap.battle.events, {
            round = snap.round, outcome = snap.battle.outcome, opponent_label = "镜像战队",
        })
        self.screen = "battle"
        return true
    end
    if session_mod.is_server_authoritative(ses) then
        local ok, reason = session_mod.submit_ready(ses)
        if not ok then return fail(self, reason) end
        return true, "waiting_opponent"
    end
    local snap = ses.room:snapshot(ses.player_id)
    local ok, reason = ses.room:request(ses.player_id, {
        round = snap.round, sequence = snap.next_sequence, action = "ready",
    })
    if not ok then return fail(self, reason) end
    if ses.room.phase == "preparation" then
        ses.waiting_opponent = true
        return true, "waiting_opponent"
    end
    return load_room_round_result(self)
end
client.start_battle = client.submit_turn

function client:enter_settlement()
    local ses = self.session
    if not ses then return fail(self, "wrong_phase") end
    if ses.mode == "arena" and ses.run.phase == "battle" then assert(ses.run:settle()) end
    self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false)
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
        ok, reason = session_mod.advance_round(ses)
        if not ok then return fail(self, reason) end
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
function client:report_online_error(msg)
    self.shop_ctrl:emit_feedback({kind = "error", reason = "replay_mismatch", text = msg or "联机校验异常。"})
    return true
end
function client:sync_server_state(kind)
    local ses = self.session
    if not ses or not session_mod.is_server_authoritative(ses) then return false end
    if kind == "rejected" then self.shop_ctrl:emit_feedback({kind = "error", reason = "action_rejected", text = "服务器已拒绝该操作，请以最新商店为准。"})
    elseif kind == "disconnected" then self.shop_ctrl:emit_feedback({kind = "error", reason = "disconnected", text = "连接已断开，等待重新同步…"}) end
    local snap = session_mod.room_snapshot(ses)
    if not snap then return false end
    ses.waiting_opponent = snap.phase == "preparation" and snap.ready == true
    if snap.phase == "preparation" then
        if ses.last_seen_round ~= snap.round then
            ses.last_seen_round = snap.round; self.shop_ctrl:reset_round(); self.last_settlement = nil
        end
        if self.screen ~= "lobby" and self.screen ~= "petpedia" then self.screen = "shop" end
    elseif snap.battle and ses.last_played_replay_round ~= snap.round then
        ses.last_played_replay_round = snap.round; load_room_round_result(self)
    elseif snap.phase == "settlement" or snap.phase == "ended" then
        self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false)
        if self.screen ~= "battle" and self.screen ~= "lobby" and self.screen ~= "petpedia" then self.screen = "settlement" end
    end
    return true
end
function client:apply_remote_snapshot(remote_snap)
    if not self.session or type(remote_snap) ~= "table" then return fail(self, "invalid_snapshot", "远程状态快照无效。") end
    self.session.remote_snapshot = remote_snap
    if remote_snap.phase == "preparation" then self.shop_ctrl:reset_round(); self.screen = "shop"
    elseif remote_snap.battle then load_room_round_result(self)
    elseif remote_snap.phase == "settlement" or remote_snap.phase == "ended" then
        self.last_settlement = session_mod.build_settlement(self.session, self.battle_ctrl, self.player_name, false)
        self.screen = "settlement"
    end
    return true
end

function client:view_model()
    local ses = self.session
    local shop_vm = ses and self.shop_ctrl:build_view_model(session_mod.shop_snapshot(ses)) or nil
    local hud, standings = session_mod.build_hud(ses, shop_vm, self.player_name)
    if hud then hud.beginner_tip = beginner_tip(self, shop_vm) end
    local ped_vm = petpedia.list(self.petpedia_state, self.pet_index)
    if self.petpedia_state.selected_id then
        ped_vm.selected = petpedia.build_tooltip({
            kind = "petpedia", id = self.petpedia_state.selected_id, entry_kind = self.petpedia_state.selected_kind,
        }, self.catalog, self.art, self.pet_index)
    end
    return {
        screen = self.screen, effective_screen = self.settings_open and "settings" or self.screen,
        active_overlay = self.settings_open and "settings" or (self.guide_open and "guide" or nil),
        settings_open = self.settings_open, guide_open = self.guide_open,
        settings = {
            sound_enabled = self.settings.sound_enabled, screen_shake = self.settings.screen_shake,
            default_speed = self.settings.default_speed, beginner_tips = self.settings.beginner_tips,
        },
        mode = ses and ses.mode or nil, can_continue = self:can_continue(),
        waiting_opponent = ses and ses.waiting_opponent == true or false,
        lobby = {
            modes = session_mod.MODES, can_continue = self:can_continue(),
            guide_steps = session_mod.GUIDE_STEPS, tip = beginner_tip(self, shop_vm),
            petpedia_total = ped_vm.counts.all,
        },
        hud = hud, shop = shop_vm, battle = self.battle_ctrl:view_model(),
        settlement = self.last_settlement, standings = standings, petpedia = ped_vm,
        ui_feedback_events = self.shop_ctrl:peek_feedback(), last_feedback = self.shop_ctrl.last_feedback,
    }
end

return client
