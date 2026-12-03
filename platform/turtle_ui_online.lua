-- Native Miliastra online signal controller for Turtle Pack v4 Friend 1v1 Duel.
-- Only bundled when compile-time switch friendDuel = true.
-- Public 8-player online matchmaking is permanently removed.
-- Solo modes (arena, solo_room) ALWAYS resolve locally BEFORE consulting any multiplayer bridge,
-- and are strictly isolated from all online events, timeouts, auth failures, or late packets.
local M = {}

local function is_solo_mode(mode)
    return mode == "arena" or mode == "solo_room"
end

local function make_literal_transport(script)
    if not script or not game or type(game.ServerSignal) ~= "function" then
        return nil
    end
    local cbs = {}
    local function dispatch(name, ...)
        local cb = cbs[name]
        if cb then return cb(...) end
    end
    return {
        register = function(name, cb)
            cbs[name] = cb
            if name == "AP_SessionToken" then
                script:RegisterServerSignalHandler("AP_SessionToken", function(...) dispatch("AP_SessionToken", ...) end)
            elseif name == "AP_GameLobby" then
                script:RegisterServerSignalHandler("AP_GameLobby", function(...) dispatch("AP_GameLobby", ...) end)
            elseif name == "AP_DuelSnapshot" then
                script:RegisterServerSignalHandler("AP_DuelSnapshot", function(...) dispatch("AP_DuelSnapshot", ...) end)
            elseif name == "AP_DuelMarket" then
                script:RegisterServerSignalHandler("AP_DuelMarket", function(...) dispatch("AP_DuelMarket", ...) end)
            elseif name == "AP_DuelReplay" then
                script:RegisterServerSignalHandler("AP_DuelReplay", function(...) dispatch("AP_DuelReplay", ...) end)
            end
        end,
        unregister = function(name)
            cbs[name] = nil
            if name == "AP_SessionToken" then
                script:UnregisterServerSignalHandler("AP_SessionToken")
            elseif name == "AP_GameLobby" then
                script:UnregisterServerSignalHandler("AP_GameLobby")
            elseif name == "AP_DuelSnapshot" then
                script:UnregisterServerSignalHandler("AP_DuelSnapshot")
            elseif name == "AP_DuelMarket" then
                script:UnregisterServerSignalHandler("AP_DuelMarket")
            elseif name == "AP_DuelReplay" then
                script:UnregisterServerSignalHandler("AP_DuelReplay")
            end
        end,
        send = function(name, fields)
            if name == "AP_AuthAction" then
                local s = game.ServerSignal("AP_AuthAction")
                s:AddInt(fields[1][2] or 0)
                s:AddInt(fields[2][2] or 0)
                s:AddInt(fields[3][2] or 0)
                s:AddInt(fields[4][2] or 0)
                s:AddInt(fields[5][2] or 0)
                s:AddInt(fields[6][2] or 0)
                s:AddInt(fields[7][2] or 0)
                s:AddInt(fields[8][2] or 0)
                s:AddInt(fields[9][2] or 0)
                s:AddInt(fields[10][2] or 0)
                s:AddInt(fields[11][2] or 0)
                s:SendSignal()
            elseif name == "AP_GameChooseMode" then
                local s = game.ServerSignal("AP_GameChooseMode")
                s:AddInt(fields[1][2] or 0)
                s:AddBool(fields[2][2] == true)
                s:AddInt(fields[3][2] or 0)
                s:AddInt(fields[4][2] or 0)
                s:SendSignal()
            elseif name == "AP_DuelRequest" then
                local s = game.ServerSignal("AP_DuelRequest")
                s:AddInt(fields[1][2] or 0)
                s:AddInt(fields[2][2] or 0)
                s:AddInt(fields[3][2] or 0)
                s:AddInt(fields[4][2] or 0)
                s:AddInt(fields[5][2] or 0)
                s:AddInt(fields[6][2] or 0)
                s:AddInt(fields[7][2] or 0)
                s:SendSignal()
            elseif name == "AP_AudioBgm" then
                local s = game.ServerSignal("AP_AudioBgm")
                s:AddBool(fields[1][2] == true)
                s:AddInt(fields[2] and fields[2][2] or 0)
                s:SendSignal()
            elseif name == "AP_StageExit" then
                local s = game.ServerSignal("AP_StageExit")
                s:AddInt(fields[1] and fields[1][2] or 0)
                s:AddBool(fields[2] and fields[2][2] == true or false)
                s:AddInt(fields[3] and fields[3][2] or 0)
                s:AddInt(fields[4] and fields[4][2] or 0)
                s:AddInt(fields[5] and fields[5][2] or 0)
                s:SendSignal()
            elseif name == "AP_AchievementUnlock" then
                local s = game.ServerSignal("AP_AchievementUnlock")
                s:AddInt(fields[1] and fields[1][2] or 0)
                s:SendSignal()
            end
        end,
    }
end

function M.create(opts)
    local bridge_mod = opts.online_bridge_mod
    local app = opts.app
    local raw_client = opts.raw_client
    local on_refresh = opts.on_refresh
    local on_mode_enter = opts.on_mode_enter
    local transport = opts.transport or make_literal_transport(opts.script)
    local bridge, queued_switch, solo_switch
    local friend_duel_intent = false

    local function is_solo_locked()
        local s = raw_client and raw_client.session
        return s ~= nil and is_solo_mode(s.mode)
    end

    local function enter(mode)
        if on_mode_enter then on_mode_enter(mode) end
        if is_solo_mode(mode) then
            friend_duel_intent = false
            solo_switch = nil
            return app.start_mode(mode)
        end
        local ok, reason = app.start_mode(mode, {online_bridge = bridge, require_online = true})
        if ok then
            friend_duel_intent = false
            app.sync_server_state("lobby")
        end
        return ok, reason
    end

    local function start(mode)
        if is_solo_mode(mode) then return enter(mode) end
        if mode ~= "friend_duel" then return nil, "invalid_mode" end
        friend_duel_intent = true
        local ok, reason, message = bridge.request_mode("friend_duel")
        if not ok then friend_duel_intent = false end
        return ok, reason, message
    end

    local function apply_leave()
        if not queued_switch then return end
        local lb = bridge.lobby_state()
        if lb.pending then return end
        local session = raw_client.session
        if not queued_switch.accepted
            or (session and session.match_id ~= queued_switch.match_id) then
            queued_switch = nil
            return
        end
        if lb.ending then return end
        if lb.match_id > queued_switch.match_id and lb.participant == 1 then
            if lb.starting then return end
            if lb.phase == 2 then
                queued_switch = nil
                return
            end
        end
        if session then app.abandon_match() end
        if lb.phase == 0 or lb.participant == 2 or lb.match_id > queued_switch.match_id then
            local target = queued_switch.target
            local can_start = is_solo_mode(target) or lb.phase == 0
            if target and not can_start and (lb.mode == "friend_duel" or lb.phase ~= 2) then return end
            queued_switch = nil
            if target and can_start then
                start(target)
            elseif target then
                bridge.set_feedback("其他玩家仍在对局，暂时无法开始新的联机对局。")
            end
        end
    end

    local function should_clear_solo_switch(payload)
        if not solo_switch or not payload or payload.pending then return false end
        if payload.friend_ready then return false end
        if payload.last_reason > 0 and payload.last_reason ~= 10 then return true end
        if payload.phase == 0 then return true end
        return payload.match_id ~= solo_switch.match_id
    end

    bridge = bridge_mod.new({
        transport = transport,
        require_lifecycle = opts.require_lifecycle,
        on_mode_started = function(mode, lb)
            if mode ~= "friend_duel" then return end
            local confirmed = solo_switch and solo_switch.source == raw_client.session
                and solo_switch.mode == mode and solo_switch.match_id == lb.match_id
            if confirmed then solo_switch = nil end
            -- Strict solo mode lock: never interrupt an active solo session unless explicitly confirmed via abandon.
            if is_solo_locked() and not confirmed then return end
            -- Friend 1v1 requires explicit user intent + 2 real participants present (present == 2 is only one condition).
            if not friend_duel_intent and not confirmed then
                if not (lb.lifecycle and lb.phase == 2 and lb.participant == 1 and raw_client.session == nil
                    and raw_client.screen == "lobby" and opts.allow_rejoin_on_boot == true) then
                    return
                end
            end
            if lb.present ~= 2 or lb.waiting ~= 0 then return end
            if lb.lifecycle and ((app.can_continue() and not confirmed) or raw_client.exit_open or raw_client.settings_open
                or (raw_client.screen and raw_client.screen ~= "lobby")) then return end
            enter(mode)
            if on_refresh then on_refresh() end
        end,
        on_update = function(kind, payload)
            -- Strict solo isolation: while a solo session is active, ignore all online updates, errors, timeouts,
            -- STARTING/ENDING transitions, auth failures, and late packets.
            if is_solo_locked() then
                if kind == "lobby" and payload then
                    if payload.present ~= 2 or payload.waiting > 0 then friend_duel_intent = false end
                    if should_clear_solo_switch(payload) then solo_switch = nil end
                end
                if on_refresh and raw_client.screen == "lobby" then on_refresh() end
                return
            end
            if kind == "action_timeout" then
                if raw_client.screen == "shop" and raw_client.session
                    and raw_client.session.authority == "server" then
                    app.sync_server_state(kind)
                end
                if app.report_online_error then app.report_online_error(payload, kind) end
            elseif kind == "lobby" then
                if payload and (payload.present ~= 2 or payload.waiting > 0) then
                    friend_duel_intent = false
                end
                if should_clear_solo_switch(payload) then solo_switch = nil end
                apply_leave()
            else
                app.sync_server_state(kind, payload)
            end
            if on_refresh then on_refresh() end
        end,
        on_replay_mismatch = function(info)
            if is_solo_locked() then return end
            local msg = string.format("第%d轮战斗回放校验不一致，已拒收异常结果。", info and info.round or 1)
            app.report_online_error(msg)
            if on_refresh then on_refresh() end
        end,
    })

    local ctl = { bridge = bridge }

    function ctl.is_connected()
        return bridge and bridge.is_connected() or false
    end

    function ctl.lobby_view()
        if not bridge or not bridge.is_connected() then return nil end
        return bridge.lobby_state()
    end

    function ctl.request_mode(mode)
        -- Solo modes (arena, solo_room) ALWAYS complete locally BEFORE consulting the multiplayer bridge!
        if is_solo_mode(mode) then
            friend_duel_intent = false
            solo_switch = nil
            local st = bridge.lobby_state()
            if st.connected and (st.friend_ready or (st.starting and st.participant == 1)) and not st.pending then
                pcall(bridge.cancel_pending)
            end
            if is_solo_locked() then
                if app.can_continue() then return app.open_abandon(mode) end
                return enter(mode)
            end
            if app.can_continue() or (st.lifecycle and st.phase == 2 and st.participant == 1) then
                if st.pending or st.ending then
                    bridge.set_feedback("正在处理对局请求，请稍候。")
                    return nil, "action_in_progress"
                end
                return app.open_abandon(mode)
            end
            return enter(mode)
        end
        if mode ~= "friend_duel" then return nil, "invalid_mode" end
        local st = bridge.lobby_state()
        if not st.connected then
            local message = "千星联机暂不可用，请重新进入关卡后重试。"
            if app.report_online_error then app.report_online_error(message) end
            return nil, "no_transport", message
        end
        if st.friend_ready then
            bridge.set_feedback("已准备 1v1，等待好友点击「好友 1v1」确认准备。")
            return nil, "waiting_friend_ready"
        end
        if not st.lifecycle and st.mode == "friend_duel" then
            if app.can_continue() and raw_client.session and raw_client.session.mode == "friend_duel" then
                return app.continue_match()
            end
            friend_duel_intent = true
            local ok, reason = enter("friend_duel")
            bridge.sync(false)
            return ok, reason
        end
        local ok, detail, message = bridge.check_mode("friend_duel")
        if not ok then
            if message and detail == "action_in_progress" then bridge.set_feedback(message) end
            return ok, detail, message
        end
        if st.starting or st.pending or st.ending then
            bridge.set_feedback("正在处理对局请求，请稍候。")
            return nil, "action_in_progress"
        end
        if app.can_continue() or (st.lifecycle and st.phase == 2 and st.participant == 1) then
            return app.open_abandon("friend_duel")
        end
        return start("friend_duel")
    end

    function ctl.request_abandon()
        if is_solo_locked() then
            if app.can_continue() then return app.open_abandon() end
            return nil, "no_active_match"
        end
        local st = bridge.lobby_state()
        if st.pending or st.starting or st.ending then
            bridge.set_feedback("正在处理对局请求，请稍候。")
            return nil, "action_in_progress"
        end
        if app.can_continue() or (st.lifecycle and st.phase == 2 and st.participant == 1) then
            return app.open_abandon()
        end
        return nil, "no_active_match"
    end

    function ctl.confirm_abandon(selection)
        local target = selection.target
        -- Pure local solo abandon/switch NEVER waits on or consults the server bridge.
        if is_solo_locked() and (target == nil or is_solo_mode(target)) then
            friend_duel_intent = false
            solo_switch = nil
            local st = bridge.lobby_state()
            if st.connected and st.friend_ready and not st.pending then
                pcall(bridge.cancel_pending)
            end
            app.abandon_match()
            if target then return enter(target) end
            return true
        end
        if target == "friend_duel" then
            local ok, detail, message = bridge.check_mode("friend_duel")
            if not ok then return ok, detail, message end
        end
        local st = bridge.lobby_state()
        if st.lifecycle and (st.starting or st.ending or st.pending) then return nil, "action_in_progress" end
        if st.lifecycle and st.phase == 2 and st.participant == 1 and not is_solo_locked() then
            local switch = {target = target, match_id = st.match_id}
            queued_switch = switch
            local ok, reason = bridge.leave_match(target, false, function(accepted)
                if queued_switch ~= switch then return end
                if not accepted then queued_switch = nil; return end
                switch.accepted = true
            end)
            if not ok and queued_switch == switch then queued_switch = nil end
            return ok, reason
        end
        local source = raw_client.session
        if st.lifecycle and target == "friend_duel" and source and is_solo_mode(source.mode) then
            solo_switch = {source = source, mode = target, match_id = st.match_id + 1}
            local ok, reason, message = start(target)
            if not ok then solo_switch = nil end
            return ok, reason, message
        end
        app.abandon_match()
        if target then return start(target) end
        return true
    end

    function ctl.handle_continue_or_cancel()
        local st = bridge.lobby_state()
        -- If player explicitly readied for Friend 1v1 (even while keeping a solo session as fallback),
        -- allow cancelling ready cleanly so they can return to their solo run or stay in lobby.
        if st.friend_ready and not st.pending and not st.cancel_pending then
            friend_duel_intent = false
            solo_switch = nil
            return bridge.cancel_pending()
        end
        -- Active solo session ALWAYS resumes locally first!
        if is_solo_locked() and app.can_continue() then
            solo_switch = nil
            return app.continue_match()
        end
        if st.cancel_pending then return false end
        if st.can_cancel_start then
            friend_duel_intent = false
            solo_switch = nil
            return bridge.cancel_pending()
        end
        if st.starting or st.start_pending then return false end
        if app.can_continue() then
            solo_switch = nil
            local ok = app.continue_match()
            if raw_client.session and raw_client.session.authority == "server" then bridge.sync(false) end
            return ok
        end
        if st.can_resume then
            local ok, reason = enter(st.mode)
            bridge.sync(false)
            return ok, reason
        end
        return false
    end

    function ctl.has_friend_duel_intent()
        return friend_duel_intent == true
    end

    function ctl.sync()
        if is_solo_locked() then return false end
        if bridge and bridge.is_connected() then
            return bridge.sync(false)
        end
        return false
    end

    function ctl.query_lobby()
        if bridge and bridge.is_connected() then
            return bridge.query_lobby()
        end
        return false
    end

    function ctl.set_bgm(enabled, explicit, track_id)
        if bridge and bridge.is_connected() then
            return bridge.set_bgm(enabled == true, explicit, track_id)
        end
        return false
    end

    function ctl.request_exit_stage(exit_info)
        return bridge and bridge.is_connected() and bridge.request_exit_stage(exit_info) or false
    end

    function ctl.unlock_achievement(slot_index)
        return bridge and bridge.is_connected() and bridge.unlock_achievement(slot_index) or false
    end

    function ctl.attach()
        if bridge and transport then
            return bridge.attach()
        end
        return false
    end

    function ctl.detach()
        if bridge then
            bridge.detach()
        end
    end

    function ctl.update(dt)
        if bridge and bridge.is_connected() then
            local watch_start = on_refresh and raw_client.screen == "shop" and not is_solo_locked()
            local was_starting = watch_start and app.room_battle_starting and app.room_battle_starting()
            bridge.update(dt, raw_client.screen == "lobby")
            if watch_start and not was_starting and app.room_battle_starting and app.room_battle_starting() then
                on_refresh()
            end
        end
    end

    function ctl.destroy()
        if bridge then bridge.destroy() end
    end

    if transport then bridge.connect() end
    return ctl
end

return M
