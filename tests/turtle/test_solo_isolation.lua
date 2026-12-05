-- Dedicated Solo Mode Decoupling & Isolation Anti-Example Suite.
local semantic_text = require("tests.support.semantic_ui_text")
-- Verifies:
--   1. Solo modes (arena, solo_room) complete locally BEFORE consulting any multiplayer bridge,
--      even when bridge is disconnected, unsynced, pending, STARTING, ENDING, or present == 2.
--   2. Mode lock & strict isolation: once arena or solo_room starts, loading jitter, Player 2
--      entering/leaving/reconnecting, present == 2, pending friend requests, STARTING/ENDING,
--      RUNNING(mode=2), auth failure, timeout, disconnect, or late duel packets NEVER switch,
--      block, overwrite, or pollute the solo session.
--   3. present == 2 alone NEVER starts friend_duel; requires explicit friend_duel choice,
--      2 real confirmed participants, and both ready (reason=10 until both ready).
--   4. Miliastra base lifecycle (AP_AudioBgm, AP_StageExit) continues working in solo mode.
package.path = "src/?.lua;platform/?.lua;" .. package.path

local client_mod = require("turtle_client_state")
local bridge_mod = require("turtle_online_bridge")
local ui_online_mod = require("turtle_ui_online")

local function make_harness(opts)
    opts = opts or {}
    local raw = client_mod.new({seed = opts.seed or 42, friend_duel = true})
    local app = {}
    for k, fn in pairs(getmetatable(raw)) do
        if type(fn) == "function" then
            app[k] = function(...) return fn(raw, ...) end
        end
    end
    local handlers, sent, refreshes = {}, {}, 0
    local transport = {
        register = function(name, cb) handlers[name] = cb end,
        unregister = function(name) handlers[name] = nil end,
        send = function(name, fields)
            local row = {name = name}
            for i, f in ipairs(fields) do row[i] = f[2] end
            sent[#sent + 1] = row
        end,
    }
    local chosen_transport = transport
    if opts.disconnected then chosen_transport = nil end
    local ctl = ui_online_mod.create({
        online_bridge_mod = bridge_mod,
        app = app,
        raw_client = raw,
        require_lifecycle = true,
        transport = chosen_transport,
        on_refresh = function() refreshes = refreshes + 1 end,
    })
    local function last_req_id()
        for i = #sent, 1, -1 do
            if sent[i].name == "AP_GameChooseMode" then return sent[i][3] end
            if sent[i].name == "AP_AuthAction" and sent[i][4] == 1 then return sent[i][7] end
        end
        return 0
    end
    local function recv(name, values)
        local cb = handlers[name]
        if cb then cb(name, values) end
    end
    return {
        raw = raw, app = app, ctl = ctl, handlers = handlers, sent = sent,
        recv = recv, last_req_id = last_req_id,
        refreshes = function() return refreshes end,
    }
end

-- 1. Solo mode selection succeeds locally BEFORE bridge connects or syncs (even with nil transport)
for _, mode in ipairs({"arena", "solo_room"}) do
    local h = make_harness({disconnected = true})
    assert(not h.ctl.is_connected(), "transport intentionally absent")
    assert(h.ctl.request_mode(mode), mode .. " must start locally without transport")
    assert(h.raw.session and h.raw.session.mode == mode and h.raw.screen == "shop")
    assert(h.raw.session.authority == (mode == "arena" and "local_arena" or "local_solo_room"))
    assert(not h.raw:room_battle_input_blocked(), mode .. " input must never be blocked offline")
end

-- 2. Solo mode selection succeeds even while bridge is unsynced, pending, STARTING, ENDING, or present == 2
for _, mode in ipairs({"arena", "solo_room"}) do
    local h = make_harness()
    -- Bridge is connected but NOT synced yet: solo mode MUST start immediately without waiting for lobby!
    assert(h.ctl.lobby_view().synced == false)
    assert(h.ctl.request_mode(mode), mode .. " must start before lobby sync")
    assert(h.raw.session.mode == mode and h.raw.screen == "shop")

    -- Return to lobby, simulate present==2 + STARTING phase on server -> starting the OTHER solo mode still works locally
    assert(h.raw:abandon_match())
    local req = h.last_req_id()
    h.recv("AP_GameLobby", {2, 2, 0, 0, 0, req, 2, 4, 4, req, 1, 1, 1}) -- STARTING
    assert(h.ctl.lobby_view().starting == true)
    assert(h.ctl.request_mode(mode), mode .. " must start locally even during bridge STARTING")
    assert(h.raw.session.mode == mode and h.raw.screen == "shop")
end

-- 3. Strict solo isolation anti-examples: while arena or solo_room is active, inject EVERY hostile online event
for _, mode in ipairs({"arena", "solo_room"}) do
    local h = make_harness({seed = 77})
    assert(h.ctl.request_mode(mode))
    h.raw:close_mode_intro()
    assert(h.raw:buy_pet(1))
    h.raw:drain_feedback()

    local orig_session = h.raw.session
    local orig_round = h.raw:view_model().hud.round
    local orig_gold = h.raw:view_model().shop.gold
    local orig_team = h.raw:view_model().shop.team_size
    local orig_lives = h.raw:view_model().hud.lives

    local function assert_solo_intact(tag)
        assert(h.raw.session == orig_session, mode .. " session overwritten after " .. tag)
        assert(h.raw.session.mode == mode, mode .. " mode changed after " .. tag)
        assert(h.raw.screen == "shop", mode .. " screen switched to " .. tostring(h.raw.screen) .. " after " .. tag)
        local vm = h.raw:view_model()
        assert(vm.hud.round == orig_round and vm.shop.gold == orig_gold and vm.shop.team_size == orig_team and vm.hud.lives == orig_lives,
            mode .. " state mutated after " .. tag)
        assert(not h.raw:room_battle_input_blocked(), mode .. " blocked after " .. tag)
        assert(#h.raw:peek_feedback() == 0, mode .. " polluted with online error feedback after " .. tag)
    end

    -- (a) Player 2 enters (present=2) + loading jitter (waiting 1 -> 0 -> 1 -> 0) + leaves (present=1) + rejoins (present=2)
    h.recv("AP_GameLobby", {0, 2, 1, 0, 0, h.last_req_id(), 2, 1, 4, 0, 0, 0, 0})
    assert_solo_intact("present=2 loading jitter")
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {0, 2, 0, 0, 0, h.last_req_id(), 2, 0, 4, 0, 0, 0, 0})
    assert_solo_intact("present=2 ready")
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {0, 1, 0, 0, 0, h.last_req_id(), 2, 1, 4, 0, 0, 0, 0})
    assert_solo_intact("player2 left")
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {0, 2, 0, 0, 0, h.last_req_id(), 2, 0, 4, 0, 0, 0, 0})
    assert_solo_intact("player2 reconnected")

    -- (b) Malformed lobby packets & bad session tokens (auth failure)
    h.recv("AP_GameLobby", {"bad", nil})
    h.recv("AP_SessionToken", {0, -1, 0})
    h.recv("AP_SessionToken", {123, 456, 7})
    assert_solo_intact("malformed lobby & auth token")

    -- (c) Server transitions STARTING -> RUNNING (mode=2, participant=1) -> ENDING -> IDLE + duel snapshots/markets/replays
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {2, 2, 0, 0, 0, h.last_req_id(), 2, 4, 4, 0, 1, 1, 1})
    assert_solo_intact("STARTING")
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {2, 2, 0, 0, 0, h.last_req_id(), 2, 4, 4, 0, 1, 2, 1})
    assert_solo_intact("RUNNING mode=2")
    local raw_market = {1, 1, 10, 0, 0, 0}
    for i = 7, 41 do raw_market[i] = 0 end
    h.recv("AP_DuelMarket", {65537, 1, raw_market})
    h.recv("AP_DuelSnapshot", {2, 1, 65537, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
    h.recv("AP_DuelReplay", {65537, 42, 1, {1, 1, 2, 2, 1}, {1, 2, 2, 2, 1}})
    assert_solo_intact("late duel snapshot/market/replay")
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {2, 2, 0, 0, 0, h.last_req_id(), 2, 4, 4, 0, 1, 3, 1})
    assert_solo_intact("ENDING")

    -- (d) Disconnect, lobby timeout, and direct sync_server_state / apply_remote_snapshot / report_online_error calls
    h.ctl.bridge.mark_disconnected()
    h.ctl.update(7.0)
    assert(h.raw:sync_server_state("rejected") == false)
    assert(h.raw:report_online_error("timeout", "action_timeout") == false)
    assert(not h.raw:apply_remote_snapshot({phase = "ended"}))
    assert_solo_intact("disconnect + timeout + hostile sync")

    -- (e) Solo gameplay itself still proceeds cleanly to battle & settlement!
    assert(h.raw:submit_turn())
    assert(h.raw.screen == "battle" or h.raw.screen == "settlement")
    if h.raw.screen == "battle" then assert(h.raw:skip_battle()) end
    assert(h.raw.screen == "settlement" and h.raw.session == orig_session)

    -- (f) Miliastra base lifecycle signals (BGM + StageExit) still fire cleanly!
    local before = #h.sent
    assert(h.ctl.set_bgm(false, true))
    assert(h.ctl.request_exit_stage())
    assert(#h.sent == before + 2, "BGM and StageExit signals must remain operational")
end

-- 4. Friend 1v1 explicit entry gate: present == 2 alone NEVER enters friend_duel; requires explicit choice + both ready
do
    local h = make_harness({seed = 99})
    -- Sync lobby with present == 2, waiting == 0
    h.recv("AP_GameLobby", {0, 2, 0, 0, 0, h.last_req_id(), 2, 0, 4, 0, 0, 0, 0})
    assert(h.ctl.lobby_view().present == 2 and h.raw.session == nil and h.raw.screen == "lobby")

    -- Even if server sends RUNNING mode=2 without user clicking friend_duel, client MUST NOT enter friend_duel!
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {2, 2, 0, 0, 0, h.last_req_id(), 2, 4, 4, 0, 1, 2, 1})
    local raw_market = {1, 1, 10, 0, 0, 0}
    for i = 7, 41 do raw_market[i] = 0 end
    h.recv("AP_DuelMarket", {65537, 1, raw_market})
    h.recv("AP_DuelSnapshot", {2, 1, 65537, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
    assert(h.raw.session == nil and h.raw.screen == "lobby",
        "present==2 + server RUNNING must NOT pull player into friend_duel without explicit mode choice")

    -- Now reset lobby to IDLE, user explicitly requests friend_duel
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {0, 2, 0, 0, 0, h.last_req_id(), 2, 0, 4, 0, 1, 0, 0})
    assert(h.ctl.request_mode("friend_duel"))
    assert(h.ctl.has_friend_duel_intent() == true)
    local req = h.last_req_id()
    -- Server replies reason=10 (Player 1 ready, waiting for Player 2 to also confirm ready!)
    h.recv("AP_GameLobby", {0, 2, 0, 2, 10, req, 2, 0, 4, req, 1, 0, 0})
    local lb = h.ctl.lobby_view()
    assert(lb.friend_ready == true and lb.phase == 0 and h.raw.session == nil,
        "first player ready must wait (reason=10) until both players are ready")

    -- If Player 1 cancels before Player 2 readies, friend_ready & intent clear cleanly
    assert(h.ctl.handle_continue_or_cancel())
    assert(h.ctl.has_friend_duel_intent() == false)
    h.recv("AP_GameLobby", {0, 2, 0, 3, 0, h.last_req_id(), 2, 0, 4, h.last_req_id(), 1, 0, 0})
    assert(h.ctl.lobby_view().friend_ready == false)

    -- Both players explicitly click friend_duel -> server accepts (reason=0, matchId=2, STARTING -> RUNNING)
    assert(h.ctl.request_mode("friend_duel"))
    req = h.last_req_id()
    h.recv("AP_GameLobby", {2, 2, 0, 2, 0, req, 2, 4, 4, req, 2, 1, 1})
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {2, 2, 0, 0, 0, h.last_req_id(), 2, 4, 4, req, 2, 2, 1})
    h.recv("AP_DuelMarket", {2 * 65536 + 1, 1, raw_market})
    h.recv("AP_DuelSnapshot", {2, 1, 2 * 65536 + 1, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
    assert(h.raw.session and h.raw.session.mode == "friend_duel" and h.raw.screen == "shop",
        "explicit friend_duel choice + 2 confirmed identities + both ready must enter friend_duel")
end

-- 5. Public 8-player online mode ('room') is permanently rejected by bridge & session adapter
do
    local h = make_harness()
    local ok1, err1 = h.ctl.request_mode("room")
    assert(not ok1 and err1 == "invalid_mode", "online 'room' must be permanently rejected")
    local ok2, err2 = h.raw:start_mode("room")
    assert(not ok2 and err2 == "invalid_mode", "client start_mode('room') must be rejected")
end

-- 6. Regression (Blocker 1): active solo -> confirm abandon -> wait on reason=10 (friend_ready)
--    -> cancel ready keeps solo intact, OR P2 readies -> P1 cleanly transitions to friend_duel!
for _, solo_mode in ipairs({"arena", "solo_room"}) do
    local h = make_harness({seed = 123})
    -- Sync lobby with present=2, waiting=0, matchId=0
    h.recv("AP_GameLobby", {0, 2, 0, 0, 0, h.last_req_id(), 2, 0, 4, 0, 0, 0, 0})
    -- Start solo session, return to lobby
    assert(h.ctl.request_mode(solo_mode))
    local solo_session = h.raw.session
    assert(solo_session and solo_session.mode == solo_mode and h.raw.screen == "shop")
    assert(h.raw:return_to_lobby())
    assert(h.raw.screen == "lobby" and h.raw:can_continue())

    -- (a) Request friend_duel -> opens abandon confirm -> confirm -> server returns reason=10 (waiting for P2)
    assert(h.ctl.request_mode("friend_duel"))
    assert(h.raw.confirm_abandon and h.raw.confirm_abandon.target == "friend_duel")
    local sel = h.raw.confirm_abandon
    h.raw:close_abandon()
    assert(h.ctl.confirm_abandon(sel))
    local req1 = h.last_req_id()
    h.recv("AP_GameLobby", {0, 2, 0, 2, 10, req1, 2, 0, 4, req1, 0, 0, 0})
    assert(h.ctl.lobby_view().friend_ready == true and h.raw.session == solo_session,
        solo_mode .. " fallback must stay alive while waiting on reason=10")

    -- Periodic lobby poll while waiting on reason=10 must NOT drop friend_ready or solo_switch
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {0, 2, 0, 0, 0, h.last_req_id(), 2, 0, 4, req1, 0, 0, 0})
    assert(h.ctl.lobby_view().friend_ready == true)

    -- Cancelling ready cleanly sends CANCEL_START(3), clears friend_ready, and preserves solo!
    assert(h.ctl.handle_continue_or_cancel())
    local cancel_pkt = h.sent[#h.sent]
    assert(cancel_pkt.name == "AP_GameChooseMode" and cancel_pkt[1] == 3, "cancel ready must emit CANCEL_START(3)")
    h.recv("AP_GameLobby", {0, 2, 0, 3, 0, cancel_pkt[3], 2, 0, 4, cancel_pkt[3], 0, 0, 0})
    assert(h.ctl.lobby_view().friend_ready == false and h.raw.session == solo_session)
    -- Now handle_continue_or_cancel resumes the preserved solo match!
    assert(h.ctl.handle_continue_or_cancel())
    assert(h.raw.session == solo_session and h.raw.screen == "shop")
    assert(h.raw:return_to_lobby())

    -- (b) Now switch again: confirm abandon -> wait on reason=10 -> P2 readies -> STARTING -> RUNNING -> enters friend_duel!
    assert(h.ctl.request_mode("friend_duel"))
    sel = assert(h.raw.confirm_abandon)
    h.raw:close_abandon()
    assert(h.ctl.confirm_abandon(sel))
    local req2 = h.last_req_id()
    h.recv("AP_GameLobby", {0, 2, 0, 2, 10, req2, 2, 0, 4, req2, 0, 0, 0})
    assert(h.ctl.lobby_view().friend_ready == true)

    -- P2 clicks friend_duel -> server broadcasts STARTING (matchId=1, phase=1, participant=1)
    h.recv("AP_GameLobby", {2, 2, 0, 2, 0, 0, 2, 4, 4, req2, 1, 1, 1})
    assert(h.raw.session == solo_session and h.raw.screen == "lobby", "STARTING keeps solo fallback until RUNNING+shop")
    -- Server transitions to RUNNING (matchId=1, phase=2, participant=1) + duel shop arrives
    h.ctl.query_lobby()
    h.recv("AP_GameLobby", {2, 2, 0, 0, 0, h.last_req_id(), 2, 4, 4, req2, 1, 2, 1})
    local raw_market = {1, 1, 10, 0, 0, 0}
    for i = 7, 41 do raw_market[i] = 0 end
    h.recv("AP_DuelMarket", {65537, 1, raw_market})
    h.recv("AP_DuelSnapshot", {2, 1, 65537, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
    assert(h.raw.session and h.raw.session.mode == "friend_duel" and h.raw.screen == "shop",
        "P1 must cleanly enter friend_duel after confirming abandon from " .. solo_mode .. " and waiting on reason=10")
end

-- 7. Regression (Blocker 2): Mounted turtle_ui.lua routes lobby solo clicks through online_ctl
--    so stale AP_FriendReady is cancelled best-effort while solo starts immediately!
for _, target in ipairs({{btn = "BtnArenaHit", mode = "arena"}, {btn = "BtnRoomHit", mode = "solo_room"}}) do
    local nodes, handlers, sent, mounted_client = {}, {}, {}, nil
    local function noop() end
    local function node(path)
        if not nodes[path] then
            nodes[path] = {
                alive = true, active = true, visible = true,
                GetChild = function(_, name) return node(path .. "/" .. name) end,
                FindChild = function(_, name) return node(path .. "/" .. name) end,
                AddCursorEventListener = function(self, ev, cb) self[ev] = cb end,
                RemoveCursorEventListener = function(self, ev) self[ev] = nil end,
                SetActive = function(self, v) self.active = v end,
                SetVisible = function(self, v) self.visible = v end,
                SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
                GetAnchoredPosition = function(self) return self.x or 0, self.y or 0 end,
                SetImage = noop, SetSizeDelta = noop, SetLocalRotation = noop, SetLocalScale = noop,
            }
        end
        return nodes[path]
    end
    local mock_pkg = {
        friend_duel = true,
        online_bridge = bridge_mod,
        ui_online = ui_online_mod,
        ui_common = setmetatable({
            apply_9slice_plates = noop,
            new_portrait_pool = function() return {clear_all = noop, place = noop} end,
            new_audio = noop,
        }, {__index = require("turtle_ui_common")}),
        ui_shop = {render_hud = noop, render = noop, reset_juice = noop, has_active_juice = function() return false end,
            food_slot_count = require("turtle_ui_shop").food_slot_count},
        ui_battle = {render = noop},
        ui_overlays = require("turtle_ui_overlays"),
        create_client = function(opts)
            mounted_client = client_mod.new(opts)
            local wrap = {raw = mounted_client}
            for k, fn in pairs(getmetatable(mounted_client)) do
                if type(fn) == "function" then wrap[k] = function(...) return fn(mounted_client, ...) end end
            end
            return wrap
        end,
    }
    local env = setmetatable({
        Enum = {CursorEventType = {CursorClick = "click", CursorDown = "down", CursorBeginDrag = "begin",
            CursorDrag = "drag", CursorEndDrag = "finish"}},
        script = {
            object = node("root"), EnableUpdate = noop, GetParam = function() return 7 end,
            RegisterServerSignalHandler = function(_, name, cb) handlers[name] = cb end,
            UnregisterServerSignalHandler = function(_, name) handlers[name] = nil end,
        },
        game = {ServerSignal = function(name)
            local vals = {name = name}
            local function add(_, v) vals[#vals + 1] = v end
            return {AddInt = add, AddBool = add, SendSignal = function() sent[#sent + 1] = vals end}
        end},
        require = function(name)
            assert(name == "turtle_client_pkg")
            return mock_pkg
        end,
        printerr = error,
    }, {__index = _G})
    assert(loadfile("platform/turtle_ui.lua", "t", env))()
    env.OnStart()
    local function last_choose_id()
        for i = #sent, 1, -1 do
            if sent[i].name == "AP_GameChooseMode" then return sent[i][3] end
        end
        return 0
    end
    -- Sync present=2 -> click BtnDuelHit -> server replies reason=10 (friend_ready=true)
    handlers.AP_GameLobby(nil, {0, 2, 0, 0, 0, last_choose_id(), 2, 0, 4, 0, 0, 0, 0})
    node("root/Stage/LobbyFront/BtnDuelHit").click({touchId = 1})
    local duel_req = last_choose_id()
    handlers.AP_GameLobby(nil, {0, 2, 0, 2, 10, duel_req, 2, 0, 4, duel_req, 0, 0, 0})
    assert(semantic_text(node("root/Stage/LobbyFront/BtnContinueLabel")) == "取消准备")

    -- Now player changes mind and clicks Arena / Solo Room in mounted UI!
    local before = #sent
    node("root/Stage/LobbyFront/" .. target.btn).click({touchId = 2})
    assert(mounted_client.session and mounted_client.session.mode == target.mode and mounted_client.screen == "shop",
        "clicking " .. target.btn .. " while friend_ready must enter " .. target.mode .. " immediately")
    local saw_cancel = false
    for i = before + 1, #sent do
        if sent[i].name == "AP_GameChooseMode" and sent[i][1] == 3 then saw_cancel = true end
    end
    assert(saw_cancel, "clicking " .. target.btn .. " while friend_ready must emit CANCEL_START(3) to clear stale server ready")
    env.OnDestroy()
end

print("SOLO_ISOLATION_OK runtime=" .. _VERSION)
