-- Unified Turtle Pack client state machine and ViewModel generator (5 screens + Overlays).
-- Business paths: "arena" (local), "solo_room" (local 1+7 AI), and optional "friend_duel" (compile-time switch).
-- Both arena and solo_room ALWAYS use the full 106-entry Turtle Pack catalog and are strictly isolated from multiplayer events.
local catalog_mod = require("autopets.turtle.catalog")
local board = require("autopets.turtle.board")
local engine_mod = require("autopets.turtle.engine")
local art_mod = require("autopets.art_turtle")
local petpedia = require("turtle_petpedia")
local battle_ctrl_mod = require("turtle_battle_controller")
local shop_ctrl_mod = require("turtle_shop_controller")
local session_mod = require("turtle_session_adapter")
local team_name = require("turtle_team_name")

local client = {}
client.__index = client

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
        return "选择模式即可开玩，返回大厅可保留当前对局"
    end
    if self.screen == "shop" and shop_vm then
        if shop_vm.team_size == 0 then
            if shop_vm.round == 1 and shop_vm.gold == 0 and self.coach and self.coach.skipped
                and self.session and session_mod.is_solo_mode(self.session.mode) then
                return nil
            end
            return "点选宠物后点草坪空位，或拖宠物上阵。"
        end
        if #shop_vm.rewards > 0 then return "升级奖励货位已解锁更高阶宠物，点击即可查看或购买。" end
        if shop_vm.gold >= 3 then return "同名动物叠放可合并升星，也可给主力喂食或冻结货位。" end
        return "金币不足购买时可刷新或冻结商品，准备好即可点击出战。"
    end
    if self.screen == "battle" then return "战斗中可随时切换倍速、暂停步进或直接跳过。" end
    return nil
end

local function affordable_pet_targets(shop_vm)
    local gold = (shop_vm and shop_vm.gold) or 0
    local indices, has_reward = {}, false
    for i, o in ipairs((shop_vm and shop_vm.pets) or {}) do
        if o and not o.empty and o.id ~= nil and (o.cost or 3) <= gold then
            indices[#indices + 1] = i
        end
    end
    for _, r in ipairs((shop_vm and shop_vm.rewards) or {}) do
        if r and not r.empty and r.id ~= nil and (r.cost or 0) <= gold then
            has_reward = true; break
        end
    end
    return indices, has_reward
end

local function legal_affordable_food_indices(shop_vm)
    local gold = (shop_vm and shop_vm.gold) or 0
    local team_size = (shop_vm and shop_vm.team_size) or 0
    local indices = {}
    for i, f in ipairs((shop_vm and shop_vm.foods) or {}) do
        if f and not f.empty and f.id ~= nil and (f.cost or 3) <= gold then
            -- Never trap coach on sleeping_pill when team only has 1 pet, or on targeted food with empty team.
            if f.id == "canned_food" then
                indices[#indices + 1] = i
            elseif f.id == "sleeping_pill" then
                if team_size >= 2 then indices[#indices + 1] = i end
            elseif team_size >= 1 then
                indices[#indices + 1] = i
            end
        end
    end
    return indices
end

local function has_index(list, idx)
    for i = 1, #list do if list[i] == idx then return true end end
    return false
end

local function team_slot_indices(shop_vm, want_occupied)
    local out = {}
    for i, slot in ipairs((shop_vm and shop_vm.team_slots) or {}) do
        local occ = slot ~= nil and not slot.empty
        if occ == want_occupied then out[#out + 1] = i end
    end
    return out
end

local function build_coach_vm(self, shop_vm)
    local c = self.coach
    if not c or self.settings.beginner_tips ~= true or not c.active or c.skipped or c.completed then
        return {active = false, step = 0, total = 3, can_skip = false, completed = c and c.completed == true or false, skipped = c and c.skipped == true or false}
    end
    local round = (shop_vm and shop_vm.round) or (self.battle_ctrl and self.battle_ctrl.round) or 1
    if round > 1 then
        return {active = false, step = 0, total = 3, can_skip = false, completed = c.completed == true, skipped = c.skipped == true}
    end
    if self.screen == "shop" and shop_vm then
        local sel = shop_vm.selection
        if (shop_vm.team_size or 0) == 0 then
            local pet_idxs, has_rw = affordable_pet_targets(shop_vm)
            if #pet_idxs > 0 or has_rw then
                local sel_ok = sel and (
                    (sel.kind == "pet" and has_index(pet_idxs, sel.index))
                    or (sel.kind == "reward" and has_rw)
                )
                if sel_ok then
                    return {
                        active = true, step = 1, total = 3, target_kind = "team_empty",
                        target_indices = team_slot_indices(shop_vm, false), substate = "selected", can_skip = true,
                        text = "引导 1/3：点上方高亮石台放上动物",
                    }
                end
                return {
                    active = true, step = 1, total = 3, target_kind = "offer",
                    target_indices = pet_idxs, target_reward = has_rw, substate = "idle", can_skip = true,
                    text = "引导 1/3：点选或拖下方动物上阵",
                    drag_hint = "引导 1/3：拖到上方高亮石台松手上阵",
                }
            end
            if shop_vm.can_reroll then
                return {
                    active = true, step = 3, total = 3, target_kind = "reroll", substate = "reroll", can_skip = true,
                    text = "引导 3/3：点左下「刷新」招宠再出战",
                }
            end
            return {
                active = true, step = 3, total = 3, target_kind = "none", substate = "no_gold", can_skip = true,
                text = "引导 3/3：金币不足，可跳过或重开",
            }
        end
        local food_idxs = legal_affordable_food_indices(shop_vm)
        if not c.fed and #food_idxs > 0 then
            if c.pending_feed then
                return {
                    active = true, step = 2, total = 3, target_kind = "pending", substate = "pending", can_skip = true,
                    text = "引导 2/3：正在确认喂食，请稍候…",
                }
            end
            if sel and sel.kind == "food" and has_index(food_idxs, sel.index) then
                local fo = shop_vm.foods and shop_vm.foods[sel.index]
                if fo and fo.auto_target then
                    return {
                        active = true, step = 2, total = 3, target_kind = "food_self",
                        target_indices = {sel.index}, substate = "selected_auto", can_skip = true,
                        text = "引导 2/3：再点该食物或拖到场中使用",
                    }
                end
                return {
                    active = true, step = 2, total = 3, target_kind = "team_ally",
                    target_indices = team_slot_indices(shop_vm, true), substate = "selected", can_skip = true,
                    text = "引导 2/3：点上方高亮友军完成喂食",
                }
            end
            return {
                active = true, step = 2, total = 3, target_kind = "food",
                target_indices = food_idxs, substate = "idle", can_skip = true,
                text = "引导 2/3：点选或拖食物喂给友军",
                drag_hint = "引导 2/3：拖到上方友军身上松手喂食",
            }
        end
        if (self.session and self.session.waiting_opponent == true) or self:room_battle_starting() then
            return {
                active = true, step = 3, total = 3, target_kind = "waiting", substate = "waiting", can_skip = true,
                text = "引导 3/3：已就绪，等待对手进入首战",
            }
        end
        return {
            active = true, step = 3, total = 3, target_kind = "battle", substate = "ready", can_skip = true,
            text = "引导 3/3：点右侧「结束回合」开始首战",
        }
    end
    if self.screen == "battle" then
        return {
            active = true, step = 3, total = 3, target_kind = "battle_watch", substate = "watch", can_skip = false,
            text = "引导 3/3：自动战斗中，可调倍速或跳过",
        }
    end
    return {active = false, step = 0, total = 3, can_skip = false, completed = c.completed == true, skipped = c.skipped == true}
end

local function fail(self, reason, custom_msg)
    local msg = custom_msg or shop_ctrl_mod.error_message(reason)
    self.shop_ctrl:emit_feedback({kind = "error", reason = reason, text = msg})
    return nil, reason, msg
end
local function has_blocking_battle_overlay(self)
    return self.confirm_lobby_open == true or self.settings_open == true
        or self.guide_open == true or self.exit_open == true or self.confirm_abandon ~= nil
end
local function sync_battle_modal_pause(self)
    if self.screen ~= "battle" or not (self.battle_ctrl and self.battle_ctrl:has_battle()) then return end
    if has_blocking_battle_overlay(self) then
        self.battle_ctrl:save_playback_state()
    else
        self.battle_ctrl:restore_playback_state()
    end
end
local function clear_overlays(self)
    self.settings_open, self.settings_more, self.guide_open, self.exit_open, self.confirm_lobby_open, self.mode_intro_open = false, false, false, false, false, nil
    self.confirm_abandon, self.battle_menu_open = nil, false
end
local function new_battle_ctrl(self, keep_speed)
    return assert(battle_ctrl_mod.new({
        speed = keep_speed and self.battle_ctrl.speed or self.settings.default_speed, sound_enabled = self.settings.sound_enabled,
        screen_shake = self.settings.screen_shake, reduce_flash = self.settings.reduce_flash,
        pet_index = self.pet_index,
    }))
end
local function new_shop_ctrl(self)
    local shop = assert(shop_ctrl_mod.new({catalog = self.catalog, art = self.art, pet_index = self.pet_index}))
    if self.shop_ctrl then shop.feedback_seq = self.shop_ctrl.feedback_seq end
    return shop
end

function client.new(opts)
    opts = opts or {}
    local catalog, art = opts.catalog or catalog_mod, opts.art or art_mod
    local friend_duel
    if opts.friend_duel ~= nil then
        friend_duel = opts.friend_duel == true
    elseif opts.formal ~= nil then
        friend_duel = opts.formal ~= true
    else
        friend_duel = true
    end
    -- Always index the full 106-entry Turtle Pack catalog (never downgrade to 18-pet subset).
    local pet_index, s_in = petpedia.build_index(catalog, art, false), opts.settings or {}
    local speed = (s_in.default_speed == 1 or s_in.default_speed == 2 or s_in.default_speed == 3) and s_in.default_speed or 1
    local amode = normalize_audio_mode(s_in)
    local reduce_flash = s_in.reduce_flash
    if reduce_flash ~= nil then reduce_flash = reduce_flash == true end
    local self = setmetatable({
        catalog = catalog, engine = opts.engine or engine_mod, art = art, pet_index = pet_index,
        friend_duel = friend_duel,
        player_id = opts.player_id or "player_1", player_name = opts.player_name or "我",
        next_seed = opts.seed or 7, auto_enter_settlement = opts.auto_enter_settlement ~= false,
        screen = "lobby", previous_screen = "lobby",
        settings_open = false, settings_more = false, guide_open = false, exit_open = false, confirm_lobby_open = false, battle_menu_open = false,
        seen_mode_intros = {arena = false, solo_room = false, friend_duel = false}, mode_intro_open = nil,
        coach = {active = false, completed = false, skipped = false, fed = false, pending_feed = nil},
        settings = {
            audio_mode = amode, sound_enabled = amode ~= "mute", bgm_enabled = amode == "all",
            screen_shake = s_in.screen_shake ~= false, reduce_flash = reduce_flash,
            default_speed = speed, beginner_tips = s_in.beginner_tips ~= false,
        },
        petpedia_state = {category = "all", tier = nil, search = "", page = 1, page_size = petpedia.PAGE_SIZE, level = 1},
        session = nil, last_settlement = nil, match_revision = 0,
        completed_battles = 0, play_seconds = 0, is_replaying_battle = false, last_completed_run = nil,
    }, client)
    -- BEGIN SOLO SINGLE ROOT
    if opts.solo_compendium then
        self.compendium_index = petpedia.buildCompendiumIndex(pet_index.all)
        self.petpedia_state = petpedia.newCompendiumState(self.compendium_index)
    end
    -- END SOLO SINGLE ROOT
    self.battle_ctrl = new_battle_ctrl(self)
    self.shop_ctrl = new_shop_ctrl(self)
    self.backend = {
        get_shop_snapshot = function(for_view) return session_mod.shop_snapshot(self.session, for_view) end,
        apply_shop_action = function(action, cmd)
            local is_srv = session_mod.is_server_authoritative(self.session)
            local pre_snap = is_srv and session_mod.room_snapshot(self.session) or nil
            local ok, r1, r2 = session_mod.apply_shop(self.session, action, cmd)
            if ok and action == "feed" and self.coach and self.coach.active then
                if is_srv then
                    if pre_snap and (pre_snap.round or 1) == 1 then
                        self.coach.pending_feed = {round = pre_snap.round or 1, sequence = pre_snap.next_sequence or 0}
                    end
                else
                    self.coach.fed = true
                end
            end
            return ok, r1, r2
        end,
        is_server_authoritative = function() return session_mod.is_server_authoritative(self.session) end,
    }
    self.ready = true
    return self
end

function client:is_solo_session()
    return self.session ~= nil and session_mod.is_solo_mode(self.session.mode)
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

local function completed_settlement_round(self)
    local settlement = self.last_settlement
    if settlement and not settlement.waiting_for_shop then return settlement.round end
end

local function has_unsettled_solo_battle(self)
    local ses, battle = self.session, self.battle_ctrl
    if not ses or not battle:has_battle() or completed_settlement_round(self) == battle.round then return false end
    if ses.mode == "arena" then return ses.run.phase == "battle" end
    return ses.mode == "solo_room" and ses.room.round == battle.round
end

function client:start_mode(mode, opts)
    if not self.ready or self.transitioning then return nil, "action_in_progress" end
    if mode == "friend_duel" and not self.friend_duel then
        return nil, "mode_unavailable", "当前版本未开放好友 1v1。"
    end
    opts = opts or {}
    self.transitioning = true
    local ok, next_match, reason = pcall(function()
        local seed = opts.seed or self.next_seed
        local ses, rejected = session_mod.create(mode, seed, opts.player_id or self.player_id, self.catalog, self.engine, opts)
        if not ses then return nil, rejected end
        if session_mod.is_server_authoritative(ses) then capture_name_scope(ses, session_mod.room_snapshot(ses)) end
        local coach
        if self.coach then
            local completed, skipped = self.coach.completed, self.coach.skipped
            coach = {completed = completed, skipped = skipped, fed = false,
                active = self.settings.beginner_tips ~= false and not completed and not skipped}
        end
        return {session = ses, next_seed = seed + 1, coach = coach,
            shop_ctrl = new_shop_ctrl(self), battle_ctrl = new_battle_ctrl(self)}
    end)
    self.transitioning = false
    if not ok or not next_match then
        return nil, (ok and reason) or "mode_start_failed", "暂时无法开始对局，请重试。"
    end

    self.next_seed, self.session = next_match.next_seed, next_match.session
    self.shop_ctrl, self.battle_ctrl, self.coach = next_match.shop_ctrl, next_match.battle_ctrl, next_match.coach
    self.match_revision = self.match_revision + 1
    self.last_settlement, self.last_completed_run, self.is_replaying_battle = nil, nil, false
    self.screen, self.previous_screen = "shop", "shop"
    clear_overlays(self)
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
function client:return_to_lobby()
    if self.screen == "battle" then self.battle_ctrl:restore_playback_state() end
    clear_overlays(self); self.shop_ctrl:reset(); self.screen = "lobby"; return true
end
function client:can_continue()
    -- The local Room applies elimination before the client presents the original battle result.
    if self.session and self.session.mode == "solo_room" and has_unsettled_solo_battle(self) then return true end
    return session_mod.can_resume(self.session)
end
function client:can_select_solo_mode()
    return self.ready == true and not self.transitioning and self.screen == "lobby"
        and not (self.confirm_abandon or self.settings_open or self.guide_open or self.exit_open)
end
function client:solo_mode_action(mode)
    if not session_mod.is_solo_mode(mode) or not self:can_select_solo_mode() then return end
    if not self:can_continue() then return "start" end
    return self.session.mode == mode and "resume" or "confirm"
end
function client:record_play_time(dt)
    local delta = tonumber(dt) or 0
    if delta > 0 then self.play_seconds = (self.play_seconds or 0) + delta end
    return self.play_seconds
end
function client:exit_qualification(rules_override)
    return session_mod.evaluate_exit_qualification(self, rules_override)
end
function client:open_abandon(target, fill)
    if not self.ready or self.transitioning or self.confirm_abandon then return false end
    if not self.friend_duel then
        if not self:can_continue() or has_blocking_battle_overlay(self) or self:team_name_picker() then return false end
        if target and self:solo_mode_action(target) ~= "confirm" then return false end
        if not target and self.screen ~= "shop"
            and self.screen ~= "battle" and self.screen ~= "settlement" then return false end
    else clear_overlays(self) end
    self.confirm_abandon = {target = target, fill = fill == true,
        revision = self.match_revision, screen = self.screen}
    -- update() already stops playback while the prompt is open, preserving the player's pause state.
    return true
end
function client:close_abandon() self.confirm_abandon = nil; return true end
function client:abandon_match()
    if not self.ready or self.transitioning then return nil, "action_in_progress" end
    self.transitioning = true
    local ok, shop, battle = pcall(function()
        return new_shop_ctrl(self), new_battle_ctrl(self)
    end)
    self.transitioning = false
    if not ok then return nil, "mode_start_failed", "暂时无法放弃对局，请重试。" end
    self.shop_ctrl, self.battle_ctrl = shop, battle
    self.session, self.last_settlement, self.last_completed_run, self.is_replaying_battle = nil, nil, nil, false
    self.match_revision = self.match_revision + 1
    if self.coach then
        self.coach.active, self.coach.fed, self.coach.pending_feed = false, false, nil
    end
    self.screen, self.previous_screen = "lobby", "lobby"
    clear_overlays(self)
    return true
end

function client:confirm_solo_abandon(intent)
    if not self.ready or self.transitioning then return nil, "action_in_progress" end
    if not intent or self.confirm_abandon ~= intent then return nil, "stale_confirmation" end
    if intent.revision ~= self.match_revision or intent.screen ~= self.screen or not self:can_continue() then
        self:close_abandon()
        return nil, "stale_confirmation"
    end
    local ok, reason, msg
    if intent.target then
        ok, reason, msg = self:start_mode(intent.target)
    else
        ok, reason, msg = self:abandon_match()
    end
    if not ok then self:close_abandon() end
    return ok, reason, msg
end

function client:continue_match()
    if not self.ready or self.transitioning then return nil, "action_in_progress" end
    if not self:can_continue() then return fail(self, "no_active_match", "当前没有可继续的对局。") end
    clear_overlays(self)
    local ses = self.session
    local watching = self.battle_ctrl:has_battle() and not self.battle_ctrl.finished
    if has_unsettled_solo_battle(self) or (watching and self.is_replaying_battle) then
        self.screen = "battle"
    elseif ses.mode == "arena" then
        self.screen = ses.run.phase == "preparation" and "shop" or ses.run.phase == "battle" and "battle" or "settlement"
    else
        local snap = session_mod.room_snapshot(ses)
        local settled_round = completed_settlement_round(self)
        local pending_settlement = ses.mode == "solo_room" and settled_round and (ses.ack_settlement_round or 0) < settled_round
        self.screen = watching and "battle"
            or pending_settlement and "settlement"
            or (snap and snap.active ~= false and (snap.phase == "preparation" or snap.phase == "battle")) and "shop" or "settlement"
    end
    return true
end
function client:open_petpedia(opts)
    -- BEGIN SOLO SINGLE ROOT
    if self.compendium_index then
        self.petpedia_state = petpedia.newCompendiumState(self.compendium_index)
        opts = nil
    end
    -- END SOLO SINGLE ROOT
    if self.screen ~= "petpedia" then self.previous_screen = self.screen end
    clear_overlays(self); self.shop_ctrl:reset(); self.screen = "petpedia"
    if opts then self:set_petpedia_filter(opts) end
    return true
end
function client:close_petpedia()
    if self.screen == "petpedia" then self.screen = self.previous_screen or "lobby" end; return true
end
function client:set_petpedia_filter(opts)
    -- BEGIN SOLO SINGLE ROOT
    if self.compendium_index then return false end
    -- END SOLO SINGLE ROOT
    opts = opts or {}
    local st, reset = self.petpedia_state, false
    local previous_page, previous_size = st.page, st.page_size
    -- BEGIN SOLO SINGLE ROOT
    if opts.tier_rows ~= nil then st.tier_rows = opts.tier_rows end
    -- END SOLO SINGLE ROOT
    if opts.category ~= nil and opts.category ~= st.category then st.category, reset = opts.category, true end
    if opts.clear_tier == true or opts.tier == "all" or opts.tier == -1 then
        if st.tier ~= nil then st.tier, reset = nil, true end
    elseif opts.tier ~= nil then
        local t = opts.tier == "none" and 0 or opts.tier
        if t ~= st.tier then st.tier, reset = t, true end
    end
    if opts.search ~= nil and opts.search ~= st.search then st.search, reset = opts.search, true end
    if opts.page_size ~= nil then st.page_size = math.max(1, math.min(petpedia.PAGE_SIZE, math.tointeger(opts.page_size) or st.page_size)) end
    if opts.page ~= nil then st.page = math.max(1, math.tointeger(opts.page) or 1) elseif reset then st.page = 1 end
    if reset or st.page ~= previous_page or st.page_size ~= previous_size then
        st.selected_id, st.selected_kind, st.level = nil, nil, 1
    end
    local level = math.tointeger(opts.level)
    if level and level >= 1 and level <= 3 then st.level = level end
    return true
end
function client:select_petpedia_item(id, kind)
    local entry = petpedia.get(id, kind, self.pet_index)
    local st = self.petpedia_state
    -- BEGIN SOLO SINGLE ROOT
    if self.compendium_index then
        return entry ~= nil and petpedia.selectEntry(self.compendium_index, st, petpedia.compendiumEntryId(entry))
    end
    -- END SOLO SINGLE ROOT
    if st.selected_id ~= id or st.selected_kind ~= kind then st.level = 1 end
    st.selected_id, st.selected_kind = id, kind
    return entry ~= nil
end

-- BEGIN SOLO SINGLE ROOT
function client:select_compendium_section(section)
    if self.screen ~= "petpedia" or not self.compendium_index then return false end
    return petpedia.selectSection(self.compendium_index, self.petpedia_state, section)
end

function client:select_compendium_slot(group, slot)
    if self.screen ~= "petpedia" or not self.compendium_index then return false end
    local index, state = self.compendium_index, self.petpedia_state
    local slice = petpedia.getSectionSlice(index, state)
    local food = group == "food" and slice.foods[slot]
    local entry = food and food.entry or (group == "pet" and slice.pets[slot])
    return entry and petpedia.selectEntry(index, state, petpedia.compendiumEntryId(entry)) or false
end
-- END SOLO SINGLE ROOT
local function toggle_flag(self, field, open)
    local next_on = open == nil and (not self[field]) or (open == true)
    if next_on then clear_overlays(self) end
    self[field] = next_on
    sync_battle_modal_pause(self)
    return next_on
end
function client:open_settings()
    clear_overlays(self); self.settings_open = true; self.settings_more = false
    sync_battle_modal_pause(self); return true
end
function client:close_settings()
    self.settings_open = false; self.settings_more = false
    sync_battle_modal_pause(self); return true
end
function client:toggle_settings() return toggle_flag(self, "settings_open", nil) end
function client:toggle_settings_more(open)
    if not self.settings_open then return false end
    self.settings_more = open == nil and (not self.settings_more) or (open == true)
    return self.settings_more
end
function client:toggle_guide(open) return toggle_flag(self, "guide_open", open) end
function client:toggle_exit(open) return toggle_flag(self, "exit_open", open) end
function client:toggle_confirm_lobby(open) return toggle_flag(self, "confirm_lobby_open", open) end
function client:toggle_battle_menu(open)
    local in_match = self.screen == "battle" or (not self.friend_duel and self:can_continue()
        and (self.screen == "shop" or self.screen == "settlement"))
    if not in_match or has_blocking_battle_overlay(self) or self:team_name_picker() then
        self.battle_menu_open = false
        return false
    end
    self.battle_menu_open = open == nil and (not self.battle_menu_open) or (open == true)
    return self.battle_menu_open
end
function client:close_mode_intro() self.mode_intro_open = nil; return true end
function client:skip_coach()
    if self.coach then self.coach.skipped = true; self.coach.active = false; self.coach.pending_feed = nil end
    return true
end
function client:replay_coach()
    self.settings.beginner_tips = true
    self.coach = {active = true, completed = false, skipped = false, fed = false, pending_feed = nil}
    return true
end
local function apply_playback_settings(self, speed)
    local settings = self.settings
    settings.default_speed = speed or settings.default_speed
    -- Audio, flash and coach toggles must preserve the current match speed.
    self.battle_ctrl:set_options({default_speed = speed, sound_enabled = settings.sound_enabled,
        screen_shake = settings.screen_shake, reduce_flash = settings.reduce_flash})
end
function client:update_settings(patch)
    if type(patch) ~= "table" then return fail(self, "invalid_settings", "设置参数无效。") end
    local sp = patch.default_speed
    if sp ~= nil and sp ~= 1 and sp ~= 2 and sp ~= 3 then return fail(self, "invalid_speed", "默认倍速只能设为 1x、2x 或 3x。") end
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
    if patch.reduce_flash ~= nil then self.settings.reduce_flash = patch.reduce_flash == true end
    if patch.beginner_tips ~= nil then
        self.settings.beginner_tips = patch.beginner_tips == true
        if not self.settings.beginner_tips then
            self.mode_intro_open = nil
            if self.coach then self.coach.active = false; self.coach.pending_feed = nil end
        elseif self.coach then
            self.coach.skipped = false
            self.coach.completed = false
            self.coach.fed = false
            self.coach.pending_feed = nil
            self.coach.active = true
        end
    end
    apply_playback_settings(self, sp); return true
end
function client:navigate(target)
    if target == "settings" then return self:open_settings() end
    if target == "petpedia" then return self:open_petpedia() end
    if target == "lobby" then return self:return_to_lobby() end
    if target == "shop" or target == "battle" or target == "settlement" then
        clear_overlays(self)
        if target ~= "shop" then self.shop_ctrl:reset() end
        self.screen = target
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
function client:select_shop_slot(kind, i) return self.shop_ctrl:select(session_mod.shop_snapshot(self.session, true), kind, i) end
function client:set_shop_hover(kind, i) return self.shop_ctrl:set_hover(session_mod.shop_snapshot(self.session, true), kind, i) end
function client:clear_shop_hover(kind, i) return self.shop_ctrl:clear_hover(kind, i) end
function client:clear_selection() self.shop_ctrl:reset(); return true end
function client:clear_last_feedback() self.shop_ctrl:clear_last_feedback(); return true end
function client:click_shop_slot(kind, i, opts) return self.shop_ctrl:click_slot(self.backend, kind, i, opts) end
function client:drop_shop_item(sk, si, dk, di, opts) return self.shop_ctrl:drop(self.backend, sk, si, dk, di, opts) end
function client:drain_feedback() return self.shop_ctrl:drain_feedback() end
function client:peek_feedback() return self.shop_ctrl:peek_feedback() end

local function capture_duel_post(hud, snap)
    local scope = hud and hud.duel_scope
    if not scope or not snap or snap.match_id ~= scope.match_id or snap.seat ~= scope.seat then return end
    local post = hud.post
    if post.player.lives ~= nil and post.enemy.lives ~= nil then return end

    local lives, opponent_lives
    local successor = snap.round == hud.round + 1
    -- The server only changes lives when it increments the settlement count.
    if snap.settlements == hud.round and (snap.round == hud.round or successor) then
        lives, opponent_lives = snap.lives, snap.opponent_lives
    elseif successor and snap.settlements == snap.round then
        lives, opponent_lives = snap.pre_lives, snap.pre_opponent_lives
    end
    post.player.lives = post.player.lives or lives
    post.enemy.lives = post.enemy.lives or opponent_lives
    post.enemy.lives_unknown = post.enemy.lives == nil
end

local function build_room_hud_snapshot(self, ses, snap, pre_snap, battle_round, me, opp, opp_label)
    local max_lives = session_mod.max_lives(ses)
    local is_srv_duel = ses.mode == "friend_duel" and session_mod.is_server_authoritative(ses)
    local my_name = team_name.label(ses.prefixId, ses.suffixId) or "我方阵容"
    local pre_me = pre_snap and session_mod.find_seat(pre_snap.seats, pre_snap.seat or snap.seat) or nil
    local pre_opp = (pre_snap and me.opponent) and session_mod.find_seat(pre_snap.seats, me.opponent) or nil

    local post_my_wins, my_wins_unk = session_mod.own_wins(ses, snap, me.wins or 0)
    local pre_my_wins = my_wins_unk and 0 or (pre_me and pre_me.wins or post_my_wins)
    local post_my_lives = (me.lives ~= nil) and me.lives or (snap.lives or 0)
    local pre_my_lives = (pre_me and pre_me.lives) or snap.pre_lives or post_my_lives

    local post_opp_lives = (opp and opp.lives) or snap.opponent_lives
    local pre_opp_lives = (pre_opp and pre_opp.lives) or snap.pre_opponent_lives or post_opp_lives
    local opp_wins_unk = is_srv_duel or (opp == nil)
    local post_opp_wins = opp_wins_unk and 0 or (opp and opp.wins or 0)
    local pre_opp_wins = opp_wins_unk and 0 or (pre_opp and pre_opp.wins or post_opp_wins)
    local duel_scope
    if is_srv_duel then
        duel_scope = {match_id = snap.match_id, seat = snap.seat}
        if snap.round ~= battle_round then pre_my_lives, pre_opp_lives = nil, nil end
        post_my_lives, post_opp_lives = nil, nil
    end

    local hud = {
        mode = ses.mode,
        round = battle_round or snap.round or 1,
        duel_scope = duel_scope,
        pre = {
            player = {
                name = my_name, round = battle_round or snap.round or 1,
                lives = pre_my_lives, max_lives = max_lives,
                wins = pre_my_wins, wins_unknown = my_wins_unk == true,
            },
            enemy = {
                name = opp_label or "对手", round = battle_round or snap.round or 1,
                lives = pre_opp_lives, max_lives = max_lives, lives_unknown = pre_opp_lives == nil,
                wins = pre_opp_wins, wins_unknown = opp_wins_unk == true,
            },
        },
        post = {
            player = {
                name = my_name, round = battle_round or snap.round or 1,
                lives = post_my_lives, max_lives = max_lives,
                wins = post_my_wins, wins_unknown = my_wins_unk == true,
            },
            enemy = {
                name = opp_label or "对手", round = battle_round or snap.round or 1,
                lives = post_opp_lives, max_lives = max_lives, lives_unknown = post_opp_lives == nil,
                wins = post_opp_wins, wins_unknown = opp_wins_unk == true,
            },
        },
    }
    capture_duel_post(hud, snap)
    return hud
end

local function load_room_round_result(self, keep_screen, round_hint, pre_snap)
    local ses = self.session
    local snap = (round_hint and session_mod.round_snapshot(ses, round_hint)) or session_mod.room_snapshot(ses)
    local replay = (round_hint and session_mod.replay_for_round(ses, round_hint)) or (snap and snap.battle)
    local me = session_mod.find_seat(snap and snap.seats, snap and snap.seat) or {}
    ses.waiting_opponent = false
    if me.outcome == "bye" or not replay then
        self.battle_ctrl = new_battle_ctrl(self, me.outcome == "bye")
        self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, me.outcome == "bye", snap and snap.round)
        if not self.is_replaying_battle and self.coach and self.coach.active then
            self.coach.completed = true; self.coach.active = false; self.coach.pending_feed = nil
        end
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
    local hud_snapshot = build_room_hud_snapshot(self, ses, snap, pre_snap, battle_round, me, opp, opp_label)
    self.battle_ctrl:load(replay.events, {
        mirror = mirrored, round = battle_round,
        outcome = (snap.round == battle_round and me.outcome) or replay_out,
        opponent_seat = me.opponent, opponent_label = opp_label,
        hud_snapshot = hud_snapshot,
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
    if self.screen ~= "shop" or not ses or session_mod.is_solo_mode(ses.mode)
        or not session_mod.is_server_authoritative(ses) then return false end
    local bridge = ses.online_bridge
    if not bridge or not bridge.is_connected() or bridge.is_disconnected() then return false end
    local snap = bridge.room_snapshot()
    if not snap or snap.mode ~= ses.mode or not snap.active
        or (ses.match_id and snap.match_id ~= ses.match_id) then return false end
    return snap.phase == "battle" or (snap.phase == "preparation"
        and (snap.ready == true or ses.waiting_opponent == true)
        and type(snap.remaining) == "number" and snap.remaining <= 0)
end

function client:room_battle_input_blocked()
    local ses = self.session
    if self.screen ~= "shop" or not ses then return true end
    if session_mod.is_solo_mode(ses.mode) then return false end
    if ses.online_bridge and ses.online_bridge.is_disconnected() then return true end
    return self:room_battle_starting()
end

function client:request_battle(can_open_name)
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
        and board.count(shop.team or {}) > 0 and (not snap or snap.active ~= false) then
        if can_open_name and not can_open_name() then return false end
        ses.name_picker = team_name.choices(ses.seed)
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

function client:discard_unpainted_team_name()
    local ses = self.session
    local picker = self:team_name_picker()
    if not ses or not picker or picker.submission or name_ready_pending(ses, picker) then return false end
    ses.name_picker = nil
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

local function record_settlement_progress(self, ses, settlement)
    if not (ses and type(settlement) == "table") then return end
    if not self.is_replaying_battle then
        if settlement.bye ~= true and not ses.completed_run_recorded then
            local round = tonumber(settlement.round) or 0
            if round > 0 and (ses.last_counted_battle_round or 0) < round then
                ses.last_counted_battle_round = round
                self.completed_battles = (self.completed_battles or 0) + 1
            end
        end
        if self.coach and self.coach.active then
            self.coach.completed = true
            self.coach.active = false
            self.coach.pending_feed = nil
        end
        if settlement.ended == true and not ses.completed_run_recorded then
            ses.completed_run_recorded = true
            ses.eliminated_round = ses.eliminated_round or settlement.round
            local victory = settlement.victory == true
            self.last_completed_run = {
                mode = settlement.mode or ses.mode,
                outcome_code = victory and 1 or 2,
                wins = tonumber(settlement.wins) or 0,
                rounds = tonumber(ses.eliminated_round or settlement.round) or 0,
                placement = tonumber(settlement.place) or (victory and 1 or 0),
            }
        end
    end
end

local function build_arena_hud_snapshot(self, ses, snap)
    local pre_lives = snap.lives or 0
    local pre_wins = snap.wins or 0
    local round = snap.round or 1
    local outcome = snap.battle and snap.battle.outcome or "draw"
    local damage = (ses.run and ses.run.damage_mode == "classic") and math.min(3, (round + 1) // 2) or 1
    local post_wins = pre_wins + (outcome == "win" and 1 or 0)
    local post_lives = outcome == "loss" and math.max(0, pre_lives - damage) or pre_lives
    local my_name = team_name.label(ses.prefixId, ses.suffixId) or "我方阵容"
    local enemy_side = {
        name = "镜像战队", round = round,
        lives = nil, max_lives = 0, lives_unknown = true,
        wins = nil, wins_unknown = true,
    }
    return {
        mode = "arena",
        round = round,
        pre = {
            player = {name = my_name, round = round, lives = pre_lives, max_lives = 5, wins = pre_wins, max_wins = 10, wins_unknown = false},
            enemy = enemy_side,
        },
        post = {
            player = {name = my_name, round = round, lives = post_lives, max_lives = 5, wins = post_wins, max_wins = 10, wins_unknown = false},
            enemy = enemy_side,
        },
    }
end

function client:submit_turn(ready_request)
    local ses = self.session
    if not ses then return fail(self, "wrong_phase") end
    local shop_snap = session_mod.shop_snapshot(ses)
    if not shop_snap or board.count(shop_snap.team or {}) == 0 then return fail(self, "empty_team") end
    if ses.mode == "arena" then
        local ok, reason = ses.run:submit()
        if not ok then return fail(self, reason) end
        self.shop_ctrl:reset()
        local snap = ses.run:snapshot()
        ses.lineup_snapshot = session_mod.capture_lineup_snapshot(snap.shop or shop_snap)
        if ses.ghost_pool and snap.shop and snap.shop.team and board.count(snap.shop.team) > 0 then
            pcall(ses.ghost_pool.submit, ses.ghost_pool, snap.round, snap.shop.team, {player_id = ses.player_id})
        end
        self.is_replaying_battle = false
        self.battle_ctrl:load(snap.battle.events, {
            round = snap.round, outcome = snap.battle.outcome, opponent_label = "镜像战队",
            hud_snapshot = build_arena_hud_snapshot(self, ses, snap),
        })
        self.screen = "battle"; return true
    end
    if session_mod.is_server_authoritative(ses) then
        local ok, reason = session_mod.submit_ready(ses, ready_request)
        if not ok then return fail(self, reason) end
        ses.lineup_snapshot = session_mod.capture_lineup_snapshot(shop_snap)
        self.shop_ctrl:reset()
        return true, "waiting_opponent"
    end
    -- Local solo_room (1+7 AI) and offline friend_duel: capture pre-battle snapshot BEFORE ready settles!
    local pre_snap = ses.room:snapshot(ses.player_id)
    local ok, reason = ses.room:request(ses.player_id, {round = pre_snap.round, sequence = pre_snap.next_sequence, action = "ready"})
    if not ok then return fail(self, reason) end
    ses.lineup_snapshot = session_mod.capture_lineup_snapshot(session_mod.shop_snapshot(ses) or pre_snap.shop or shop_snap)
    self.shop_ctrl:reset()
    if ses.room.phase == "preparation" then
        ses.waiting_opponent = true
        ses.pending_pre_snap = pre_snap
        return true, "waiting_opponent"
    end
    self.is_replaying_battle = false
    return load_room_round_result(self, false, nil, pre_snap)
end
client.start_battle = client.submit_turn

function client:enter_settlement()
    local ses = self.session
    if not ses then return fail(self, "wrong_phase") end
    self.battle_menu_open = false
    if self.battle_ctrl then self.battle_ctrl:clear_saved_playback() end
    -- Restarting the timeline from the live battle menu still owes the first settlement.
    if has_unsettled_solo_battle(self) then self.is_replaying_battle = false end
    if ses.mode == "arena" and ses.run.phase == "battle" then assert(ses.run:settle()) end
    local round_hint = self.battle_ctrl and self.battle_ctrl:has_battle() and self.battle_ctrl.round or nil
    self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false, round_hint)
    record_settlement_progress(self, ses, self.last_settlement)
    self.screen = "settlement"; return true
end
function client:set_battle_speed(speed)
    local ok, reason = self.battle_ctrl:set_speed(speed)
    if not ok then return fail(self, reason, "战斗倍速只能设为 1x、2x 或 3x。") end
    return true
end
function client:toggle_battle_pause()
    if has_blocking_battle_overlay(self) then return self.battle_ctrl and self.battle_ctrl.paused == true or false end
    local res = self.battle_ctrl:toggle_pause()
    if self.battle_ctrl.finished and self.auto_enter_settlement and self.screen == "battle" then
        self:enter_settlement()
    end
    return res
end
function client:set_battle_paused(paused) return self.battle_ctrl:set_paused(paused) end
function client:toggle_battle_auto_play()
    return self.battle_ctrl:toggle_auto_play({blocked = has_blocking_battle_overlay(self)})
end
function client:set_battle_auto_play(enabled)
    return self.battle_ctrl:set_auto_play(enabled, {blocked = has_blocking_battle_overlay(self)})
end
function client:rewind_battle()
    self.battle_menu_open = false
    return self.battle_ctrl:rewind_event()
end
function client:step_battle_next() return self.battle_ctrl:step_next() end
function client:step_battle_prev() return self.battle_ctrl:step_prev() end
function client:skip_battle()
    if not self.battle_ctrl:has_battle() then return fail(self, "no_battle", "当前没有进行中的战斗。") end
    self.battle_menu_open = false
    self.battle_ctrl:skip_to_end(); return self:enter_settlement()
end
function client:replay_battle()
    if not self.battle_ctrl:has_battle() then return fail(self, "no_battle", "本轮没有可重看的战斗录像。") end
    self.battle_menu_open = false
    self.is_replaying_battle = true
    self.battle_ctrl:restart(); self.screen = "battle"; return true
end
function client:update(dt)
    if self.screen ~= "battle" or not self.battle_ctrl:has_battle() then return nil end
    if has_blocking_battle_overlay(self) then return self.battle_ctrl.frame end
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
    -- BEGIN SOLO SINGLE ROOT
    local previous_shop = not self.friend_duel and self:is_solo_session() and session_mod.shop_snapshot(ses)
    -- END SOLO SINGLE ROOT
    local ok, reason
    if ses.mode == "arena" then
        if ses.run.phase == "battle" then assert(ses.run:settle()) end
        if ses.run.phase == "ended" then return fail(self, "match_ended") end
        ok, reason = ses.run:advance()
    elseif session_mod.is_server_authoritative(ses) then
        local snap = session_mod.room_snapshot(ses)
        local settled_round = completed_settlement_round(self)
        ok, reason = session_mod.advance_round(ses)
        if not ok then return fail(self, reason) end
        if self.coach and self.coach.active then
            self.coach.completed = true; self.coach.active = false; self.coach.pending_feed = nil
        end
        if self.screen == "settlement" and snap and snap.active ~= false
            and snap.phase == "preparation" and settled_round and snap.round and snap.round > settled_round then
            self:ack_settlement()
            ses.last_seen_round = snap.round
            self.is_replaying_battle = false
            self.shop_ctrl:reset_round(); self.last_settlement = nil; self.screen = "shop"
            return true
        end
        if settled_round and snap and snap.phase == "settlement" and snap.round == settled_round then
            self:ack_settlement()
        end
        return true, "waiting_next_round"
    else
        ok, reason = ses.room:advance()
    end
    if not ok then return fail(self, reason) end
    if self.coach and self.coach.active then
        self.coach.completed = true; self.coach.active = false; self.coach.pending_feed = nil
    end
    self.is_replaying_battle = false
    self.shop_ctrl:reset_round(); self.last_settlement = nil; self.screen = "shop"
    -- BEGIN SOLO SINGLE ROOT
    if previous_shop then
        -- The result remained replayable until this successful advance.
        self.battle_ctrl = new_battle_ctrl(self, true)
        local current_shop = session_mod.shop_snapshot(ses)
        if current_shop and current_shop.round > previous_shop.round and current_shop.tier > previous_shop.tier then
            return true, nil, {tier = current_shop.tier, round = current_shop.round}
        end
    end
    -- END SOLO SINGLE ROOT
    return true
end
function client:fast_forward_room()
    local ses = self.session
    if not ses or not ses.room then return fail(self, "wrong_phase") end
    if ses.mode == "solo_room" and (self.screen ~= "settlement" or ses.room.phase ~= "settlement"
        or ses.room.seats[ses.seat].active) then return fail(self, "wrong_phase") end
    local prev_round = ses.eliminated_round or (self.last_settlement and self.last_settlement.round) or ses.room.round
    if prev_round then ses.eliminated_round = prev_round end
    local guard = 0
    while ses.room.phase == "settlement" and guard < 60 do
        guard = guard + 1
        if not ses.room:advance() then break end
    end
    self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false)
    if prev_round then self.last_settlement.round = prev_round end
    return true
end
function client:submit_remote_request(player_id, request)
    local ses = self.session
    if not ses or not ses.room then return nil, "wrong_phase" end
    local pre_snap = ses.pending_pre_snap or ses.room:snapshot(ses.player_id)
    local ok, reason = ses.room:request(player_id, request)
    if not ok then return nil, reason end
    if ses.waiting_opponent and ses.room.phase ~= "preparation" then
        ses.pending_pre_snap = nil
        return load_room_round_result(self, false, nil, pre_snap)
    end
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
    -- Strict solo isolation: never overwrite or interrupt an active solo session with online error feedback.
    if self:is_solo_session() and self.screen ~= "lobby" then return false end
    if (reason == "action_timeout" or reason == "action_rejected" or reason == "disconnected") and self.coach then
        self.coach.pending_feed = nil
    end
    self.shop_ctrl:emit_feedback({kind = "error", reason = reason or "replay_mismatch", text = msg or "联机校验异常。"})
    return true
end
function client:sync_server_state(kind)
    local ses = self.session
    -- Strict solo isolation: solo sessions (arena, solo_room) NEVER accept server state mutations.
    if not ses or session_mod.is_solo_mode(ses.mode) or not session_mod.is_server_authoritative(ses) then return false end
    if kind == "rejected" then self.shop_ctrl:emit_feedback({kind = "error", reason = "action_rejected", text = "服务器已拒绝该操作，请以最新商店为准。"})
    elseif kind == "disconnected" then self.shop_ctrl:emit_feedback({kind = "error", reason = "disconnected", text = "连接已断开，等待重新同步…"}) end
    local snap = session_mod.room_snapshot(ses)
    if self.coach and self.coach.pending_feed then
        local pf = self.coach.pending_feed
        if kind == "rejected" or kind == "action_timeout" or kind == "disconnected" then
            self.coach.pending_feed = nil
        elseif snap then
            if (snap.round or 1) == pf.round and (snap.next_sequence or 0) > pf.sequence then
                self.coach.fed = true
                self.coach.pending_feed = nil
            elseif (snap.round or 1) > pf.round then
                self.coach.pending_feed = nil
            end
        end
    end
    if not snap then return false end
    capture_duel_post(self.battle_ctrl.meta and self.battle_ctrl.meta.hud_snapshot, snap)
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
        self.is_replaying_battle = false
        load_room_round_result(self, keep, pending_replay_round)
        capture_duel_post(self.battle_ctrl.meta and self.battle_ctrl.meta.hud_snapshot, snap)
        return true
    end
    if snap.phase == "ended" or snap.active == false then
        local round_hint = completed_settlement_round(self)
            or (self.battle_ctrl:has_battle() and self.battle_ctrl.round) or snap.round
        self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false, round_hint)
        record_settlement_progress(self, ses, self.last_settlement)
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
        if viewing_old_settlement and (ses.ack_settlement_round or 0) < settled_round then
            self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, self.last_settlement.bye == true, settled_round)
            return true
        end
        if ses.last_seen_round ~= snap.round then
            ses.last_seen_round = snap.round; self.is_replaying_battle = false; self.shop_ctrl:reset_round(); self.last_settlement = nil
        end
        if not keep then self.screen = "shop" end
    elseif snap.phase == "settlement" then
        local round_hint = (watching_battle and self.battle_ctrl.round) or snap.round
        self.last_settlement = session_mod.build_settlement(ses, self.battle_ctrl, self.player_name, false, round_hint)
        record_settlement_progress(self, ses, self.last_settlement)
        if not watching_battle and not keep then self.screen = "settlement" end
    end
    return true
end
function client:apply_remote_snapshot(remote_snap)
    if self:is_solo_session() then return false, "wrong_phase" end
    if not self.session or type(remote_snap) ~= "table" then
        return fail(self, "invalid_snapshot", "远程状态快照无效。")
    end
    self.session.remote_snapshot = remote_snap
    sync_team_name(self.session, remote_snap)
    if remote_snap.phase == "preparation" then self.is_replaying_battle = false; self.shop_ctrl:reset_round(); self.screen = "shop"
    elseif remote_snap.battle then self.is_replaying_battle = false; load_room_round_result(self)
    elseif remote_snap.phase == "settlement" or remote_snap.phase == "ended" then
        self.last_settlement = session_mod.build_settlement(self.session, self.battle_ctrl, self.player_name, false)
        record_settlement_progress(self, self.session, self.last_settlement)
        self.screen = "settlement"
    end
    return true
end

local function resolve_battle_hud_overlay(ses, bvm, fallback_hud)
    local hsnap = bvm and bvm.hud_snapshot
    if not hsnap then return fallback_hud end
    local side = (hsnap[bvm.hud_phase or "pre"] or hsnap.pre or hsnap.post)
    local p = side and side.player
    if not p then return fallback_hud end
    local out = {}
    if type(fallback_hud) == "table" then
        for k, v in pairs(fallback_hud) do out[k] = v end
    end
    out.mode = hsnap.mode or out.mode or (ses and ses.mode)
    out.round = hsnap.round or p.round or out.round or 1
    out.lives = p.lives
    out.max_lives = p.max_lives or out.max_lives or (ses and session_mod.max_lives(ses) or 5)
    out.wins = p.wins
    out.max_wins = p.max_wins or out.max_wins or 10
    out.wins_unknown = p.wins_unknown == true
    return out
end

function client:battle_frame_view_model()
    local ses = self.session
    local bvm = self.battle_ctrl:view_model()
    local wins, lives, wins_unknown = session_mod.battle_score(ses)
    local round = bvm and bvm.round or 1
    local base_hud = {
        mode = ses and ses.mode or nil, round = round,
        wins = wins, max_wins = 10, wins_unknown = wins_unknown,
        lives = lives, max_lives = ses and session_mod.max_lives(ses) or 0,
    }
    return {
        paused = self.battle_ctrl and self.battle_ctrl.paused == true,
        battle = bvm, solo_presentation = not self.friend_duel,
        coach = build_coach_vm(self, nil),
        settings = self.settings,
        hud = resolve_battle_hud_overlay(ses, bvm, base_hud),
        team_name = ses and team_name.label(ses.prefixId, ses.suffixId),
    }
end

function client:view_model()
    local ses = self.session
    local shop_vm = ses and self.shop_ctrl:build_view_model(session_mod.shop_snapshot(ses, true)) or nil
    local hud, standings = session_mod.build_hud(ses, shop_vm, self.player_name)
    local bvm = self.battle_ctrl:view_model()
    if self.screen == "battle" and bvm and bvm.active and bvm.hud_snapshot then
        hud = resolve_battle_hud_overlay(ses, bvm, hud)
    end
    if hud then hud.beginner_tip = beginner_tip(self, shop_vm) end
    local settlement = self.last_settlement
    local ped_vm
    -- BEGIN SOLO SINGLE ROOT
    if self.compendium_index then
        if self.screen == "petpedia" then ped_vm = petpedia.getSectionSlice(self.compendium_index, self.petpedia_state) end
    else
    -- END SOLO SINGLE ROOT
        ped_vm = petpedia.list(self.petpedia_state, self.pet_index)
        ped_vm.level = self.petpedia_state.level
        if self.petpedia_state.selected_id then
            ped_vm.selected = petpedia.build_tooltip({
                kind = "petpedia", id = self.petpedia_state.selected_id, entry_kind = self.petpedia_state.selected_kind,
            }, self.catalog, self.art, self.pet_index)
        end
    -- BEGIN SOLO SINGLE ROOT
    end
    -- END SOLO SINGLE ROOT
    local ov = self.settings_open and "settings" or (self.confirm_abandon and "confirm_abandon")
        or (self.confirm_lobby_open and "confirm_lobby")
        or (self.exit_open and "exit") or (self.guide_open and "guide")
        or (self.mode_intro_open and "mode_intro") or nil
    local st, picker = self.settings, self:team_name_picker()
    local coach_vm = build_coach_vm(self, shop_vm)
    local can_continue = self:can_continue()
    return {
        screen = self.screen, solo_presentation = not self.friend_duel, effective_screen = self.settings_open and "settings" or self.screen,
        active_overlay = ov, settings_open = self.settings_open, settings_more = self.settings_more == true, guide_open = self.guide_open,
        exit_open = self.exit_open, confirm_lobby_open = self.confirm_lobby_open, confirm_abandon = self.confirm_abandon,
        battle_menu_open = self.battle_menu_open == true,
        mode_intro_open = self.mode_intro_open,
        overlays = {mode_intro = self.mode_intro_open, active = ov},
        coach = coach_vm,
        settings = {audio_mode = st.audio_mode, sound_enabled = st.sound_enabled, bgm_enabled = st.bgm_enabled,
            screen_shake = st.screen_shake, reduce_flash = st.reduce_flash,
            default_speed = st.default_speed, beginner_tips = st.beginner_tips},
        mode = ses and ses.mode or nil, can_continue = can_continue,
        completed_battles = self.completed_battles or 0,
        play_seconds = self.play_seconds or 0,
        is_replaying_battle = self.is_replaying_battle == true,
        exit_qualification = self:exit_qualification(),
        team_name = ses and team_name.label(ses.prefixId, ses.suffixId),
        team_name_picker = picker,
        team_name_busy = picker and name_ready_pending(ses, picker) or false,
        waiting_opponent = ses and ses.waiting_opponent == true or false,
        battle_starting = self:room_battle_starting(),
        lobby = {modes = self.friend_duel and session_mod.MODES or session_mod.SOLO_MODES,
            friend_duel = self.friend_duel, can_continue = can_continue,
            modes_ready = self:can_select_solo_mode(),
            active_mode = can_continue and ses.mode or nil,
            active_round = can_continue and hud and hud.round or nil,
            guide_steps = session_mod.GUIDE_STEPS,
            tip = beginner_tip(self, shop_vm), petpedia_total = self.pet_index.counts.all},
        hud = hud, shop = shop_vm, battle = bvm,
        settlement = settlement, standings = standings, petpedia = ped_vm,
        ui_feedback_events = self.shop_ctrl:peek_feedback(), last_feedback = self.shop_ctrl.last_feedback,
    }
end

return client
