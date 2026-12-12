-- Entry lifecycle script for AutoPetsTurtleV3 (Turtle Pack v4 native Miliastra UI).
-- Mounted ONLY on root AutoPetsTurtleV3; heavy modules load via native require().
local client_pkg = require("turtle_client_pkg")
local friend_duel = client_pkg.friend_duel == true
local common, ui_shop = client_pkg.ui_common, client_pkg.ui_shop
local ui_battle, ui_overlays, ui_online = client_pkg.ui_battle, client_pkg.ui_overlays, client_pkg.ui_online
local EV = Enum.CursorEventType
local CLICK, DOWN = EV.CursorClick, EV.CursorDown
local ENTER, EXIT = EV.CursorEnter, EV.CursorExit
local BEGIN_DRAG, DRAG, END_DRAG = EV.CursorBeginDrag, EV.CursorDrag, EV.CursorEndDrag
local HIDE_GROUPS = {
    "LobbyFront", "UnitBases", "ModalScrim", "TeamFront", "OfferFront", "ShopFront",
    "BattleFront", "SettlementBase", "PetpediaBase",
}
local CANCELLED_CLICK_TTL, CANCELLED_CONTACTS_PER_HIT = 2, 16
local AUDIO_CYCLE = {all = "sfx", sfx = "mute", mute = "all"}

local root, stage, app, raw_client, pool, audio, online_ctl, achievements_tracker
local overlay_root, overlay_probe_at, overlay_probes = nil, 0, 0
local poll_overlay_stage, require_overlay
local single_root
local render_retries, render_attempt = 0, 0
local rendering, dispatching, redraw_pending, enabled = false, false, false, false
local operation, first_failure, diagnostic_times = 0, nil, {}
local lobby_unavailable, confirm_binding, update_confirm_hit
local solo_terminal_exit, solo_exit_failed_session
local confirm_generation, confirm_down = 0, {}
local close_binding, update_close_hit, close_down, next_close_expiry = nil, nil, {}, nil
local bindings, overlay_bindings, standings_open, idle_clock, drag = {}, {}, false, 0, nil
local shop_presses, cancelled_shop_presses, cancelled_shop_order = {}, {}, 0
local food_offset, last_shop_round, last_fb_seq, feedback_ttl = 0, nil, 0, 0
local last_bgm_enabled, last_bgm_track, last_screen = nil, nil, nil
local press_pops = {}
local hovered_button
local solo_mode_hits = {["LobbyFront/BtnArenaHit"] = "arena", ["LobbyFront/BtnRoomHit"] = "solo_room"}
local PRESS_POP_DURATION = 0.12
local BUTTON_HOVER_SCALE = 1.025
-- BEGIN SOLO SINGLE ROOT
local battle_inspect = {}
local page_phase = {}
local CURTAIN_CLOSE, CURTAIN_OPEN = 0.15, 0.17
-- END SOLO SINGLE ROOT

local function diagnostic(phase, path, binding, reason, target)
    -- BEGIN SOLO SINGLE ROOT
    if single_root and path then path = path:gsub("^Stage2", "OverlayChrome") end
    -- END SOLO SINGLE ROOT
    first_failure = first_failure or reason
    local key = phase .. ":" .. (binding or "-")
    if idle_clock < (diagnostic_times[key] or -1) then return end
    diagnostic_times[key] = idle_clock + 1
    local function field(value)
        return (tostring(value or "-"):gsub("[%c%s=]+", "_"):sub(1, 160))
    end
    print(string.format("AUTO_PETS_UI_DIAG op=%d target=%s phase=%s missing=%s stage2=%s retry=%d bind=%s reason=%s",
        operation, field(target or (raw_client and raw_client.screen)), phase, field(path),
        common.is_displayed(overlay_root) and "ready" or "unavailable", render_attempt, binding or "-", field(first_failure)))
end

local function log_err(tag, err)
    local msg = "AUTO_PETS_ERR [" .. tostring(tag) .. "] " .. tostring(err)
    if printerr then printerr(msg) else print(msg) end
end
local function safe_call(tag, fn)
    local ok, err = xpcall(fn, debug and debug.traceback or tostring)
    if not ok then log_err(tag, err) end
    return ok
end

local function send_solo_bgm(enabled, track_id)
    if not game or type(game.ServerSignal) ~= "function" then return false end
    local s = game.ServerSignal("AP_AudioBgm")
    s:AddBool(enabled == true)
    s:AddInt(math.floor(tonumber(track_id) or 0))
    s:SendSignal()
    return true
end

local function build_solo_exit_signal(exit_info)
    if not game or type(game.ServerSignal) ~= "function" then return nil end
    local info = type(exit_info) == "table" and exit_info or {}
    local outcome_code = math.floor(tonumber(info.outcome_code) or 0)
    if outcome_code ~= 1 and outcome_code ~= 2 then outcome_code = 0 end
    local qualified = info.qualified == true or outcome_code ~= 0
    local wins = math.max(0, math.floor(tonumber(info.wins) or 0))
    local rounds = math.max(0, math.floor(tonumber(info.rounds) or 0))
    local placement = math.floor(tonumber(info.placement) or 0)
    if placement < 1 or placement > 8 then placement = 0 end
    local s = game.ServerSignal("AP_StageExit")
    s:AddInt(outcome_code)
    s:AddBool(qualified)
    s:AddInt(wins)
    s:AddInt(rounds)
    s:AddInt(placement)
    return s
end

local function send_solo_exit(exit_info)
    if friend_duel or exit_info.outcome_code == 0 then
        local signal = build_solo_exit_signal(exit_info)
        if signal then signal:SendSignal(); print("AUTO_PETS_LOBBY exit_stage_requested") end
        return
    end

    local previous = solo_terminal_exit
    local exit = previous or {info = exit_info}
    local prepared, signal = pcall(build_solo_exit_signal, exit.info)
    if not prepared or not signal then
        if not prepared then log_err("solo_terminal_exit:prepare", signal) end
        solo_exit_failed_session = raw_client.session
        return
    end

    -- A thrown send may already have queued the signal. Keep the original result
    -- and let the solo graph deduplicate any retry of that same payload.
    solo_exit_failed_session = nil
    exit.retry = false
    solo_terminal_exit = exit
    local ok, accepted = pcall(function() return signal:SendSignal() end)
    if not ok then
        log_err("solo_terminal_exit:send", accepted)
        exit.retry = true
    elseif accepted == false then
        solo_terminal_exit = previous
        if previous then exit.retry = true else solo_exit_failed_session = raw_client.session end
    else
        print("AUTO_PETS_LOBBY exit_stage_requested")
    end
end

local function send_solo_achievement(slot_index)
    if not game or type(game.ServerSignal) ~= "function" then return false end
    local slot = math.floor(tonumber(slot_index) or 0)
    if slot < 1 or slot > 5 then return false end
    local s = game.ServerSignal("AP_AchievementUnlock")
    s:AddInt(slot)
    s:SendSignal()
    return true
end

local function emit_achievement_unlock(slot_index)
    if online_ctl and online_ctl.unlock_achievement then
        if online_ctl.unlock_achievement(slot_index) then return true end
    end
    return send_solo_achievement(slot_index)
end

-- BEGIN FRIEND DUEL
local function make_entry_transport()
    if not script or not game or type(game.ServerSignal) ~= "function" then return nil end
    local cbs = {}
    local function dispatch(name, sig_name, values)
        local cb = cbs[name]
        if cb then return cb(sig_name, values) end
    end
    return {
        register = function(name, cb)
            cbs[name] = cb
            if name == "AP_SessionToken" then script:RegisterServerSignalHandler("AP_SessionToken", function(s, v) dispatch("AP_SessionToken", s, v) end)
            elseif name == "AP_GameLobby" then script:RegisterServerSignalHandler("AP_GameLobby", function(s, v) dispatch("AP_GameLobby", s, v) end)
            elseif name == "AP_DuelSnapshot" then script:RegisterServerSignalHandler("AP_DuelSnapshot", function(s, v) dispatch("AP_DuelSnapshot", s, v) end)
            elseif name == "AP_DuelMarket" then script:RegisterServerSignalHandler("AP_DuelMarket", function(s, v) dispatch("AP_DuelMarket", s, v) end)
            elseif name == "AP_DuelReplay" then script:RegisterServerSignalHandler("AP_DuelReplay", function(s, v) dispatch("AP_DuelReplay", s, v) end)
            end
        end,
        unregister = function(name)
            cbs[name] = nil
            if name == "AP_SessionToken" then script:UnregisterServerSignalHandler("AP_SessionToken")
            elseif name == "AP_GameLobby" then script:UnregisterServerSignalHandler("AP_GameLobby")
            elseif name == "AP_DuelSnapshot" then script:UnregisterServerSignalHandler("AP_DuelSnapshot")
            elseif name == "AP_DuelMarket" then script:UnregisterServerSignalHandler("AP_DuelMarket")
            elseif name == "AP_DuelReplay" then script:UnregisterServerSignalHandler("AP_DuelReplay")
            end
        end,
        send = function(name, fields)
            if name == "AP_AuthAction" then
                local s = game.ServerSignal("AP_AuthAction")
                s:AddInt(fields[1][2] or 0); s:AddInt(fields[2][2] or 0); s:AddInt(fields[3][2] or 0); s:AddInt(fields[4][2] or 0)
                s:AddInt(fields[5][2] or 0); s:AddInt(fields[6][2] or 0); s:AddInt(fields[7][2] or 0); s:AddInt(fields[8][2] or 0)
                s:AddInt(fields[9][2] or 0); s:AddInt(fields[10][2] or 0); s:AddInt(fields[11][2] or 0); s:SendSignal()
            elseif name == "AP_GameChooseMode" then
                local s = game.ServerSignal("AP_GameChooseMode")
                s:AddInt(fields[1][2] or 0); s:AddBool(fields[2][2] == true)
                s:AddInt(fields[3][2] or 0); s:AddInt(fields[4][2] or 0); s:SendSignal()
            elseif name == "AP_DuelRequest" then
                local s = game.ServerSignal("AP_DuelRequest")
                s:AddInt(fields[1][2] or 0); s:AddInt(fields[2][2] or 0); s:AddInt(fields[3][2] or 0); s:AddInt(fields[4][2] or 0)
                s:AddInt(fields[5][2] or 0); s:AddInt(fields[6][2] or 0); s:AddInt(fields[7][2] or 0); s:SendSignal()
            elseif name == "AP_AudioBgm" then
                local s = game.ServerSignal("AP_AudioBgm")
                s:AddBool(fields[1][2] == true); s:AddInt(fields[2] and fields[2][2] or 0); s:SendSignal()
            elseif name == "AP_StageExit" then
                local s = game.ServerSignal("AP_StageExit")
                s:AddInt(fields[1] and fields[1][2] or 0); s:AddBool(fields[2] and fields[2][2] == true or false)
                s:AddInt(fields[3] and fields[3][2] or 0); s:AddInt(fields[4] and fields[4][2] or 0)
                s:AddInt(fields[5] and fields[5][2] or 0); s:SendSignal()
            elseif name == "AP_AchievementUnlock" then
                local s = game.ServerSignal("AP_AchievementUnlock")
                s:AddInt(fields[1] and fields[1][2] or 0); s:SendSignal()
            end
        end,
    }
end
-- END FRIEND DUEL

local function overlay_open()
    -- BEGIN SOLO SINGLE ROOT
    if page_phase.unlock and not page_phase.shift then return true end
    -- END SOLO SINGLE ROOT
    return standings_open or (app and app.team_name_picker()) or (raw_client ~= nil and (raw_client.settings_open or raw_client.guide_open
        or raw_client.exit_open or raw_client.confirm_lobby_open or raw_client.confirm_abandon))
end
local function close_all_overlays()
    standings_open = false
    -- BEGIN SOLO SINGLE ROOT
    page_phase.unlock = nil
    -- END SOLO SINGLE ROOT
    if not app then return end
    app.close_abandon(); app.close_settings(); app.toggle_guide(false)
    app.toggle_exit(false); app.toggle_confirm_lobby(false); app.close_mode_intro()
end

-- BEGIN SOLO SINGLE ROOT
local function inspectable_board(vm, side)
    local b = vm and vm.battle
    if raw_client.screen ~= "battle" or raw_client.battle_menu_open or overlay_open()
        or not b or not b.board or b.intro_alpha then return end
    return b.board[side], b.frame
end

local function inspectable_unit(unit, frame)
    if not unit or not unit.uid or (unit.health or 0) <= 0 then return end
    local pose = frame and frame.poses and frame.poses[unit.uid]
    if not pose or (not pose.offscreen and not pose.knockback) then return unit end
end

local function render_battle_inspect(vm, repaint)
    local state = battle_inspect
    local target = state.pinned or state.hover or vm.battle.ability_card
    local board, frame
    if target then board, frame = inspectable_board(vm, target.side) end
    if board then
        local unit = target.unit
        for _, u in ipairs(board) do
            if u.uid == target.uid then unit = inspectable_unit(u, frame); break end
        end
        if unit then
            if repaint or target ~= state.painted or frame.cursorSeq ~= state.seq then
                local slot = target.slot or unit.slot
                local x = target.side == "player" and common.COORDS.battle_player_x[slot] or common.COORDS.battle_enemy_x[slot]
                common.set_vis(common.opt_child(stage, "ShopFront"), true)
                ui_shop.render_battle_tooltip(stage, pool, unit, x, raw_client.pet_index, board, target.unit ~= nil)
                state.painted, state.seq = target, frame.cursorSeq
            end
            return
        end
    end
    state.hover, state.pinned = nil, nil
    if state.painted then
        ui_shop.render_battle_tooltip(stage, pool)
        common.set_vis(common.opt_child(stage, "ShopFront"), false)
        state.painted, state.seq = nil, nil
    end
end

local function restore_shop_hits()
    local g = common.COORDS
    for i = 1, 5 do
        local team_hit = common.opt_path(stage, "TeamFront/Team" .. i .. "/Hit")
        local offer_hit = common.opt_path(stage, "OfferFront/Offer" .. i .. "/Hit")
        team_hit:SetAnchoredPosition(0, 0); team_hit:SetSizeDelta(g.shop_team_hit_w, g.shop_team_hit_h)
        offer_hit:SetAnchoredPosition(0, 0); offer_hit:SetSizeDelta(g.shop_offer_hit_w, g.shop_offer_hit_h)
    end
end

local function curtain_coverage(shift)
    local progress = shift.committed and 1 - shift.elapsed / CURTAIN_OPEN or shift.elapsed / CURTAIN_CLOSE
    return progress * progress * (3 - 2 * progress)
end
-- END SOLO SINGLE ROOT

local function return_to_lobby()
    if audio then audio.stop() end
    app.return_to_lobby()
    if online_ctl and online_ctl.query_lobby then online_ctl.query_lobby() end
end
local function request_return_to_lobby()
    standings_open = false
    if raw_client and raw_client.screen == "battle" then
        if not require_overlay("confirm", true) then return end
        if app.toggle_battle_menu then app.toggle_battle_menu(false) end
        if audio then audio.stop() end
        app.toggle_confirm_lobby(true)
    elseif raw_client and (raw_client.screen == "shop" or raw_client.screen == "settlement") then
        if not require_overlay("confirm", true) then return end
        app.toggle_battle_menu(false)
        app.toggle_confirm_lobby(true)
    else return_to_lobby() end
end
-- BEGIN SOLO SINGLE ROOT
local function request_match_menu()
    if app.can_continue() then
        if require_overlay("battle_menu", true) then return app.toggle_battle_menu() end
        return
    end
    return request_return_to_lobby()
end
-- END SOLO SINGLE ROOT
local function desired_bgm_track(vm)
    local scr = vm and vm.screen or (raw_client and raw_client.screen) or "lobby"
    if scr == "battle" then
        local speed = (vm and vm.battle and vm.battle.speed)
            or (raw_client and raw_client.battle_ctrl and raw_client.battle_ctrl.speed)
            or (raw_client and raw_client.settings and raw_client.settings.default_speed)
            or 1
        if speed >= 3 then
            return last_bgm_track ~= nil and last_bgm_track or 0
        end
        return 1
    end
    if scr == "settlement" then
        local st = (vm and vm.settlement) or (raw_client and raw_client.last_settlement)
        if st and st.victory == true then return 2 end
    end
    return 0
end
local function sync_bgm(explicit, track_override)
    if not (raw_client and raw_client.settings) then return end
    local enabled = raw_client.settings.bgm_enabled ~= false
    local track_id = track_override ~= nil and track_override or desired_bgm_track(nil)
    if explicit ~= true and last_bgm_enabled == enabled and (not enabled or last_bgm_track == track_id) then
        return
    end
    last_bgm_enabled, last_bgm_track = enabled, track_id
    if online_ctl and online_ctl.set_bgm then
        online_ctl.set_bgm(enabled, explicit == true, track_id)
    else
        send_solo_bgm(enabled, track_id)
    end
end

local function play_battle_cues(cues, is_champion)
    if not audio or not raw_client or not raw_client.settings then return end
    local enabled = raw_client.settings.sound_enabled
    if is_champion then
        local list, has_champ = {}, false
        if type(cues) ~= "table" or cues.soundKey ~= nil or cues.staticId ~= nil then cues = {cues} end
        for i = 1, #cues do
            local c = cues[i]
            local k = type(c) == "table" and c.soundKey or c
            if k == "victory" then
                if not has_champ then list[#list + 1] = "champion"; has_champ = true end
            else
                if k == "champion" then has_champ = true end
                list[#list + 1] = c
            end
        end
        if not has_champ then list[#list + 1] = "champion" end
        audio.play_batch(list, enabled)
    elseif cues ~= nil then
        audio.play_batch(cues, enabled)
    end
end

local function update_feedback_timer(event, coach_active, fallback_seq)
    if not event or (event.seq or fallback_seq) <= last_fb_seq then return end
    last_fb_seq = event.seq or fallback_seq
    feedback_ttl = coach_active and (event.kind == "error" and 2.5 or 0) or 4
end

local function play_feedback_sounds(scr, coach_active)
    if not app or not audio then return end
    local enabled = raw_client.settings and raw_client.settings.sound_enabled ~= false
    local evs = app.drain_feedback()
    update_feedback_timer(evs[#evs], coach_active, last_fb_seq + 1)
    if scr == "shop" then ui_shop.ingest_feedback(evs, nil, {food_offset = food_offset}) end
    local cues = ui_shop.pick_sounds and ui_shop.pick_sounds(evs) or ui_shop.pick_sound(evs)
    if cues and (type(cues) ~= "table" or cues.soundKey ~= nil or cues.staticId ~= nil or #cues > 0) then
        if audio.play_batch then
            audio.play_batch(cues, enabled)
        else
            local first = type(cues) == "table" and cues[1] or cues
            if first then audio.play(first.soundKey or first.staticId, enabled) end
        end
    end
end

local function cancelled_shop_contacts(hit)
    local contacts = cancelled_shop_presses[hit]
    if not contacts then return end
    for key, press in pairs(contacts) do
        if press.expires and press.expires <= idle_clock then contacts[key] = nil end
    end
    if next(contacts) then return contacts end
    cancelled_shop_presses[hit] = nil
end

local function remember_cancelled_shop_press(press)
    local contacts = cancelled_shop_contacts(press.hit) or {}
    cancelled_shop_order = cancelled_shop_order + 1
    press.cancelled_order = cancelled_shop_order
    contacts[press.key] = press
    cancelled_shop_presses[press.hit] = contacts

    -- Keep room for simultaneous contacts and bound history if terminal callbacks are lost.
    local count, evict, evict_priority = 0, nil, nil
    for _, contact in pairs(contacts) do
        count = count + 1
        -- Discard completed clicks first, then released fingers, then held fingers.
        local priority = contact.expires and 1 or (contact.ended_order and 2 or 3)
        if not evict or priority < evict_priority
            or (priority == evict_priority and contact.cancelled_order < evict.cancelled_order) then
            evict, evict_priority = contact, priority
        end
    end
    if count > CANCELLED_CONTACTS_PER_HIT then contacts[evict.key] = nil end
end

local function cancel_shop_input(show_feedback, vm, discarded)
    for _, press in pairs(shop_presses) do remember_cancelled_shop_press(press) end
    local active_drag = drag
    drag, shop_presses = nil, {}
    if app and app.clear_shop_hover then app.clear_shop_hover() end
    if active_drag and not discarded then
        ui_shop.clear_drag_preview(stage, pool, vm or app.view_model(), {show_fb = show_feedback, drag = active_drag})
    end
end

local function page_food(next_offset)
    if next_offset == food_offset then return end
    -- Retain the source and absolute slot while changing the offers under the hit nodes.
    cancel_shop_input(feedback_ttl > 0)
    food_offset = next_offset
end

local same_drag_source
local function is_room_stock_drag(vm, d)
    return vm.hud and vm.hud.authority == "server" and (d.kind == "pet" or d.kind == "food")
end

local function can_preview_shop_drag(vm, d, full_redraw)
    if single_root or d.kind == "team" or is_room_stock_drag(vm, d) then return same_drag_source(vm, d) end
    return not full_redraw
end

local function prepare_drag_redraw(vm)
    local d = drag
    if not d then return end
    if can_preview_shop_drag(vm, d, true) then return true end
    if not single_root then return end
    -- A second finger can buy the held offer, removing its EndDrag listener.
    drag = nil
    if shop_presses[d.press.key] == d.press then
        shop_presses[d.press.key] = nil
        remember_cancelled_shop_press(d.press)
    end
    ui_shop.clear_drag_preview(stage, pool, vm, {show_fb = feedback_ttl > 0, drag = d})
end

local BATTLE_HIT = "ShopFront/BtnBattleHit"
local FLAT_SHOP_HITS = {
    ["ShopFront/BtnRerollHit"] = "BtnReroll",
    ["ShopFront/BtnCtxActionHit"] = "BtnCtxAction",
    ["ShopFront/BtnBattleHit"] = "BtnBattle",
    ["Overlays/NameCommitHit"] = "NameCommit",
    ["SettlementFront/BtnNextRoundHit"] = "BtnNextRound",
}

local function clear_button_hover(path)
    local item = hovered_button
    if not item or (path and item.path ~= path) then return end
    if item.base then common.shift_button_parts(item.parts, item.base, 0)
    elseif not press_pops[item.path] then common.scale_button_parts(item.parts, 1, 1) end
    hovered_button = nil
end

local function reset_press_pops()
    for _, item in pairs(press_pops) do
        if item.dim then common.set_flat_press(item.parts.parent, item.prefix, false, item.style)
        else common.scale_button_parts(item.parts, 1, 1) end
    end
    press_pops = {}
    clear_button_hover()
end

local function get_button_parts(hit_path, is_group2)
    local parent_path, prefix = hit_path:match("^(.*)/([^/]+)Hit$")
    if not parent_path then return end
    local find = is_group2 and common.find_overlay_child or stage.FindChild
    local parts = common.get_button_parts(find(stage, parent_path), prefix, true)
    if #parts > 0 then return parts end
end

local function trigger_press_pop(hit_path, is_group2)
    if not stage then return end
    local previous = press_pops[hit_path]
    local parts = previous and previous.parts or (hovered_button and hovered_button.path == hit_path and hovered_button.parts)
        or get_button_parts(hit_path, is_group2)
    if not parts then return end
    local flat_prefix = FLAT_SHOP_HITS[hit_path] or parts.flat_prefix
    if flat_prefix then
        local style = previous and previous.style or (not FLAT_SHOP_HITS[hit_path] and parts.style)
        if not common.set_flat_press(parts.parent, flat_prefix, true, style) then return end
        if hovered_button and hovered_button.path == hit_path and hovered_button.base then
            common.shift_button_parts(hovered_button.parts, hovered_button.base, 0)
        end
        press_pops[hit_path] = {parts = parts, prefix = flat_prefix, style = style, t = 0, dim = true}
        return
    end
    press_pops[hit_path] = {parts = parts, t = 0}
    common.scale_button_parts(parts, 0.96, 0.94)
end

local function tick_press_pops(dt)
    if not next(press_pops) then return end
    local done = nil
    for k, item in pairs(press_pops) do
        item.t = item.t + dt
        if item.t >= PRESS_POP_DURATION then
            if item.dim then
                common.set_flat_press(item.parts.parent, item.prefix, false, item.style)
                if hovered_button and hovered_button.path == k and hovered_button.base then
                    common.shift_button_parts(hovered_button.parts, hovered_button.base, common.FLAT_DOUBLE_HOVER_DY)
                end
            else
                local scale = hovered_button and hovered_button.path == k and BUTTON_HOVER_SCALE or 1
                common.scale_button_parts(item.parts, scale, scale)
            end
            done = done or {}
            done[#done + 1] = k
        elseif not item.dim then
            local u = item.t / PRESS_POP_DURATION
            local sx = 0.96 + 0.04 * (1 - (1 - u) * (1 - u))
            local sy = 0.94 + 0.06 * (1 - (1 - u) * (1 - u))
            common.scale_button_parts(item.parts, sx, sy)
        end
    end
    if done then
        for i = 1, #done do press_pops[done[i]] = nil end
    end
end

local press_overlay, press_settings_more, press_battle_menu
local PRIMARY_PANEL = {lobby = "LobbyFront", shop = "ShopFront", battle = "BattleFront"}

local function draw_battle(vm, repaint)
    ui_battle.render(stage, pool, vm, raw_client.pet_index, idle_clock
        -- BEGIN SOLO SINGLE ROOT
        , single_root ~= nil and not overlay_open() and not raw_client.battle_menu_open and vm.battle and not vm.battle.intro_alpha
        -- END SOLO SINGLE ROOT
    )
    -- BEGIN SOLO SINGLE ROOT
    if single_root then render_battle_inspect(vm, repaint) end
    -- END SOLO SINGLE ROOT
end

local function project(vm)
    local scr = vm.screen
    local naming = vm.team_name_picker ~= nil
    local capability = scr == "petpedia" and "petpedia" or scr == "settlement" and "settlement"
        or vm.battle_menu_open and "battle_menu"
    capability = vm.team_name_picker and "name" or vm.settings_open and "settings"
        or (vm.confirm_abandon or vm.confirm_lobby_open or vm.exit_open) and "confirm"
        or (standings_open or vm.guide_open) and "close" or capability
    -- BEGIN SOLO SINGLE ROOT
    local shift = page_phase.shift
    local unlock = not shift and page_phase.unlock or nil
    if shift or unlock then capability = "curtain" end
    -- END SOLO SINGLE ROOT
    if capability and not require_overlay(capability, false) then return false end
    -- BEGIN SOLO SINGLE ROOT
    if single_root and scr ~= "battle" then
        if battle_inspect.painted then ui_shop.render_battle_tooltip(stage, pool) end
        battle_inspect = {}
        if scr == "shop" and last_screen ~= "shop" then restore_shop_hits() end
    end
    -- END SOLO SINGLE ROOT
    local active_overlay = naming and "name" or (standings_open and "standings" or vm.active_overlay)
    -- BEGIN SOLO SINGLE ROOT
    active_overlay = shift or unlock or active_overlay
    -- END SOLO SINGLE ROOT
    if scr ~= last_screen or active_overlay ~= press_overlay or vm.settings_more ~= press_settings_more
        or vm.battle_menu_open ~= press_battle_menu then
        reset_press_pops()
        press_overlay, press_settings_more, press_battle_menu = active_overlay, vm.settings_more, vm.battle_menu_open
    end
    if last_screen == "battle" and scr ~= "battle" and scr ~= "settlement" and audio then audio.stop() end
    common.set_meadow_mode(stage, scr, naming, vm.battle, vm.solo_presentation)
    if scr ~= "battle" then
        stage:SetAnchoredPosition(0, 0)
        if ui_battle.reset_world_shake then ui_battle.reset_world_shake(stage) end
        common.set_battle_front_mode(stage, "off")
    end

    for i = 1, #HIDE_GROUPS do
        local g = common.opt_child(stage, HIDE_GROUPS[i])
        if g then common.set_vis(g, false) end
    end
    common.hide_overlay_groups(stage)
    common.hide_life_stats(stage)
    if (naming or (scr ~= "shop" and scr ~= "petpedia")) and pool and type(pool.clear_preview) == "function" then
        pool.clear_preview()
    end
    common.set_img_vis(common.opt_child(stage, "PortraitPool"), not naming)
    if scr ~= "shop" then
        cancel_shop_input(false, vm)
        ui_shop.reset_juice(pool, stage)
    end
    if naming
        -- BEGIN SOLO SINGLE ROOT
        or unlock
        -- END SOLO SINGLE ROOT
    then
        common.set_vis(common.opt_child(stage, "TopHud"), false)
        if pool and pool.render_subject then pool.render_subject() end
    else
        ui_shop.render_hud(stage, vm)
    end

    local coach_active = vm.coach ~= nil and vm.coach.active == true
    local ov_open = overlay_open()
    if scr == "lobby" then
        ui_overlays.render_lobby(stage, pool, vm, idle_clock, online_ctl and online_ctl.lobby_view() or nil, lobby_unavailable)
        local front = common.opt_child(stage, "LobbyFront")
        if solo_terminal_exit then
            common.set_btn_vis(front, "BtnArena", false)
            common.set_btn_vis(front, "BtnRoom", false)
            common.set_btn_vis(front, "BtnExit", solo_terminal_exit.retry)
            common.set_ui_text(common.opt_child(front, "BtnExitLabel"), "重试退出", "button")
            common.opt_child(front, "LobbyTip").text = solo_terminal_exit.retry
                and "未能确认退出请求是否送达，可重试退出。"
                or "正在结束关卡。"
        elseif solo_exit_failed_session and solo_exit_failed_session == raw_client.session then
            common.set_btn_vis(front, "BtnExit", true)
            common.opt_child(front, "LobbyTip").text = "退出请求未发送，请重试退出。"
        end
    elseif scr == "shop" and not naming
        -- BEGIN SOLO SINGLE ROOT
        and not unlock
        -- END SOLO SINGLE ROOT
    then
        -- P1-7: normalize food_offset on round change or empty food page
        local cur_round = vm.hud and vm.hud.round or nil
        local next_offset = cur_round == last_shop_round and food_offset or 0
        last_shop_round = cur_round
        local foods = vm.shop and vm.shop.foods or {}
        local total_foods = ui_shop.food_slot_count(foods)
        if total_foods <= 2 or next_offset >= total_foods then next_offset = 0
        elseif next_offset > 0 then
            if total_foods % 2 == 0 and next_offset % 2 == 1 then
                -- Align to the even cycle while keeping an occupied neighbor in view.
                local first = foods[next_offset + 1]
                next_offset = (first and not first.empty) and next_offset - 1 or (next_offset + 1) % total_foods
            end
            local f1, f2 = foods[next_offset + 1], foods[next_offset + 2]
            if (not f1 or f1.empty) and (not f2 or f2.empty) then next_offset = 0 end
        end
        page_food(next_offset)
        local selection = vm.shop and vm.shop.selection
        if selection and selection.kind == "food"
            and (selection.index <= next_offset or selection.index > next_offset + 2) then
            app.clear_selection()
            vm = app.view_model()
        end
        update_feedback_timer(vm.last_feedback, coach_active, 0)
        if drag and is_room_stock_drag(vm, drag) and drag.session.online_bridge.is_disconnected() then
            cancel_shop_input(feedback_ttl > 0, vm)
        end
        local redraw_drag = prepare_drag_redraw(vm)
        clear_button_hover("ShopFront/BtnCtxActionHit")
        ui_shop.render(stage, pool, vm, {food_offset = food_offset, show_fb = feedback_ttl > 0,
            overlay_open = ov_open or vm.battle_menu_open})
        if redraw_drag and not ov_open and not vm.battle_menu_open then
            ui_shop.render_drag_preview(stage, pool, vm, drag, feedback_ttl > 0)
        end
    elseif scr == "battle" then
        draw_battle(vm, true)
    elseif scr == "settlement" then
        local scrim = common.opt_child(stage, "ModalScrim")
        if scrim and not ov_open then
            common.set_plate_image(scrim, common.ICON_ID.rect, common.hex(common.THEME.settle_scrim, 212))
            scrim:SetAnchoredPosition(0, 0); scrim:SetSizeDelta(1760, 760)
            common.set_vis(scrim, true)
        end
        ui_overlays.render_settlement(stage, pool, vm)
    elseif scr == "petpedia" then
        local scrim = common.opt_child(stage, "ModalScrim")
        if scrim and not ov_open then
            common.set_plate_image(scrim, common.ICON_ID.rect, common.hex(common.THEME.scrim, 133))
            scrim:SetAnchoredPosition(0, 0); scrim:SetSizeDelta(1760, 760)
            common.set_vis(scrim, true)
        end
        ui_overlays.render_petpedia(stage, pool, vm
            -- BEGIN SOLO SINGLE ROOT
            , single_root and client_pkg.solo_projection.compendium
            -- END SOLO SINGLE ROOT
        )
    end

    if ui_overlays.render_battle_menu then ui_overlays.render_battle_menu(stage, vm, single_root ~= nil) end
    update_confirm_hit(ui_overlays.render_overlays(stage, vm, standings_open, online_ctl and online_ctl.lobby_view() or nil))
    -- BEGIN SOLO SINGLE ROOT
    ui_overlays.paint_rank_cups(stage, pool, vm, standings_open)
    if shift then
        ui_overlays.render_curtain(overlay_root, curtain_coverage(shift), true)
    elseif unlock then
        ui_overlays.render_tier_unlock(stage, pool, unlock, raw_client.pet_index, vm.settings, idle_clock - unlock.shown_at, true)
    end
    -- END SOLO SINGLE ROOT
    update_close_hit()
    local panel = naming and common.opt_child(overlay_root, "Overlays")
        or (PRIMARY_PANEL[scr] and common.opt_child(stage, PRIMARY_PANEL[scr]))
        or common.opt_child(overlay_root, scr == "petpedia" and "PetpediaFront" or "SettlementFront")
    -- BEGIN SOLO SINGLE ROOT
    if shift or unlock then
        if not common.is_displayed(common.find_overlay_child(stage, "Overlays/ScrimHit")) then return false end
        if unlock then panel = common.opt_child(overlay_root, "Overlays") end
    end
    -- END SOLO SINGLE ROOT
    if not common.is_displayed(panel) then return false end
    if ov_open then
        local path = naming and "Overlays/ModalTitle" or "Overlays/BtnCloseHit"
        if not common.is_displayed(common.find_overlay_child(stage, path)) then return false end
    end
    last_screen = scr
    return true, coach_active
end

-- BEGIN SOLO SINGLE ROOT
local function abort_single_root()
    if not single_root then return end
    single_root.abort()
    if pool then safe_call("portrait:discard_projection", pool.clear_all) end
end
-- END SOLO SINGLE ROOT

local function paint(vm)
    -- BEGIN SOLO SINGLE ROOT
    if single_root then single_root.begin(vm, standings_open, raw_client.session, page_phase.shift or page_phase.unlock) end
    -- END SOLO SINGLE ROOT
    local drawn, coach = project(vm)
    -- BEGIN SOLO SINGLE ROOT
    if single_root and drawn then single_root.finish() end
    -- END SOLO SINGLE ROOT
    return drawn, coach
end

local function cancel_unpainted_view()
    -- BEGIN SOLO SINGLE ROOT
    if page_phase.shift or page_phase.unlock then return false end
    -- END SOLO SINGLE ROOT
    local changed = overlay_open() or raw_client.battle_menu_open or raw_client.screen == "petpedia"
    if not changed then return false end
    if app.team_name_picker() then app.discard_unpainted_team_name() end
    if overlay_open() then close_all_overlays() end
    if raw_client.battle_menu_open then app.toggle_battle_menu(false) end
    if raw_client.screen == "petpedia" then app.close_petpedia() end
    return not overlay_open()
end

local function refresh_all(retry)
    if not (enabled and app and stage) or rendering then return false end
    if not retry then render_retries, render_attempt = 3, 0 end
    rendering = true
    local saved = {}
    local function remember(parent, names)
        for _, name in ipairs(names) do
            local node = common.opt_child(parent, name)
            if node then saved[#saved + 1] = {node, node.visible, node.active} end
        end
    end
    local vm
    local ok, drawn, coach = pcall(function()
        remember(stage, HIDE_GROUPS)
        remember(stage, {"TopHud", "PortraitPool"})
        remember(overlay_root, {"Overlays", "PetpediaFront", "SettlementFront", "BattleMenu", "StandingsTable", "StandingsCrown"})
        vm = app.view_model()
        return paint(vm)
    end)
    if not ok or not drawn then
        -- BEGIN SOLO SINGLE ROOT
        abort_single_root()
        safe_call("input:discard", function() cancel_shop_input(false, vm, true); reset_press_pops() end)
        -- END SOLO SINGLE ROOT
        diagnostic("render", nil, nil, ok and "projection prerequisites unavailable" or drawn)
        for _, prior in ipairs(saved) do
            local node = prior[1]
            if prior[2] ~= nil then pcall(node.SetVisible, node, prior[2]) end
            if prior[3] ~= nil then pcall(node.SetActive, node, prior[3]) end
        end
        local overlay = common.opt_child(overlay_root, "Overlays")
        if overlay then
            pcall(overlay.SetActive, overlay, false)
            pcall(overlay.SetVisible, overlay, false)
        end
        local recovered, recover = pcall(cancel_unpainted_view)
        if recovered and recover then
            ok, drawn, coach = pcall(function() vm = app.view_model(); return paint(vm) end)
            if not ok or not drawn then
                -- BEGIN SOLO SINGLE ROOT
                abort_single_root()
                -- END SOLO SINGLE ROOT
                diagnostic("recover", nil, nil, ok and "fallback projection unavailable" or drawn)
            end
        end
        -- The requested view still failed even if the safe fallback painted.
        redraw_pending = not (recovered and recover and ok and drawn)
        rendering = false
        if not redraw_pending then render_retries = 0 end
        return false
    end
    rendering, redraw_pending, render_retries = false, false, 0
    local applied, err = pcall(function()
        if achievements_tracker then achievements_tracker.evaluate_vm(vm, nil, idle_clock) end
        sync_bgm(false, desired_bgm_track(vm))
        play_feedback_sounds(vm.screen, coach)
    end)
    if not applied then diagnostic("effects", nil, nil, err) end
    return true
end

local function dispatch(path, fn)
    if not enabled or rendering or dispatching then return false end
    -- BEGIN SOLO SINGLE ROOT
    if page_phase.shift then return false end
    -- END SOLO SINGLE ROOT
    dispatching = true
    operation, first_failure = operation + 1, nil
    if redraw_pending then
        local probed, reason = pcall(poll_overlay_stage, true)
        if not probed then diagnostic("mount", "Stage2", "discover", reason) end
        if not refresh_all() and redraw_pending and path == "TopHud/BtnLobbyHit" then
            return_to_lobby()
            refresh_all()
        end
        dispatching = false
        return false
    end
    -- BEGIN SOLO SINGLE ROOT
    local entering_battle = single_root and raw_client.screen == "shop"
        and (path == "ShopFront/BtnBattleHit" or path == "Overlays/NameCommitHit")
    -- END SOLO SINGLE ROOT
    local ok, accepted = pcall(fn)
    if not ok then diagnostic("dispatch", path, nil, accepted) end
    -- BEGIN SOLO SINGLE ROOT
    if entering_battle and ok and accepted ~= false and raw_client.screen == "battle" and require_overlay("curtain", false) then
        local shift = {elapsed = 0, owner = raw_client.session, battle = true}
        page_phase.shift = shift
        local covered = safe_call("battle:curtain", function()
            single_root.hold_inputs(shift)
            ui_overlays.render_curtain(overlay_root, 0, true, path == "Overlays/NameCommitHit")
        end)
        if covered then
            dispatching = false
            return true
        end
        page_phase.shift = nil
    end
    -- END SOLO SINGLE ROOT
    local drawn = refresh_all()
    dispatching = false
    return ok and accepted ~= false and drawn
end

local function same_control(a, b)
    return a and b and a.alive ~= false and b.alive ~= false and (a == b or (a.id ~= nil and a.id == b.id))
end

local function bind_ev(node, ev_type, fn, listeners)
    local binding = {node = node, event = ev_type}
    binding.callback = function(...)
        -- BEGIN SOLO SINGLE ROOT
        if page_phase.shift then return end
        -- END SOLO SINGLE ROOT
        if enabled and binding.active and node.alive ~= false and not rendering and not dispatching then fn(...) end
    end
    -- Registration can throw after the native listener has been installed.
    listeners[#listeners + 1] = binding
    if node:AddCursorEventListener(ev_type, binding.callback) == false then error("listener rejected") end
end

local function unbind_events(listeners)
    for i = #listeners, 1, -1 do
        local binding = table.remove(listeners)
        binding.active = false
        pcall(function()
            if binding.node.alive ~= false then
                binding.node:RemoveCursorEventListener(binding.event, binding.callback)
            end
        end)
    end
end

local function unbind_all(records)
    for path, record in pairs(records) do
        unbind_events(record.listeners)
        records[path] = nil
    end
end

local function wire_control(records, path, node, wire)
    local old = records[path]
    if old and same_control(old.node, node) then return true end
    if old then unbind_events(old.listeners); records[path] = nil end
    local qualified = records == overlay_bindings and ("Stage2/" .. path) or ("Stage/" .. path)
    if not node or node.alive == false then
        diagnostic("bind", qualified, "discover", "missing cursor control")
        return false
    end

    local listeners = {}
    local ok, err = pcall(wire, listeners)
    if not ok then
        unbind_events(listeners)
        diagnostic("bind", qualified, "register", err)
        return false
    end
    for _, listener in ipairs(listeners) do listener.active = true end
    records[path] = {node = node, listeners = listeners}
    return true
end

local function bind_button_hover(node, path, is_group2, listeners, available)
    if not (ENTER and EXIT) then return end
    bind_ev(node, ENTER, function()
        if redraw_pending or drag or not available(node) then return end
        clear_button_hover()
        local press = press_pops[path]
        local parts = press and press.parts or get_button_parts(path, is_group2)
        if not parts then return end
        hovered_button = {path = path, parts = parts}
        if FLAT_SHOP_HITS[path] or parts.flat_prefix then
            hovered_button.base = common.shift_button_parts(parts, nil, press_pops[path] and 0 or common.FLAT_DOUBLE_HOVER_DY)
        elseif not press_pops[path] then common.scale_button_parts(parts, BUTTON_HOVER_SCALE, BUTTON_HOVER_SCALE) end
    end, listeners)
    bind_ev(node, EXIT, function() clear_button_hover(path) end, listeners)
end

local function on_node_click(node, path, fn, name_action, can_click, is_group2)
    local is_overlay = string.sub(path, 1, 9) == "Overlays/"
    local is_settings = path:find("Overlays/SettingsBody/", 1, true) == 1
    local trace = path:match("^LobbyFront/") or path == "TopHud/BtnCodexHit" or path == "ShopFront/BtnBattleHit"
    local area = path:match("^[^/]+")
    local menu_toggle = path == "TopHud/BtnLobbyHit" or path == "SettlementFront/BtnToLobbyHit"
    local screen = ({LobbyFront = "lobby", ShopFront = "shop", BattleFront = "battle",
        SettlementFront = "settlement", PetpediaFront = "petpedia"})[area]
    local pressed, context = nil, path == "ShopFront/BtnCtxActionHit"
    local function available()
        if not enabled or not raw_client or not app then return false end
        if not common.is_displayed(node) then return false end
        if solo_terminal_exit and not (solo_terminal_exit.retry and path == "LobbyFront/BtnExitHit") then return false end
        if screen and raw_client.screen ~= screen then return false end
        if area == "BattleMenu" and not raw_client.battle_menu_open then return false end
        if raw_client.battle_menu_open and raw_client.screen ~= "battle" and area ~= "BattleMenu"
            and not menu_toggle then return false end
        if app.team_name_picker() then return name_action ~= nil end
        if not fn or (not is_overlay and overlay_open()) then return false end
        if is_settings and not raw_client.settings_open then return false end
        return not can_click or can_click()
    end
    local function down(event)
        if redraw_pending or not available() then return end
        pressed = {event and event.touchId, raw_client.session, raw_client.screen, app.team_name_picker(),
            context and (drag ~= nil or raw_client.shop_ctrl.selection)}
        safe_call("button:press", function() trigger_press_pop(path, is_group2) end)
    end
    local function stale_press(event)
        if context and drag then return true end -- Only the drag owner can use a drop target.
        if not pressed then return false end
        if pressed[1] and event and event.touchId and pressed[1] ~= event.touchId then return context end
        local previous = pressed
        pressed = nil
        return previous[2] ~= raw_client.session or previous[3] ~= raw_client.screen or previous[4] ~= app.team_name_picker()
            or context and previous[5] ~= raw_client.shop_ctrl.selection
    end
    local function click(event)
        if not enabled or not raw_client or not app then return end
        if trace then print("AUTO_PETS_UI click=" .. path .. " screen=" .. raw_client.screen) end
        if redraw_pending then dispatch(path); return end
        if stale_press(event) or not available() then return end
        clear_button_hover()
        local drawn = dispatch(path, function()
            if app.team_name_picker() then return name_action() end
            if friend_duel or not (solo_mode_hits[path] or single_root and area == "BattleMenu") then
                if not is_overlay and raw_client.mode_intro_open then app.close_mode_intro() end
                cancel_shop_input(feedback_ttl > 0)
            end
            return fn()
        end)
        if trace then
            print("AUTO_PETS_UI result=" .. path .. " screen=" .. raw_client.screen
                .. " picker=" .. tostring(app.team_name_picker() ~= nil) .. " drawn=" .. tostring(drawn))
        end
    end
    return wire_control(is_group2 and overlay_bindings or bindings, path, node, function(listeners)
        bind_ev(node, DOWN, down, listeners)
        bind_ev(node, CLICK, click, listeners)
        bind_button_hover(node, path, is_group2, listeners, available)
    end)
end

local function on_click(path, fn, name_action, can_click)
    on_node_click(common.opt_path(stage, path), path, fn, name_action, can_click, false)
end

local function name_word(kind, index)
    return function() app.select_team_name_word(kind, index) end
end

local function event_to_stage_pos(event)
    if not event or type(event.GetUIPos) ~= "function" then return nil, nil end
    local ok_p, ux, uy = pcall(event.GetUIPos, event)
    if not ok_p or type(ux) ~= "number" or type(uy) ~= "number" then return nil, nil end
    local cw, ch = 1280, 720
    if game and type(game.GetUICanvasSize) == "function" then
        local ok_c, w, h = pcall(game.GetUICanvasSize)
        if ok_c and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then cw, ch = w, h end
    end
    local sx, sy = nil, nil
    if stage and type(stage.GetLocalScale) == "function" then
        local ok_s, lsx, lsy = pcall(stage.GetLocalScale, stage)
        if ok_s and type(lsx) == "number" and lsx > 0 then
            sx, sy = lsx, (type(lsy) == "number" and lsy > 0) and lsy or lsx
        end
    end
    if not sx then
        local s = math.min(cw / 1280, ch / 720)
        if s <= 0 then s = 1 end
        sx, sy = s, s
    end
    return (ux - cw * 0.5) / sx, (uy - ch * 0.5) / sy
end

local function drag_source_info(vm, kind, ri, slot_idx)
    local item = ui_shop.slot_item(vm, kind, ri)
    if not item then return nil end
    local tag, bx, by
    if kind == "team" then
        tag, bx, by = "team_" .. tostring(slot_idx), common.COORDS.shop_team_x[slot_idx], common.COORDS.shop_team_y + 8
    elseif kind == "pet" then
        tag, bx, by = "pet_" .. tostring(slot_idx), common.COORDS.shop_offer_x[slot_idx], common.COORDS.shop_shelf_y + 8
    elseif kind == "food" then
        tag, bx, by = "food_" .. tostring(slot_idx), common.COORDS.shop_food_x[slot_idx], common.COORDS.shop_shelf_y + 10
    elseif kind == "reward" then
        tag, bx, by = "reward_1", common.COORDS.shop_reward_x, common.COORDS.shop_shelf_y + 8
    end
    return {item = item, tag = tag, base_x = bx, base_y = by}
end

same_drag_source = function(vm, d)
    if d.session ~= raw_client.session or not vm.shop or d.round ~= vm.shop.round then return false end
    if vm.mode == "friend_duel" and is_room_stock_drag(vm, d)
        and not d.session.online_bridge.is_shop_stock_current() then return false end
    local item = ui_shop.slot_item(vm, d.kind, d.index)
    if not item then return false end
    if d.kind == "team" then return item.uid and item.uid ~= 0 and item.uid == d.item.uid end
    if item.id ~= d.item.id or item.offer_uid ~= d.item.offer_uid or item.refreshing then return false end
    if (vm.mode == "arena" or vm.mode == "solo_room") and item.offer_uid then return true end
    return item.cost == d.item.cost and item.attack == d.item.attack and item.health == d.item.health
end

local function hit_test_drop(lx, ly, src_kind, src_item, is_server)
    if type(lx) ~= "number" or type(ly) ~= "number" then return nil, nil end
    local ty = common.COORDS.shop_team_y
    if math.abs(ly - ty) <= 84 then
        local best_i, best_d = nil, common.COORDS.shop_drop_half_width[is_server == true]
        for i = 1, 5 do
            local d = math.abs(lx - common.COORDS.shop_team_x[i])
            if d <= best_d then best_i, best_d = i, d end
        end
        if best_i then return "team", best_i end
        if src_kind == "food" and src_item and src_item.auto_target and lx >= -420 and lx <= 440 then
            return "board", nil
        end
    end
    local dz = common.COORDS.shop_ctx_single
    if math.abs(lx - dz.x) <= dz.w / 2 and math.abs(ly - dz.y) <= dz.h / 2 then
        if src_kind == "team" then return "sell", nil end
        if src_kind == "pet" or src_kind == "food" or (src_kind == "reward" and not is_server) then
            return "freeze", nil
        end
    end
    return nil, nil
end

local function find_shop_press(presses, hit, touch)
    local press = presses[touch or hit]
    if press and press.hit == hit then return press end
    if touch == nil then
        -- Some callbacks omit touchId. Only consider an earlier gesture from this hit node.
        for _, candidate in pairs(presses) do
            if candidate.hit == hit then return candidate end
        end
    end
end

local function number_shop_press(presses, press, touch)
    presses[press.key] = nil
    press.key, press.touch = touch, touch
    presses[touch] = press
end

local function complete_cancelled_shop_press(contacts, press)
    if press.touch == nil then contacts[press.key] = nil
    elseif not press.expires then press.expires = idle_clock + CANCELLED_CLICK_TTL end
end

local function suppress_anonymous_shop_click(contacts, hit)
    if not contacts then return false end
    local latest, unfinished = nil, 0
    for _, press in pairs(contacts) do
        if not press.expires then
            unfinished = unfinished + 1
            if press.ended_order and (not latest or press.ended_order > latest.ended_order) then
                latest = press
            end
        end
    end
    -- With no attributable release, only consume a lone anonymous legacy press.
    local attributable = latest or (unfinished == 1 and contacts[hit])
    if attributable then complete_cancelled_shop_press(contacts, attributable) end
    return unfinished > 0
end

local function wire_shop_slot(path, kind, idx)
    local hit = common.opt_path(stage, path)
    local function real_idx() return kind == "food" and (food_offset + idx) or idx end
    local function new_press(touch)
        local key, index = touch or hit, real_idx()
        local press = {key = key, touch = touch, hit = hit, index = index, moved = false,
            source = single_root and ui_shop.slot_identity(kind, index), selection = raw_client.shop_ctrl.selection}
        shop_presses[key] = press
        return press
    end
    local function cancelled_press(touch)
        local cancelled = cancelled_shop_contacts(hit)
        return cancelled and find_shop_press(cancelled, hit, touch)
    end
    local function held_press(touch, click)
        local press = find_shop_press(shop_presses, hit, touch)
        if not single_root then return press end
        if touch and not shop_presses[touch] and shop_presses[hit] and not shop_presses[hit].moved and not cancelled_press(touch) then
            press = shop_presses[hit]
            number_shop_press(shop_presses, press, touch)
        end
        if not press or press.moved then return press end
        if press.source == ui_shop.slot_identity(kind, press.index)
            and (not click or press.selection == raw_client.shop_ctrl.selection) then return press end
        shop_presses[press.key] = nil
        remember_cancelled_shop_press(press)
    end
    local function ambiguous_end(touch)
        if touch or not single_root or not drag or not drag.press.touch or drag.press.hit ~= hit then return end
        for _, old in pairs(cancelled_shop_contacts(hit) or {}) do
            if old.moved and not old.ended_order and not old.expires then
                -- Wait for the numbered owner. If the host dropped its ID, release the preview without trading.
                drag.expires = idle_clock + CANCELLED_CLICK_TTL
                return old
            end
        end
    end
    local function owns_drag(event)
        if not drag or drag.press.hit ~= hit then return false end
        local touch = event and event.touchId
        local owner = drag.press.touch
        if touch == nil then return true end
        if owner ~= nil then return touch == owner end
        return not cancelled_press(touch)
    end
    -- BEGIN SOLO SINGLE ROOT
    local side = kind == "team" and "player" or kind == "pet" and "enemy"
    local battle_press
    local function inspect(action, touch)
        if not (single_root and side and raw_client and raw_client.screen == "battle") then return false end
        local vm = app.battle_frame_view_model()
        local board, frame = inspectable_board(vm, side)
        local unit
        for i, candidate in ipairs(board or {}) do
            if (candidate.slot or i) == idx then
                unit = inspectable_unit(candidate, frame)
                break
            end
        end
        local target = unit and {side = side, uid = unit.uid, path = path}
        if action == DOWN then
            battle_press = target and {uid = target.uid, touch = touch}
            return true
        elseif action == CLICK then
            local pressed = battle_press
            if pressed and pressed.touch ~= touch then return true end
            battle_press = nil
            if not target or (pressed and pressed.uid ~= target.uid) then return true end
            local pinned = battle_inspect.pinned
            local close = pinned and pinned.side == side and pinned.uid == target.uid
            battle_inspect.pinned = not close and target or nil
            battle_inspect.hover = nil
        elseif action == ENTER then
            battle_inspect.hover = target
        elseif battle_inspect.hover and battle_inspect.hover.path == path then
            battle_inspect.hover = nil
        end
        render_battle_inspect(vm)
        return true
    end
    -- END SOLO SINGLE ROOT

    return wire_control(bindings, path, hit, function(listeners)
        local function listen(event, callback)
            bind_ev(hit, event, function(...)
                if redraw_pending then
                    if event == CLICK and common.is_displayed(hit) then dispatch(path) end
                    return
                end
                if raw_client and raw_client.screen == "shop" and raw_client.battle_menu_open then return end
                callback(...)
            end, listeners)
        end
        if ENTER then
            listen(ENTER, function()
                -- BEGIN SOLO SINGLE ROOT
                if inspect(ENTER) then return end
                -- END SOLO SINGLE ROOT
                if overlay_open() or drag or not raw_client or raw_client.screen ~= "shop" then return end
                if app and app.set_shop_hover and app.set_shop_hover(kind, real_idx()) then
                    ui_shop.refresh_tooltip(stage, pool, app.view_model())
                end
            end)
        end
        if EXIT then
            listen(EXIT, function()
                -- BEGIN SOLO SINGLE ROOT
                if inspect(EXIT) then return end
                -- END SOLO SINGLE ROOT
                if not raw_client or raw_client.screen ~= "shop" then return end
                if app and app.clear_shop_hover and app.clear_shop_hover(kind, real_idx()) then
                    if not drag and not overlay_open() then
                        ui_shop.refresh_tooltip(stage, pool, app.view_model())
                    end
                end
            end)
        end
        listen(DOWN, function(event)
            -- BEGIN SOLO SINGLE ROOT
            if inspect(DOWN, event and event.touchId) then return end
            -- END SOLO SINGLE ROOT
            if overlay_open() or not raw_client or raw_client.screen ~= "shop" then
                shop_presses = {}
                return
            end
            if raw_client.mode_intro_open then app.close_mode_intro() end
            local press = new_press(event and event.touchId)
            local cancelled = cancelled_shop_contacts(hit)
            if cancelled then cancelled[press.key] = nil end
        end)
        if BEGIN_DRAG then
            listen(BEGIN_DRAG, function(event)
                if overlay_open() or not raw_client or raw_client.screen ~= "shop" or drag then return end
                local touch = event and event.touchId
                local press = held_press(touch)
                if not press and cancelled_press(touch) then return end
                if raw_client.mode_intro_open then app.close_mode_intro() end
                local ri = press and press.index or real_idx()
                local vm = app.view_model()
                local src = drag_source_info(vm, kind, ri, idx)
                if not src then return end
                press = press or new_press(touch)
                press.moved = true
                local lx, ly = event_to_stage_pos(event)
                lx, ly = lx or src.base_x, ly or src.base_y
                local is_server = vm and vm.hud and vm.hud.authority == "server"
                local tk, ti = hit_test_drop(lx, ly, kind, src.item, is_server)
                local candidate = {
                    press = press, kind = kind, index = ri, slot_idx = idx,
                    session = raw_client.session, round = vm.shop.round,
                    tag = src.tag, base_x = src.base_x, base_y = src.base_y, item = src.item,
                    x = lx, y = ly, target_kind = tk, target_idx = ti,
                }
                if not can_preview_shop_drag(vm, candidate) then return end
                ui_shop.begin_drag(app, candidate, is_server)
                drag = candidate
                if audio then audio.play("select", raw_client.settings.sound_enabled) end
                ui_shop.render_drag_preview(stage, pool, vm, drag, feedback_ttl > 0)
            end)
        end
        if DRAG then
            listen(DRAG, function(event)
                if not owns_drag(event) or overlay_open() or not raw_client or raw_client.screen ~= "shop" then return end
                drag.expires = nil
                local vm = app.view_model()
                if not can_preview_shop_drag(vm, drag) then return end
                local lx, ly = event_to_stage_pos(event)
                if lx and ly then
                    drag.x, drag.y = lx, ly
                    local is_server = vm and vm.hud and vm.hud.authority == "server"
                    drag.target_kind, drag.target_idx = hit_test_drop(lx, ly, drag.kind, drag.item, is_server)
                end
                ui_shop.render_drag_preview(stage, pool, vm, drag, feedback_ttl > 0)
            end)
        end
        if END_DRAG then
            listen(END_DRAG, function(event)
                local touch = event and event.touchId
                local old = ambiguous_end(touch)
                if old or not owns_drag(event) then
                    local cancelled = cancelled_shop_contacts(hit)
                    if not cancelled then return end
                    local press = old or cancelled[touch]
                    local anonymous = cancelled[hit]
                    if not press and anonymous and anonymous.moved and not shop_presses[touch] then
                        -- The ID may first arrive in the terminal callback or its trailing Click.
                        press = anonymous
                        if touch ~= nil then number_shop_press(cancelled, press, touch) end
                    end
                    if press and not press.ended_order and not press.expires then
                        cancelled_shop_order = cancelled_shop_order + 1
                        press.ended_order = cancelled_shop_order
                    end
                    return
                end
                local d, press = drag, drag.press
                drag = nil
                -- An accepted release can supply the ID that Down and BeginDrag omitted.
                if touch ~= nil and press.touch == nil and shop_presses[press.key] == press
                    and not shop_presses[touch] then
                    number_shop_press(shop_presses, press, touch)
                end
                local lx, ly = event_to_stage_pos(event)
                local vm = app.view_model()
                local is_server = vm and vm.hud and vm.hud.authority == "server"
                local target_kind, target_idx = hit_test_drop(lx, ly, d.kind, d.item, is_server)
                dispatch(path, function()
                    ui_shop.clear_drag_preview(stage, pool, vm, {show_fb = feedback_ttl > 0, drag = d})
                    if not overlay_open() and raw_client and raw_client.screen == "shop" and target_kind
                        and ((d.kind == "reward" and vm.hud and vm.hud.authority == "server") or same_drag_source(vm, d)) then
                        local same_team = d.kind == "team" and target_kind == "team" and d.index == target_idx
                        if not same_team then return app.drop_shop_item(d.kind, d.index, target_kind, target_idx) end
                    end
                    if d.kind == "food" and app.clear_selection then app.clear_selection() end
                    if audio then audio.play("cancel", raw_client.settings.sound_enabled) end
                end)
            end)
        end
        listen(CLICK, function(event)
            local touch = event and event.touchId
            -- BEGIN SOLO SINGLE ROOT
            if inspect(CLICK, touch) then return end
            -- END SOLO SINGLE ROOT
            local press = held_press(touch, true)
            if press then
                if not drag or drag.press ~= press then shop_presses[press.key] = nil end
                if press.moved then return end
            else
                local by_contact = cancelled_shop_contacts(hit)
                if touch == nil and suppress_anonymous_shop_click(by_contact, hit) then return end
                local cancelled = touch ~= nil and by_contact and by_contact[touch]
                if not cancelled and touch ~= nil and not shop_presses[touch] then
                    local anonymous = by_contact and by_contact[hit]
                    if anonymous and anonymous.ended_order then
                        number_shop_press(by_contact, anonymous, touch)
                        cancelled = anonymous
                    end
                end
                if cancelled then
                    complete_cancelled_shop_press(by_contact, cancelled)
                    return
                end
                local other = touch ~= nil and find_shop_press(shop_presses, hit)
                if other and not other.moved and other.touch ~= nil then return end
            end
            if overlay_open() or not raw_client or raw_client.screen ~= "shop" then return end
            dispatch(path, function()
                if raw_client.mode_intro_open then app.close_mode_intro() end
                local ok, tag = app.click_shop_slot(kind, press and press.index or real_idx())
                if ok and tag == "selected" then audio.play("select", raw_client.settings.sound_enabled)
                elseif ok and tag == "deselected" then audio.play("cancel", raw_client.settings.sound_enabled) end
            end)
        end)
    end)
end

local function start_solo_mode(mode, intent)
    local ok, reason
    if intent then ok, reason = app.confirm_solo_abandon(intent)
    else ok, reason = app.start_mode(mode) end
    if not ok then
        if reason ~= "stale_confirmation" and reason ~= "action_in_progress" then log_err("start_solo_mode", reason) end
        return false
    end
    standings_open, food_offset, last_shop_round, feedback_ttl = false, 0, nil, 0
    return true
end

local CLOSE_DUPLICATE_CLICK_TTL = 2

local function mark_stale_close_click(touch)
    local expires = idle_clock + CLOSE_DUPLICATE_CLICK_TTL
    close_down[touch] = expires
    next_close_expiry = next_close_expiry or expires
end

local function expire_close_presses()
    local retained = {}
    next_close_expiry = nil
    for touch, press in pairs(close_down) do
        local expires = type(press) == "number" and press or nil
        if not expires or idle_clock < expires then
            retained[touch] = press
            if expires and (not next_close_expiry or expires < next_close_expiry) then
                next_close_expiry = expires
            end
        end
    end
    close_down = retained
end

local function install_modal_click(hit, fn, path)
    local ok, result = pcall(hit.AddCursorEventListener, hit, CLICK, fn)
    if ok and result ~= false then return true end
    pcall(hit.RemoveCursorEventListener, hit, CLICK, fn)
    diagnostic("bind", path, "register", ok and "listener rejected" or result)
    return false
end

local function clear_close_hit()
    local binding = close_binding
    close_binding = nil
    if binding and binding.hit.alive ~= false then
        pcall(binding.hit.RemoveCursorEventListener, binding.hit, CLICK, binding.click)
    end
end

update_close_hit = function()
    if app.team_name_picker() then clear_close_hit(); return end
    local owner
        -- BEGIN SOLO SINGLE ROOT
        = page_phase.unlock
        -- END SOLO SINGLE ROOT
    local hit = overlay_root and common.find_overlay_child(stage, "Overlays/BtnCloseHit")
    if close_binding and close_binding.owner == owner and same_control(close_binding.hit, hit) then return end
    clear_close_hit()
    if not hit then
        if overlay_open() then error("Stage2/Overlays/BtnCloseHit missing") end
        return
    end

    local binding = {hit = hit, owner = owner, generation = {}}
    function binding.click(event)
        local touch = event and event.touchId
        local pressed = touch ~= nil and close_down[touch] or nil
        if close_binding ~= binding then
            if pressed == binding.generation then mark_stale_close_click(touch) end
            return
        end
        if pressed and pressed ~= binding.generation then
            -- Keep held contacts until their first stale click. Duplicates keep that deadline.
            if type(pressed) == "table" then mark_stale_close_click(touch) end
            return
        end
        if touch ~= nil then close_down[touch] = nil end
        if app.team_name_picker() then return end
        -- BEGIN SOLO SINGLE ROOT
        if page_phase.unlock ~= owner then return end
        -- END SOLO SINGLE ROOT

        dispatch("Overlays/BtnCloseHit", function()
            if not friend_duel and raw_client.confirm_abandon then app.close_abandon()
            else
                cancel_shop_input(feedback_ttl > 0)
                close_all_overlays()
            end
        end)
    end
    if not install_modal_click(hit, binding.click, "Stage2/Overlays/BtnCloseHit") then
        if overlay_open() then error("modal close listener unavailable") end
        return
    end
    close_binding = binding
end

local function clear_confirm_hit()
    local binding = confirm_binding
    confirm_binding = nil
    if binding and binding.hit.alive ~= false then
        pcall(binding.hit.RemoveCursorEventListener, binding.hit, CLICK, binding.click)
    end
end

update_confirm_hit = function(kind, owner)
    if kind == "exit" and not friend_duel then owner = raw_client.session end
    local hit = kind and overlay_root and common.find_overlay_child(stage, "Overlays/BtnConfirmHit")
    if confirm_binding and confirm_binding.kind == kind and confirm_binding.owner == owner
        and same_control(confirm_binding.hit, hit) then return end
    clear_confirm_hit()
    if not kind then return end
    if not hit then error("Stage2/Overlays/BtnConfirmHit missing") end

    -- Keep the rendered owner in this listener even if delivery is queued past removal.
    confirm_generation = confirm_generation + 1
    local binding = {hit = hit, kind = kind, owner = owner, generation = confirm_generation}
    function binding.click(event)
        if confirm_binding ~= binding or rendering or dispatching then return end
        local touch = event and event.touchId
        local pressed = touch ~= nil and confirm_down[touch] or nil
        if pressed ~= nil then
            if pressed ~= binding.generation then return end
            confirm_down[touch] = nil
        end
        if app.team_name_picker() then return end
        dispatch("Overlays/BtnConfirmHit", function()
            if kind ~= "abandon" or friend_duel then cancel_shop_input(false) end
            if kind == "abandon" then
                if raw_client.confirm_abandon ~= owner then return end
                if online_ctl then
                    app.close_abandon()
                    return online_ctl.confirm_abandon(owner)
                end
                return start_solo_mode(owner.target, owner)
            elseif kind == "exit" then
                if not raw_client.exit_open or (solo_terminal_exit and not solo_terminal_exit.retry) then return end
                if not friend_duel and (raw_client.screen ~= "lobby" or raw_client.session ~= owner) then return end
                app.toggle_exit(false); if audio then audio.stop() end
                local exit_info = solo_terminal_exit and solo_terminal_exit.info or app.exit_qualification()
                if online_ctl and online_ctl.request_exit_stage then online_ctl.request_exit_stage(exit_info)
                else send_solo_exit(exit_info) end
            elseif kind == "lobby" then
                if not raw_client.confirm_lobby_open then return end
                close_all_overlays(); return_to_lobby()
            elseif kind == "settings_close" then
                if not raw_client.settings_open or raw_client.settings_more ~= owner then return end
                close_all_overlays()
            end
        end)
    end
    if not install_modal_click(hit, binding.click, "Stage2/Overlays/BtnConfirmHit") then
        error("modal confirm listener unavailable")
    end
    confirm_binding = binding
end

local function select_solo_mode(mode)
    -- Solo mode selection completes locally without waiting on network; when online_ctl is present,
    -- routing through it also clears friend_duel_intent and best-effort cancels stale AP_FriendReady.
    if online_ctl then
        if app.can_continue() and not require_overlay("confirm", true) then return end
        return online_ctl.request_mode(mode)
    end
    local action = app.solo_mode_action(mode)
    if action == "resume" then return app.continue_match() end
    if action == "confirm" then
        return require_overlay("confirm", true) and app.open_abandon(mode)
    end
    if action == "start" then return start_solo_mode(mode) end
    return false
end

local function request_friend_duel()
    if online_ctl then
        local _, reason, message = online_ctl.request_mode("friend_duel")
        lobby_unavailable = reason == "no_transport" and message or nil
    else
        lobby_unavailable = "千星联机暂不可用，请重新进入关卡后重试。"
        app.report_online_error(lobby_unavailable)
    end
end

local function wire_overlay_stage()
    local missing
    ui_overlays.wire_overlay_hits(stage, {
        CLICK = CLICK,
        DOWN = DOWN,
        bind_ev = function(node, event, fn, path)
            if not wire_control(overlay_bindings, path, node, function(listeners)
                bind_ev(node, event, fn, listeners)
                if event == DOWN then bind_button_hover(node, path, true, listeners, common.is_displayed) end
            end) then missing = true end
        end,
        on_node_click = function(node, path, fn, name_action, can_click)
            if not on_node_click(node, path, fn, name_action, can_click, true) then missing = true end
        end,
        on_settlement_replay = function()
            if raw_client.last_settlement and raw_client.last_settlement.can_replay_battle then
                if audio then audio.stop() end
                app.replay_battle()
            end
        end,
        on_settlement_next = function()
            food_offset, last_shop_round, feedback_ttl = 0, nil, 0
            local st = raw_client.last_settlement
            if st and st.authority == "server" then
                if st.ended then request_return_to_lobby()
                elseif st.can_next_round then app.next_round()
                else
                    app.ack_settlement()
                    if online_ctl then online_ctl.sync() end
                end
            elseif st and st.can_next_round then
                -- BEGIN SOLO SINGLE ROOT
                if single_root then
                    if require_overlay("curtain", true) then
                        page_phase.shift = {elapsed = 0, owner = raw_client.session}
                    end
                    return
                end
                -- END SOLO SINGLE ROOT
                app.next_round()
            else app.restart() end
        end,
        on_settlement_fast_forward = function()
            local st = raw_client.last_settlement
            if st and st.can_fast_forward then
                app.fast_forward_room()
                standings_open = true
            elseif st and st.mode == "solo_room" and st.room_ended then
                standings_open = true
            end
        end,
        can_settlement_next = function() return raw_client.screen == "settlement" end,
        on_battle_replay = function()
            if audio then audio.stop() end
            if app.replay_battle then app.replay_battle() end
        end,
        on_return_lobby = request_return_to_lobby,
        -- BEGIN SOLO SINGLE ROOT
        on_settlement_menu = single_root and request_match_menu,
        on_match_abandon = single_root and function()
            if not require_overlay("confirm", true) or not app.open_abandon() then return end
            app.toggle_battle_menu(false)
            if raw_client.screen == "battle" and audio then audio.stop() end
        end,
        -- END SOLO SINGLE ROOT
        on_codex_close = function() app.close_petpedia() end,
        -- BEGIN SOLO SINGLE ROOT
        on_compendium_section = single_root and function(section)
            reset_press_pops()
            return app.select_compendium_section(section)
        end,
        on_compendium_slot = single_root and app.select_compendium_slot,
        -- END SOLO SINGLE ROOT
        on_codex_tab = function(category)
            app.set_petpedia_filter({category = category, clear_tier = true, page = 1})
        end,
        on_codex_tier = function(tier)
            local st = raw_client.petpedia_state
            if st.tier == tier then
                app.set_petpedia_filter({clear_tier = true, page = 1})
            else
                local cat = st.category
                if tier == 0 and cat ~= "all" and cat ~= "perks" then cat = "all"
                elseif tier >= 1 and cat == "perks" then cat = "all" end
                app.set_petpedia_filter({category = cat, tier = tier, page = 1})
            end
        end,
        on_codex_prev_page = function()
            local p = raw_client.petpedia_state.page or 1
            if p > 1 then app.set_petpedia_filter({page = p - 1}) end
        end,
        on_codex_next_page = function()
            local vm, p = app.view_model(), raw_client.petpedia_state.page or 1
            if vm.petpedia and p < vm.petpedia.total_pages then app.set_petpedia_filter({page = p + 1}) end
        end,
        on_codex_card = function(i)
            local vm = app.view_model()
            local it = vm.petpedia and vm.petpedia.items and vm.petpedia.items[i]
            if it then app.select_petpedia_item(it.id, it.art_kind) end
        end,
        on_codex_level = function(level) app.set_petpedia_filter({level = level}) end,
        on_scrim_click = function(event)
            if not overlay_open() then return end
            if app.team_name_picker() or (raw_client and (raw_client.confirm_abandon or raw_client.confirm_lobby_open or raw_client.exit_open)) then
                return
            end
            local lx, ly = event_to_stage_pos(event)
            local hw, hh = 320, 210
            if raw_client and raw_client.settings_open then
                hw, hh = raw_client.settings_more and 250 or 220, raw_client.settings_more and 222 or 135
            elseif standings_open then
                hw, hh = 310, 300
            end
            if lx and ly and math.abs(lx) <= hw and math.abs(ly) <= hh then return end
            if standings_open or (raw_client and (raw_client.settings_open or raw_client.guide_open)) then
                cancel_shop_input(feedback_ttl > 0)
                close_all_overlays()
                refresh_all()
            end
        end,
        on_confirm_down = function(event)
            local touch = event and event.touchId
            if confirm_binding and touch ~= nil then confirm_down[touch] = confirm_binding.generation end
            if confirm_binding then trigger_press_pop("Overlays/BtnConfirmHit", true) end
        end,
        on_close_down = function(event)
            local touch = event and event.touchId
            if close_binding and touch ~= nil then close_down[touch] = close_binding.generation end
            if close_binding then trigger_press_pop("Overlays/BtnCloseHit", true) end
        end,
        on_name_commit = function() app.confirm_team_name() end,
        on_name_word = name_word,
        on_toggle_sound = function()
            if not raw_client.settings_more then
                app.update_settings({default_speed = 1})
                return
            end
            local nxt = AUDIO_CYCLE[raw_client.settings.audio_mode or "all"] or "all"
            app.update_settings({audio_mode = nxt})
            if not raw_client.settings.sound_enabled and audio then audio.stop() end
            sync_bgm(true)
        end,
        on_toggle_shake = function()
            if not raw_client.settings_more then
                app.update_settings({default_speed = 2})
                return
            end
            app.update_settings({screen_shake = not raw_client.settings.screen_shake})
        end,
        on_toggle_flash = function()
            if not raw_client.settings_more then return end
            local settings = raw_client.settings
            local reduced = settings.reduce_flash
            -- BEGIN SOLO SINGLE ROOT
            if reduced == nil then reduced = settings.screen_shake == false end
            -- END SOLO SINGLE ROOT
            app.update_settings({reduce_flash = not reduced})
        end,
        on_toggle_speed = function()
            if not raw_client.settings_more then
                app.update_settings({default_speed = 3})
                return
            end
            local sp = raw_client.settings.default_speed or 1
            app.update_settings({default_speed = sp == 1 and 2 or sp == 2 and 3 or 1})
        end,
        on_toggle_tips = function()
            if not raw_client.settings_more then return end
            app.update_settings({beginner_tips = not raw_client.settings.beginner_tips})
        end,
        on_toggle_extra = function()
            if app.toggle_settings_more then app.toggle_settings_more() end
        end,
    })
    return not missing
end

local overlay_bindings_incomplete
poll_overlay_stage = function(recheck)
    overlay_probe_at = idle_clock + 0.25
    local s2 = common.refresh_overlay_stage(stage, single_root and single_root.overlay)
    local changed = (s2 or overlay_root) and not same_control(overlay_root, s2)
    if changed then
        unbind_all(overlay_bindings)
        clear_confirm_hit()
        clear_close_hit()
    end
    overlay_root = s2
    local repaired = false
    if s2 and (changed or recheck or overlay_bindings_incomplete) then
        local complete = wire_overlay_stage()
        repaired = complete and overlay_bindings_incomplete
        overlay_bindings_incomplete = not complete
        if changed then common.apply_9slice_plates(stage, s2) end
    end
    return changed or repaired
end

local OVERLAY_REQUIRED = {
    close = {"Overlays/BtnCloseHit"},
    confirm = {"Overlays/BtnCloseHit", "Overlays/BtnConfirmHit"},
    settings = {"Overlays/BtnCloseHit", "Overlays/BtnConfirmHit", "Overlays/SettingsBody/ToggleExtraHit"},
    name = {"Overlays/ScrimHit", "Overlays/NameCommitHit",
        "Overlays/SettingsBody/ToggleSoundHit", "Overlays/SettingsBody/ToggleShakeHit", "Overlays/SettingsBody/ToggleFlashHit",
        "Overlays/SettingsBody/ToggleSpeedHit", "Overlays/SettingsBody/ToggleTipsHit", "Overlays/SettingsBody/ToggleExtraHit"},
    petpedia = {"PetpediaFront/CodexTabs/BtnCloseHit"},
    settlement = {"SettlementFront/BtnNextRoundHit", "SettlementFront/BtnToLobbyHit"},
    battle_menu = {"BattleMenu/BtnBattleReplayHit", "BattleMenu/BtnBattleLobbyHit"},
    -- BEGIN SOLO SINGLE ROOT
    curtain = {"Overlays/ScrimHit", "Overlays/BtnCloseHit"},
    -- END SOLO SINGLE ROOT
}

require_overlay = function(capability, recheck)
    if recheck then poll_overlay_stage(true); overlay_probes = single_root and 0 or 16 end
    if not overlay_root or not common.is_displayed(overlay_root) then
        diagnostic("mount", "Stage2", "discover", "overlay root unavailable", capability)
        return false
    end
    -- BEGIN SOLO SINGLE ROOT
    if single_root and capability == "battle_menu" and not overlay_bindings["BattleMenu/BtnMatchAbandonHit"] then
        return false
    end
    -- END SOLO SINGLE ROOT
    for _, path in ipairs(OVERLAY_REQUIRED[capability]) do
        local record = overlay_bindings[path]
        if not record or record.node.alive == false then
            diagnostic("preflight", "Stage2/" .. path, "required", "required listener unavailable", capability)
            return false
        end
    end
    return true
end

local function wire_all()
    -- Lobby: solo_room and arena ALWAYS start locally; friend_duel only wired when compile-time switch is ON.
    for path, mode in pairs(solo_mode_hits) do
        on_click(path, function() return select_solo_mode(mode) end, nil, function()
            return friend_duel or app.can_select_solo_mode()
        end)
    end
    -- BEGIN FRIEND DUEL
    if friend_duel then
        on_click("LobbyFront/BtnDuelHit", function() request_friend_duel() end)
        on_click("LobbyFront/BtnContinueHit", function()
            if online_ctl then online_ctl.handle_continue_or_cancel() elseif app.can_continue() then app.continue_match() end
        end)
        on_click("LobbyFront/BtnAbandonHit", function()
            if require_overlay("confirm", true) and online_ctl then online_ctl.request_abandon() end
        end)
    end
    -- END FRIEND DUEL
    local function open_codex()
        if require_overlay("petpedia", true) then
            standings_open = false
            app.open_petpedia({category = "all", clear_tier = true, page_size = 10, page = 1})
        end
    end
    on_click("LobbyFront/BtnCodexHit", open_codex)
    on_click("LobbyFront/BtnGuideHit", function() if require_overlay("close", true) then app.toggle_guide(true) end end)
    on_click("LobbyFront/BtnSettingsHit", function() if require_overlay("settings", true) then app.open_settings() end end)
    on_click("LobbyFront/BtnExitHit", function()
        if require_overlay("confirm", true) then app.toggle_exit(true) end
    end)

    -- Top HUD (BtnLobby opens safe confirmation modal while in-match)
    on_click("TopHud/BtnStandingsHit", function()
        if raw_client and raw_client.session and raw_client.session.mode == "arena" then return end
        if not require_overlay("close", true) then return end
        standings_open = not standings_open
    end)
    on_click("TopHud/BtnCodexHit", open_codex)
    on_click("TopHud/BtnSettingsHit", function()
        if not require_overlay("settings", true) then return end
        standings_open = false
        if raw_client and raw_client.screen == "battle" and audio then audio.stop() end
        app.open_settings()
    end)
    on_click("TopHud/BtnLobbyHit", function()
        if raw_client and raw_client.screen == "battle" and app.toggle_battle_menu then
            if require_overlay("battle_menu", true) then app.toggle_battle_menu() end
        else
            -- BEGIN SOLO SINGLE ROOT
            if single_root then return request_match_menu() end
            -- END SOLO SINGLE ROOT
            request_return_to_lobby()
        end
    end)

    -- Shop slots & dock CTAs
    for i = 1, 5 do
        wire_shop_slot("TeamFront/Team" .. i .. "/Hit", "team", i)
        wire_shop_slot("OfferFront/Offer" .. i .. "/Hit", "pet", i)
    end
    for i = 1, 2 do wire_shop_slot("OfferFront/Food" .. i .. "/Hit", "food", i) end
    wire_shop_slot("OfferFront/Reward1/Hit", "reward", 1)
    on_click("ShopFront/BtnFoodNextHit", function()
        if overlay_open() or not raw_client or raw_client.screen ~= "shop" then return end
        if raw_client.mode_intro_open then app.close_mode_intro() end
        local shop = app.view_model().shop
        local foods = shop and shop.foods or {}
        local total = ui_shop.food_slot_count(foods)
        local next_offset = 0
        if total > 2 then
            local offset = food_offset
            for _ = 1, total do
                offset = (offset + 2) % total
                local first, second = foods[offset + 1], foods[offset + 2]
                if (first and not first.empty) or (second and not second.empty) then
                    next_offset = offset
                    break
                end
            end
        end
        page_food(next_offset)
    end)
    on_click("ShopFront/BtnRerollHit", function() food_offset = 0; app.reroll() end)
    -- BEGIN FRIEND DUEL
    on_click("ShopFront/BtnCtxPrimaryHit", function()
        local sel = raw_client.shop_ctrl and raw_client.shop_ctrl.selection
        local shop_vm = sel and app.view_model().shop
        if not shop_vm then return end
        if sel.kind == "food" then
            local fo = shop_vm.foods and shop_vm.foods[sel.index]
            if fo and not fo.empty and fo.auto_target then app.feed_food(sel.index, nil) end
        elseif sel.kind == "pet" or sel.kind == "reward" then
            local offer = (sel.kind == "reward" and shop_vm.rewards or shop_vm.pets)[sel.index]
            if not offer or offer.empty then return end
            app.drop_shop_item(sel.kind, sel.index, "team", offer.quick_target or 1)
        end
    end)
    -- END FRIEND DUEL
    on_click("ShopFront/BtnCtxActionHit", function()
        local sel = raw_client.shop_ctrl and raw_client.shop_ctrl.selection
        if not sel then return end
        if sel.kind == "team" then
            app.sell_pet(sel.index)
        elseif sel.kind == "pet" or sel.kind == "food" or sel.kind == "reward" then
            app.toggle_freeze(sel.kind, sel.index)
        end
    end)
    on_click("ShopFront/BtnCoachSkipHit", function()
        feedback_ttl = 0
        if app.clear_last_feedback then app.clear_last_feedback() end
        if app.skip_coach then app.skip_coach() end
        if audio then audio.play("cancel", raw_client.settings.sound_enabled) end
    end)
    on_click("ShopFront/BtnBattleHit", function()
        standings_open = false
        return app.request_battle(function() return require_overlay("name", true) end)
    end, nil, function()
        return not app.room_battle_input_blocked()
    end)

    -- Battle Playback (O4 5-key bar: REWIND / PAUSE-PLAY / AUTOPLAY / SPEED / SKIP)
    on_click("BattleFront/BtnPrevHit", function()
        if audio then audio.stop() end
        app.rewind_battle()
    end)
    on_click("BattleFront/BtnPauseHit", function()
        if app.toggle_battle_menu then app.toggle_battle_menu(false) end
        app.toggle_battle_pause()
        if raw_client and raw_client.battle_ctrl and raw_client.battle_ctrl.paused and audio then audio.stop() end
    end)
    on_click("BattleFront/BtnNextHit", function()
        if app.toggle_battle_menu then app.toggle_battle_menu(false) end
        app.toggle_battle_auto_play()
    end)
    on_click("BattleFront/BtnSpeedHit", function()
        local cur = raw_client.battle_ctrl and raw_client.battle_ctrl.speed or 1
        app.set_battle_speed(cur == 1 and 2 or cur == 2 and 3 or 1)
    end)
    on_click("BattleFront/BtnSkipHit", function()
        if audio then audio.stop() end
        app.skip_battle()
        local bc = raw_client and raw_client.battle_ctrl
        local cues = bc and ((bc.pending_sounds and #bc.pending_sounds > 0 and bc.pending_sounds) or bc.pending_sound)
        local is_champ = raw_client and raw_client.screen == "settlement"
            and raw_client.last_settlement and raw_client.last_settlement.victory == true
        play_battle_cues(cues, is_champ)
    end)

    overlay_probes = single_root and 0 or 16
    poll_overlay_stage(true)
end

function OnStart()
    if stage then OnDestroy() end
    root = script.object
    stage = root:GetChild("Stage")
    -- BEGIN SOLO SINGLE ROOT
    if client_pkg.solo_projection then
        single_root = client_pkg.ui_single_root.new(root, client_pkg.solo_projection)
        stage = single_root.stage
        common.refresh_overlay_stage(stage, single_root.overlay)
    end
    -- END SOLO SINGLE ROOT
    enabled = true
    script:EnableUpdate(true)
    print("AUTO_PETS_LOBBY client_start")
    safe_call("OnStart:9slice", function() common.apply_9slice_plates(stage, common.get_overlay_stage(stage)) end)
    local seed = math.tointeger(script:GetParam("seed")) or 7
    app = client_pkg.create_client({
        seed = seed, auto_enter_settlement = true, friend_duel = friend_duel,
        -- BEGIN SOLO SINGLE ROOT
        solo_compendium = single_root ~= nil,
        -- END SOLO SINGLE ROOT
    })
    raw_client = app.raw
    pool, audio = common.new_portrait_pool(stage, raw_client.art), common.new_audio()
    last_bgm_enabled, last_bgm_track = nil, nil
    if client_pkg.achievements and client_pkg.achievements.new then
        achievements_tracker = client_pkg.achievements.new({
            emit = emit_achievement_unlock,
            on_emit_error = function(slot, err) log_err("achievement " .. slot, err) end,
        })
    end
    -- BEGIN FRIEND DUEL
    if friend_duel and ui_online and client_pkg.online_bridge then
        safe_call("OnStart:online", function()
            online_ctl = ui_online.create({
                script = script, transport = make_entry_transport(), require_lifecycle = true,
                online_bridge_mod = client_pkg.online_bridge, app = app, raw_client = raw_client,
                on_mode_enter = function() standings_open, food_offset, last_shop_round, feedback_ttl = false, 0, nil, 0 end,
                on_refresh = function() safe_call("online:refresh", refresh_all) end,
            })
        end)
    end
    -- END FRIEND DUEL
    safe_call("OnStart:wire", wire_all); safe_call("OnStart:bgm", sync_bgm); safe_call("OnStart:refresh", refresh_all)
end

function OnEnable()
    if not (app and stage) then return end
    enabled = true
    script:EnableUpdate(true)
    if online_ctl then
        if online_ctl.attach and not online_ctl.is_connected() then online_ctl.attach() end
        if raw_client and raw_client.screen == "lobby" and online_ctl.query_lobby then online_ctl.query_lobby() end
    end
    safe_call("OnEnable:wire", wire_all); safe_call("OnEnable:bgm", sync_bgm); safe_call("OnEnable:refresh", refresh_all)
end

function OnDisable()
    enabled = false
    -- BEGIN SOLO SINGLE ROOT
    abort_single_root()
    battle_inspect, page_phase = {}, {}
    -- END SOLO SINGLE ROOT
    clear_confirm_hit()
    clear_close_hit()
    unbind_all(bindings)
    unbind_all(overlay_bindings)
    overlay_root, overlay_probes = nil, 0
    reset_press_pops()
    if audio then audio.stop() end
    cancel_shop_input(false)
    if online_ctl and online_ctl.detach then online_ctl.detach() end
    ui_shop.reset_juice(pool, stage)
    script:EnableUpdate(false)
end

-- BEGIN SOLO SINGLE ROOT
local function retry_aborted_projection()
    if render_retries > 0 then return end
    if page_phase.shift or page_phase.unlock then
        page_phase = {}
        refresh_all()
    elseif single_root then
        -- An aborted root has no cursor listeners left to request another redraw.
        render_retries, overlay_probe_at = 1, idle_clock + 2
    end
end
local function tick_page_phase(delta)
    local shift = page_phase.shift
    if shift then
        if raw_client.session ~= shift.owner then
            page_phase.shift, page_phase.unlock = nil, nil
            refresh_all()
        elseif not shift.committed and shift.elapsed >= CURTAIN_CLOSE then
            shift.committed, shift.elapsed = true, 0
            if not shift.battle and raw_client.screen == "settlement" then
                local ok, _, notice = app.next_round()
                if ok and notice and raw_client.screen == "shop" then
                    notice.owner = shift.owner
                    page_phase.unlock = notice
                end
            end
            refresh_all()
        elseif shift.committed and shift.elapsed + delta >= CURTAIN_OPEN then
            page_phase.shift = nil
            if page_phase.unlock then page_phase.unlock.shown_at = idle_clock end
            refresh_all()
        else
            shift.elapsed = math.min(shift.elapsed + delta, shift.committed and CURTAIN_OPEN or CURTAIN_CLOSE)
            ui_overlays.render_curtain(overlay_root, curtain_coverage(shift), false)
        end
    elseif page_phase.unlock then
        local notice = page_phase.unlock
        if raw_client.screen ~= "shop" or raw_client.session ~= notice.owner then
            page_phase.unlock = nil
            refresh_all()
        else
            ui_overlays.render_tier_unlock(stage, pool, notice, raw_client.pet_index, raw_client.settings, idle_clock - notice.shown_at)
        end
    else
        return false
    end
    return true
end
-- END SOLO SINGLE ROOT

function OnUpdate(dt)
    if not enabled or dispatching or rendering then return end
    local delta = math.max(0, dt or 0)
    idle_clock = idle_clock + delta
    tick_press_pops(delta)
    if next_close_expiry and idle_clock >= next_close_expiry then expire_close_presses() end
    if audio then safe_call("OnUpdate:audio", function() audio.tick(delta) end) end
    if online_ctl then safe_call("OnUpdate:online", function() online_ctl.update(delta) end) end
    if not (app and stage) then return end
    if render_retries == 0 and overlay_root and not common.is_displayed(overlay_root) then
        overlay_probes, overlay_probe_at = 16, idle_clock
    end
    if (overlay_probes > 0 or render_retries > 0) and idle_clock >= overlay_probe_at then
        safe_call("OnUpdate:wire_overlay", function()
            overlay_probes = math.max(0, overlay_probes - 1)
            if poll_overlay_stage() then refresh_all()
            elseif render_retries > 0 then
                render_retries, render_attempt = render_retries - 1, render_attempt + 1
                refresh_all(true)
            end
        end)
    end
    if redraw_pending then
        -- BEGIN SOLO SINGLE ROOT
        retry_aborted_projection()
        -- END SOLO SINGLE ROOT
        return
    end
    if achievements_tracker then achievements_tracker.retry_pending(idle_clock) end
    if app.record_play_time and raw_client and raw_client.screen ~= "petpedia" then
        app.record_play_time(delta)
    end
    dispatching = true
    local ok, err = pcall(function()
        -- BEGIN SOLO SINGLE ROOT
        if tick_page_phase(delta) then return end
        -- END SOLO SINGLE ROOT
        if raw_client.screen == "battle" then
            -- Abandonment freezes the current frame, including its already played cues.
            if raw_client.battle_ctrl.paused == true or raw_client.confirm_abandon then return end
            app.update(delta)
            local vm = app.battle_frame_view_model()
            local cues = vm.battle.sound_cues
            local result = raw_client.screen == "settlement" and raw_client.last_settlement
            play_battle_cues(cues and #cues > 0 and cues or vm.battle.sound_cue, result and result.victory == true)
            if raw_client.screen ~= "battle" then refresh_all() else draw_battle(vm) end
        elseif raw_client.screen == "shop" and not app.team_name_picker() then
            if feedback_ttl > 0 then
                feedback_ttl = math.max(0, feedback_ttl - delta)
                if feedback_ttl == 0 then ui_shop.expire_feedback(drag) end
            end
            if drag then
                ui_shop.advance_drag(delta, pool)
                if drag.expires and idle_clock >= drag.expires then
                    local d = drag
                    drag = nil
                    ui_shop.clear_drag_preview(stage, pool, nil, {drag = d, show_fb = feedback_ttl > 0})
                end
                return
            end
            if ui_shop.has_active_juice() then ui_shop.tick_juice(stage, pool, nil, delta) end
            if not raw_client.battle_menu_open and not overlay_open() and ui_shop.tick_coach then
                ui_shop.tick_coach(stage, nil, idle_clock, press_pops[BATTLE_HIT] ~= nil
                    or (hovered_button and hovered_button.path == BATTLE_HIT))
            end
        elseif raw_client.screen == "lobby" then
            ui_overlays.animate_lobby(pool, idle_clock)
        end
    end)
    dispatching = false
    if not ok then
        diagnostic("frame", nil, nil, err)
        refresh_all()
    end
end

function OnDestroy()
    OnDisable()
    if online_ctl then online_ctl.destroy() end
    standings_open, food_offset, last_shop_round, last_fb_seq, feedback_ttl = false, 0, nil, 0, 0
    confirm_down, close_down, cancelled_shop_presses = {}, {}, {}
    next_close_expiry, last_bgm_enabled, last_bgm_track, last_screen = nil, nil, nil, nil
    solo_terminal_exit, solo_exit_failed_session = nil, nil
    overlay_probe_at, render_retries, render_attempt = 0, 0, 0
    rendering, dispatching, redraw_pending = false, false, false
    operation, first_failure, diagnostic_times = 0, nil, {}
    common.refresh_overlay_stage()
    single_root = nil
    if pool then pool.clear_all() end
    app, raw_client, pool, audio, online_ctl, achievements_tracker, stage, root = nil, nil, nil, nil, nil, nil, nil, nil
end
