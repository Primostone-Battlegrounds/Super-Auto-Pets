-- Native Miliastra online signal controller for Turtle Pack v4 UI.
-- Uses literal signal names and typed AddInt/AddBool calls so scene_check_client
-- statically validates every client<->server signal with 0 errors and 0 warnings.
local M = {}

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
            -- BEGIN DIAGNOSTIC DUEL
            elseif name == "AP_DuelSnapshot" then
                script:RegisterServerSignalHandler("AP_DuelSnapshot", function(...) dispatch("AP_DuelSnapshot", ...) end)
            elseif name == "AP_DuelMarket" then
                script:RegisterServerSignalHandler("AP_DuelMarket", function(...) dispatch("AP_DuelMarket", ...) end)
            elseif name == "AP_DuelReplay" then
                script:RegisterServerSignalHandler("AP_DuelReplay", function(...) dispatch("AP_DuelReplay", ...) end)
            -- END DIAGNOSTIC DUEL
            elseif name == "AP_RoomView" then
                script:RegisterServerSignalHandler("AP_RoomView", function(...) dispatch("AP_RoomView", ...) end)
            elseif name == "AP_RoomBattle" then
                script:RegisterServerSignalHandler("AP_RoomBattle", function(...) dispatch("AP_RoomBattle", ...) end)
            elseif name == "AP_RoomReplay" then
                script:RegisterServerSignalHandler("AP_RoomReplay", function(...) dispatch("AP_RoomReplay", ...) end)
            end
        end,
        unregister = function(name)
            cbs[name] = nil
            if name == "AP_SessionToken" then
                script:UnregisterServerSignalHandler("AP_SessionToken")
            elseif name == "AP_GameLobby" then
                script:UnregisterServerSignalHandler("AP_GameLobby")
            -- BEGIN DIAGNOSTIC DUEL
            elseif name == "AP_DuelSnapshot" then
                script:UnregisterServerSignalHandler("AP_DuelSnapshot")
            elseif name == "AP_DuelMarket" then
                script:UnregisterServerSignalHandler("AP_DuelMarket")
            elseif name == "AP_DuelReplay" then
                script:UnregisterServerSignalHandler("AP_DuelReplay")
            -- END DIAGNOSTIC DUEL
            elseif name == "AP_RoomView" then
                script:UnregisterServerSignalHandler("AP_RoomView")
            elseif name == "AP_RoomBattle" then
                script:UnregisterServerSignalHandler("AP_RoomBattle")
            elseif name == "AP_RoomReplay" then
                script:UnregisterServerSignalHandler("AP_RoomReplay")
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
            -- BEGIN DIAGNOSTIC DUEL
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
            -- END DIAGNOSTIC DUEL
            elseif name == "AP_RoomRequest" then
                local s = game.ServerSignal("AP_RoomRequest")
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
                s:SendSignal()
            elseif name == "AP_StageExit" then
                local s = game.ServerSignal("AP_StageExit")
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
    local bridge, queued_switch, arena_switch

    local function enter(mode)
        if on_mode_enter then on_mode_enter(mode) end
        if mode == "arena" then return app.start_mode(mode) end
        local ok, reason = app.start_mode(mode, {online_bridge = bridge, require_online = true})
        if ok then app.sync_server_state("lobby") end
        return ok, reason
    end

    local function start(mode, fill)
        if mode == "arena" then return enter(mode) end
        return bridge.request_mode(mode, {fill = fill})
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
            -- STARTING reports provisional participation before the server assigns seats.
            if lb.starting then return end
            if lb.phase == 2 then
                queued_switch = nil
                return
            end
        end
        if session then app.abandon_match() end
        if lb.phase == 0 or lb.participant == 2 or lb.match_id > queued_switch.match_id then
            local target, fill = queued_switch.target, queued_switch.fill
            local can_start = target == "arena" or lb.phase == 0
            if target and not can_start and (lb.mode == "duel" or lb.phase ~= 2) then return end
            queued_switch = nil
            if target and can_start then
                start(target, fill)
            elseif target then
                bridge.set_feedback("其他玩家仍在对局，暂时无法开始新的联机对局。")
            end
        end
    end

    bridge = bridge_mod.new({
        transport = transport,
        require_lifecycle = opts.require_lifecycle,
        on_mode_started = function(mode, lb)
            local confirmed = arena_switch and arena_switch.source == raw_client.session
                and arena_switch.mode == mode and arena_switch.match_id == lb.match_id
            if confirmed then arena_switch = nil end
            if lb.lifecycle and ((app.can_continue() and not confirmed) or raw_client.exit_open or raw_client.settings_open
                or (raw_client.screen and raw_client.screen ~= "lobby")) then return end
            enter(mode)
            if on_refresh then on_refresh() end
        end,
        on_update = function(kind, payload)
            if kind == "action_timeout" then
                if raw_client.screen == "shop" and raw_client.session and raw_client.session.mode == "room" then
                    app.sync_server_state(kind)
                end
                if app.report_online_error then app.report_online_error(payload, kind) end
            elseif kind == "lobby" then
                if arena_switch and not payload.pending and (payload.last_reason > 0 or payload.phase == 0
                    or payload.match_id ~= arena_switch.match_id) then arena_switch = nil end
                apply_leave()
            else
                app.sync_server_state(kind, payload)
            end
            if on_refresh then on_refresh() end
        end,
        on_replay_mismatch = function(info)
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
        local st = bridge.lobby_state()
        local fill
        if mode ~= "arena" then
            if not st.connected then
                local message = "千星联机暂不可用，请重新进入关卡后重试。"
                if app.report_online_error then app.report_online_error(message) end
                return nil, "no_transport", message
            end
            if not st.lifecycle and st.mode == mode then
                if app.can_continue() and raw_client.session and raw_client.session.mode == mode then return app.continue_match() end
                local ok, reason = enter(mode)
                bridge.sync(false)
                return ok, reason
            end
            local ok, detail, message = bridge.check_mode(mode)
            if not ok then
                if message and detail == "action_in_progress" then bridge.set_feedback(message) end
                return ok, detail, message
            end
            fill = detail
        end
        if st.starting or st.pending or st.ending then
            bridge.set_feedback("正在处理对局请求，请稍候。")
            return nil, "action_in_progress"
        end
        if app.can_continue() or (st.lifecycle and st.phase == 2 and st.participant == 1) then
            return app.open_abandon(mode, fill)
        end
        return start(mode, fill)
    end

    function ctl.request_abandon()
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
        local target, fill = selection.target, selection.fill
        if target and target ~= "arena" then
            local ok, detail, message = bridge.check_mode(target, {fill = fill})
            if not ok then return ok, detail, message end
            fill = detail
        end
        local st = bridge.lobby_state()
        if st.lifecycle and (st.starting or st.ending or st.pending) then return nil, "action_in_progress" end
        if st.lifecycle and st.phase == 2 and st.participant == 1 then
            local switch = {target = target, fill = fill, match_id = st.match_id}
            queued_switch = switch
            local ok, reason = bridge.leave_match(target, fill, function(accepted)
                if queued_switch ~= switch then return end
                if not accepted then queued_switch = nil; return end
                switch.accepted = true
            end)
            if not ok and queued_switch == switch then queued_switch = nil end
            return ok, reason
        end
        local source = raw_client.session
        if st.lifecycle and target and target ~= "arena" and source and source.mode == "arena" then
            arena_switch = {source = source, mode = target, match_id = st.match_id + 1}
            local ok, reason, message = start(target, fill)
            if not ok then arena_switch = nil end
            return ok, reason, message
        end
        app.abandon_match()
        if target then return start(target, fill) end
        return true
    end

    function ctl.handle_continue_or_cancel()
        local st = bridge.lobby_state()
        if st.starting and not st.pending then return bridge.cancel_pending() end
        if app.can_continue() then
            arena_switch = nil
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

    function ctl.sync()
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

    function ctl.set_bgm(enabled, explicit)
        if bridge and bridge.is_connected() then
            return bridge.set_bgm(enabled == true, explicit)
        end
        return false
    end

    function ctl.request_exit_stage()
        return bridge and bridge.is_connected() and bridge.request_exit_stage() or false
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
            local watch_start = on_refresh and raw_client.screen == "shop"
            local was_starting = watch_start and app.room_battle_starting()
            bridge.update(dt, raw_client.screen == "lobby")
            if watch_start and not was_starting and app.room_battle_starting() then on_refresh() end
        end
    end

    function ctl.destroy()
        if bridge then bridge.destroy() end
    end

    if transport then bridge.connect() end
    return ctl
end

return M
