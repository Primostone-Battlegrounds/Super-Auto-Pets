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
            elseif name == "AP_DuelSnapshot" then
                script:RegisterServerSignalHandler("AP_DuelSnapshot", function(...) dispatch("AP_DuelSnapshot", ...) end)
            elseif name == "AP_DuelMarket" then
                script:RegisterServerSignalHandler("AP_DuelMarket", function(...) dispatch("AP_DuelMarket", ...) end)
            elseif name == "AP_DuelReplay" then
                script:RegisterServerSignalHandler("AP_DuelReplay", function(...) dispatch("AP_DuelReplay", ...) end)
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
            elseif name == "AP_DuelSnapshot" then
                script:UnregisterServerSignalHandler("AP_DuelSnapshot")
            elseif name == "AP_DuelMarket" then
                script:UnregisterServerSignalHandler("AP_DuelMarket")
            elseif name == "AP_DuelReplay" then
                script:UnregisterServerSignalHandler("AP_DuelReplay")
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
    local bridge

    bridge = bridge_mod.new({
        transport = transport,
        on_mode_started = function(mode, lb)
            if on_mode_enter then on_mode_enter(mode) end
            app.start_mode(mode, { online_bridge = bridge, require_online = true })
            app.sync_server_state("lobby", lb)
            if on_refresh then on_refresh() end
        end,
        on_update = function(kind, payload)
            if kind == "action_timeout" then
                if app.report_online_error then app.report_online_error(payload) end
            elseif kind ~= "lobby" then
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

    if transport then
        bridge.connect()
    end

    local ctl = { bridge = bridge }

    function ctl.is_connected()
        return bridge and bridge.is_connected() or false
    end

    function ctl.lobby_view()
        if not bridge or not bridge.is_connected() then return nil end
        return bridge.lobby_state()
    end

    function ctl.request_mode(mode)
        if bridge and bridge.is_connected() then
            local st = bridge.lobby_state()
            if st.mode == mode then
                if app.can_continue() and raw_client.session and raw_client.session.mode == mode then
                    app.continue_match()
                else
                    if on_mode_enter then on_mode_enter(mode) end
                    app.start_mode(mode, { online_bridge = bridge, require_online = true })
                    bridge.sync(false)
                end
                return true
            end
            if mode == "room" and st.confirm_fill then
                return bridge.confirm_bot_fill()
            end
            return bridge.request_mode(mode)
        end
        local message = "千星联机暂不可用，请重新进入关卡后重试。"
        if app.report_online_error then app.report_online_error(message) end
        return nil, "no_transport", message
    end

    function ctl.handle_continue_or_cancel()
        if bridge and bridge.is_connected() then
            local st = bridge.lobby_state()
            if st.pending then
                return bridge.cancel_pending()
            end
        end
        if app.can_continue() then
            return app.continue_match()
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

    function ctl.set_bgm(enabled)
        if bridge and bridge.is_connected() then
            return bridge.set_bgm(enabled == true)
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
            bridge.update(dt)
        end
    end

    function ctl.destroy()
        if bridge then bridge.destroy() end
    end

    return ctl
end

return M
