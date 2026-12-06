package.path = "src/?.lua;platform/?.lua;" .. package.path

local function fixture()
    local client = require("turtle_client_state").new()
    local app, handlers, commands = {}, {}, {}
    for _, method in ipairs({"start_mode", "sync_server_state", "can_continue",
        "continue_match", "open_abandon", "abandon_match"}) do
        app[method] = function(...) return client[method](client, ...) end
    end
    local starts, source_at_switch = 0, nil
    local ctl = require("turtle_ui_online").create({
        online_bridge_mod = require("turtle_online_bridge"),
        app = app,
        raw_client = client,
        require_lifecycle = true,
        allow_rejoin_on_boot = true,
        on_mode_enter = function(mode)
            if mode == "arena" then
                starts, source_at_switch = starts + 1, client.session
            end
        end,
        transport = {
            register = function(name, cb) handlers[name] = cb end,
            unregister = function(name) handlers[name] = nil end,
            send = function(name, fields)
                if name == "AP_GameChooseMode" then
                    commands[#commands + 1] = {fields[1][2], fields[3][2], fields[4][2]}
                end
            end,
        },
    })
    local function lobby(values) handlers.AP_GameLobby(nil, values) end
    local function duel(version, phase_id, life, stock)
        if stock then
            handlers.AP_DuelMarket(nil, {2 * 65536 + 1, version, stock})
        end
        handlers.AP_DuelSnapshot(nil, {2, 1, 2 * 65536 + 1, phase_id, false, false, 0, version, 1,
            phase_id == 2 and 2 or 0, 0, 60, 0, life, 5, 0})
    end
    assert(commands[1][1] == 0 and commands[1][2] == 1)
    lobby({2, 2, 0, 0, 0, 1, 2, 4, 4, 0, 2, 2, 1})
    local stock = {1, 1, 10, 0, 0, 0}
    for i = 7, 41 do stock[i] = 0 end
    duel(1, 0, 5, stock)
    local original = assert(client.session)
    assert(original.match_id == 2 and original.mode == "friend_duel" and client.screen == "shop")
    return {
        client = client, ctl = ctl, original = original, lobby = lobby, duel = duel, commands = commands,
        switches = function() return starts, source_at_switch end,
    }
end

local idle = {0, 2, 0, 0, 0, 3, 2, 0, 4, 2, 2, 0, 0}
local refused = {0, 2, 0, 4, 9, 2, 2, 0, 4, 2, 2, 0, 0}
local accepted = {2, 2, 0, 4, 0, 2, 2, 4, 4, 2, 2, 3, 2}

local function abandon(f)
    assert(f.client:return_to_lobby())
    assert(f.ctl.request_mode("arena"))
    assert(f.ctl.confirm_abandon(assert(f.client.confirm_abandon)))
    local cmd = f.commands[2]
    assert(cmd[1] == 4 and cmd[2] == 2 and cmd[3] == 2)
end

local function poll_idle(f)
    assert(f.ctl.query_lobby())
    assert(f.commands[3][1] == 0 and f.commands[3][2] == 3)
    f.lobby(idle)
    local view = f.ctl.lobby_view()
    assert(view.match_id == 2 and view.phase == 0 and view.participant == 0)
    assert(view.pending and f.client.session == f.original and f.switches() == 0,
        "poll completed an abandon without its ACK")
end

local cases = {
    {"ordinary return keeps the same resumable duel", function()
        local f = fixture()
        assert(f.client:return_to_lobby() and #f.commands == 1)
        assert(f.ctl.query_lobby())
        f.lobby({2, 2, 0, 0, 0, 2, 2, 4, 4, 0, 2, 2, 1})
        assert(f.ctl.lobby_view().can_resume and f.ctl.handle_continue_or_cancel())
        assert(f.client.session == f.original and f.client.screen == "shop" and f.switches() == 0)
    end},
    {"natural end followed by late refusal keeps terminal settlement", function()
        local f = fixture()
        abandon(f)
        f.duel(2, 2, 0)
        poll_idle(f)
        local settlement = assert(f.client.last_settlement)
        assert(settlement.ended)
        f.lobby(refused)
        local view = f.ctl.lobby_view()
        assert(not view.pending and view.last_reason == 9, "late refusal was not consumed")
        assert(view.phase == 0 and view.duel_reason == 0)
        f.lobby(refused)
        assert(f.ctl.query_lobby())
        f.lobby({0, 2, 0, 0, 0, 4, 2, 0, 4, 2, 2, 0, 0})
        assert(f.client.session == f.original and f.client.last_settlement == settlement and f.switches() == 0,
            "refusal did not cancel the queued switch")
    end},
    {"late success switches once and preserves the newer snapshot", function()
        local f = fixture()
        abandon(f)
        poll_idle(f)
        f.lobby(accepted)
        local view = f.ctl.lobby_view()
        assert(not view.pending and view.last_reason == 0, "late success was not consumed")
        assert(view.phase == 0 and view.participant == 0 and view.mode_id == 0)
        local arena = assert(f.client.session)
        local starts, source = f.switches()
        assert(arena.mode == "arena" and starts == 1 and source == nil)
        f.lobby(accepted)
        f.duel(99, 2, 0)
        assert(f.client.session == arena and f.switches() == 1 and f.ctl.bridge.match_state() == nil)
    end},
    {"late success behind a running poll waits for the next lobby update", function()
        local f = fixture()
        abandon(f)
        assert(f.ctl.query_lobby())
        f.lobby({2, 2, 0, 0, 0, 3, 2, 4, 4, 0, 2, 2, 1})
        f.lobby(accepted)
        local view = f.ctl.lobby_view()
        assert(not view.pending and view.phase == 2 and view.participant == 1)
        assert(not f.ctl.handle_continue_or_cancel() and f.client.session == nil and f.switches() == 0,
            "successful leave can still resume the cached duel")
        f.duel(99, 2, 0)
        assert(f.ctl.bridge.match_state() == nil, "old duel reply survived a successful leave ACK")
        assert(f.ctl.query_lobby())
        f.lobby({0, 2, 0, 0, 0, 4, 2, 0, 4, 2, 2, 0, 0})
        assert(f.client.session.mode == "arena" and f.switches() == 1)
    end},
    {"wrong-generation ACK cannot consume the live abandon", function()
        local f = fixture()
        abandon(f)
        poll_idle(f)
        local wrong = {table.unpack(accepted)}
        wrong[11] = 3
        f.lobby(wrong)
        local view = f.ctl.lobby_view()
        assert(view.match_id == 2 and view.phase == 0 and view.pending
            and f.client.session == f.original and f.switches() == 0, "wrong generation consumed the abandon")
        f.lobby(accepted)
        assert(not f.ctl.lobby_view().pending and f.switches() == 1)
    end},
    {"cross-generation reason 9 ends only the submitted leave", function()
        local f = fixture()
        abandon(f)
        assert(f.ctl.query_lobby())
        f.lobby({2, 2, 0, 0, 0, 3, 2, 4, 4, 2, 3, 2, 1})
        local refused_other = {2, 2, 0, 4, 9, 2, 2, 6, 4, 2, 3, 2, 1}
        local wrong_success = {table.unpack(refused_other)}
        wrong_success[5] = 0
        f.lobby(wrong_success)
        assert(f.ctl.lobby_view().pending and f.switches() == 0)
        f.lobby(refused_other)
        local view = f.ctl.lobby_view()
        assert(not view.pending and view.last_reason == 9, "cross-generation refusal left the request pending")
        assert(view.match_id == 3 and view.phase == 2 and view.duel_reason == 4)
        assert(f.client.session == f.original and f.switches() == 0)
    end},
    {"a second request timeout cannot use the first ACK", function()
        local f = fixture()
        abandon(f)
        assert(f.ctl.query_lobby())
        f.lobby({2, 2, 0, 0, 0, 3, 2, 4, 4, 0, 2, 2, 1})
        f.lobby(accepted)
        assert(f.ctl.lobby_view().phase == 2 and f.switches() == 0)

        assert(f.ctl.request_mode("arena"))
        assert(f.ctl.confirm_abandon(assert(f.client.confirm_abandon)))
        local second = f.commands[4]
        assert(second[1] == 4 and second[2] == 4 and second[3] == 2)
        assert(f.ctl.query_lobby())
        f.lobby({0, 2, 0, 0, 0, 5, 2, 0, 4, 4, 2, 0, 0})
        assert(f.ctl.lobby_view().pending and f.switches() == 0)
        f.ctl.update(6.1)
        f.lobby(accepted)
        f.lobby({0, 2, 0, 4, 9, 4, 2, 6, 4, 4, 2, 0, 0})
        assert(not f.ctl.lobby_view().pending and f.switches() == 0,
            "first ACK authorized the timed-out second request")
    end},
    {"expiry and a late ACK do not authorize a switch", function()
        local f = fixture()
        abandon(f)
        f.duel(2, 2, 0)
        poll_idle(f)
        local settlement = assert(f.client.last_settlement)
        f.ctl.update(6.1)
        f.lobby(accepted)
        assert(not f.ctl.lobby_view().pending and f.client.session == f.original
            and f.client.last_settlement == settlement and f.switches() == 0, "timeout authorized a switch")
    end},
}

local failures = 0
for _, case in ipairs(cases) do
    local ok, err = pcall(case[2])
    if not ok then failures = failures + 1 end
    print((ok and "PASS: " or "FAIL: ") .. case[1])
    if err then print(err) end
end
assert(failures == 0, string.format("%d abandon ACK checks failed", failures))
