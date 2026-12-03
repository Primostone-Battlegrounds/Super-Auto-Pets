-- Run from the repository root with lua5.4 -E tests/turtle/test_round_entry.lua.
package.path = "platform/?.lua;src/?.lua;" .. package.path
local client = require("turtle_client_state")
local online = require("turtle_online_bridge")
local release = require("autopets.release_data")
local codec = online.build_wire_codec("release")

local function noop() end
local function mount(seed, formal)
    local nodes, handlers, requests, errors, app = {}, {}, {}, {}, nil
    local function node(path)
        if not nodes[path] then
            nodes[path] = {
                alive = true, active = true, visible = true,
                GetChild = function(_, name) return node(path .. "/" .. name) end,
                FindChild = function(_, name) return node(path .. "/" .. name) end,
                AddCursorEventListener = function(self, event, cb) self[event] = cb end,
                RemoveCursorEventListener = function(self, event, cb)
                    assert(self[event] == cb, "must remove the registered cursor listener")
                    self[event] = nil
                end,
                SetActive = function(self, active) self.active = active end,
                SetVisible = function(self, visible) self.visible = visible end,
                SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
                GetAnchoredPosition = function(self) return self.x or 0, self.y or 0 end,
                SetImage = noop, SetSizeDelta = noop, SetLocalRotation = noop, SetLocalScale = noop,
            }
        end
        return nodes[path]
    end
    -- Mount the actual entry and give its generated package name the source modules.
    package.preload.turtle_client_pkg = function()
        local pkg = {online_bridge = online, formal = formal}
        for _, name in ipairs({"ui_common", "ui_shop", "ui_battle", "ui_overlays", "ui_online"}) do
            pkg[name] = require("turtle_" .. name)
        end
        function pkg.create_client(opts)
            local raw = client.new(opts)
            app = {raw = raw}
            for name, fn in pairs(getmetatable(raw)) do
                if type(fn) == "function" then app[name] = function(...) return fn(raw, ...) end end
            end
            return app
        end
        return pkg
    end
    package.loaded.turtle_client_pkg = nil
    Enum = {CursorEventType = {CursorClick = "click", CursorDown = "down", CursorBeginDrag = "begin",
        CursorDrag = "drag", CursorEndDrag = "finish"}, ImageType = {Stretch = 1}, ImageSource = {StaticReference = 1}}
    script = {
        object = node("root"), EnableUpdate = noop, GetParam = function() return seed or 7 end,
        RegisterServerSignalHandler = function(_, name, cb) assert(not handlers[name]); handlers[name] = cb end,
        UnregisterServerSignalHandler = function(_, name) handlers[name] = nil end,
    }
    game = {ServerSignal = function(name)
        local values = {signal = name}
        local function add(_, value) values[#values + 1] = value end
        return {AddInt = add, AddBool = add, SendSignal = function() requests[#requests + 1] = values end}
    end}
    function printerr(message) errors[#errors + 1] = message end
    dofile("platform/turtle_ui.lua")
    OnStart()
    local function check_errors() assert(#errors == 0, errors[1]) end
    check_errors()
    local function stage_node(path) return node("root/Stage/" .. path) end
    local function click(path)
        assert(stage_node(path).click, path)({touchId = 1})
        check_errors()
    end
    return assert(app), stage_node, handlers, requests, check_errors, click
end

local function unit(code, uid)
    local def = assert(release.pet_by_id[codec.wire_to_pet[code]])
    return {code, uid, def.attack, def.health, 1, 0}
end

local function stock(round, gold, offers, team)
    local raw = {round, round > 2 and 2 or 1, gold, 0, 0, #team, offers[1], offers[2], offers[3], 1, 2}
    for i = 1, 5 do
        for j = 1, 6 do raw[#raw + 1] = team[i] and team[i][j] or 0 end
    end
    return raw
end

local function setup(humans, observer, seat, formal)
    seat = seat or 1
    local app, node, handlers, requests, check_errors, click = mount(nil, formal)
    local function receive(name, values) assert(handlers[name], name)(name, values) end
    local function last()
        return assert(requests[#requests])
    end
    local function lobby(command, request, match, phase, participant, latest)
        receive("AP_GameLobby", {match > 0 and 8 or 0, humans, 0, command, 0, request, 2,
            match > 0 and 4 or (humans == 1 and 1 or 0), match > 0 and 4 or 0, latest, match, phase, participant})
        check_errors()
    end
    receive("AP_SessionToken", {17, 23, 1})
    assert(last()[4] == 1 and last()[5] == 0)
    if observer then
        lobby(0, last()[7], 1, 2, 2, 0)
        assert(not handlers.AP_RoomView and not app.raw.session and app.raw.screen == "lobby")
        assert(not node("ShopFront").visible)
        return
    end
    lobby(0, last()[7], 0, 0, 0, 0)
    click("LobbyFront/BtnRoomHit")
    assert(last()[4] == 1 and last()[5] == 8)
    local choose = last()[7]
    lobby(8, choose, 1, 1, 1, choose)
    OnUpdate(3.5)
    assert(last()[4] == 1 and last()[5] == 0)
    lobby(0, last()[7], 1, 2, 1, choose)

    local revision = 0
    local function view(round, phase, seq, market, ack, left, ready, repeat_revision, results, lives, match_id)
        if not repeat_revision then revision = revision + 1 end
        receive("AP_RoomView", {revision, phase, (match_id or 1) * 65536 + round, seat, seq, humans, 0, ready == true,
            lives or {5,5,5,5,5,5,5,5}, {}, {2,1,4,3,6,5,8,7}, results or {3,3,0,0,0,0,0,0}, market, ack or 0, left or 0})
        check_errors()
    end
    local function signal(action)
        local count, packet = 0
        for _, req in ipairs(requests) do
            if req.signal == "AP_AuthAction" and req[4] == 3 and req[5] == action then
                count, packet = count + 1, req
            end
        end
        return count, packet
    end
    return {
        app = app, node = node, click = click, view = view, signal = signal,
        update = function(dt) OnUpdate(dt); check_errors() end,
        bridge = function() return assert(app.raw.session.online_bridge) end,
        receive = receive,
    }
end

local function room_battle_starting()
    local function ready_shop()
        local f = setup(2, false, 1, true)
        local market = stock(1, 7, {3, 2, 0}, {unit(1, 1)})
        f.view(1, 2, 1, market, 0, 3)
        f.app.raw.session.prefixId, f.app.raw.session.suffixId = 0, 0
        f.click("ShopFront/BtnBattleHit")
        local count, packet = f.signal(1)
        assert(count == 1, "ready was not sent")
        f.view(1, 2, 2, market, packet[11], 3, true)
        f.update(1)
        assert(f.bridge().room_snapshot().remaining == 2)
        assert(f.node("ShopFront/BtnBattleLabel").text == "等待对手…")
        assert(f.node("ShopFront/ToastBar").text == "已就绪，等待其他玩家…")
        return f, market
    end

    local function starting(f, source)
        assert(f.app.raw.screen == "shop", source .. " left the shop before replay")
        local label = f.node("ShopFront/BtnBattleLabel").text
        assert(label == "正在开战…", source .. ": button showed " .. tostring(label))
        assert(f.node("ShopFront/ToastBar").text == "正在开战…")
        assert(f.node("ShopFront/BtnBattleHit").active == false)
        local feedback = f.app.raw.shop_ctrl.last_feedback
        f.click("ShopFront/BtnBattleHit") -- A native click may already have been queued.
        assert(f.signal(1) == 1 and not f.bridge().pending_action())
        assert(f.app.raw.shop_ctrl.last_feedback == feedback, "stale click produced action feedback")
    end

    local passed, failures = 0, {}
    local function check(name, fn)
        local ok, err = pcall(fn)
        if ok then passed = passed + 1; print("PASS " .. name)
        else failures[#failures + 1] = name .. ": " .. tostring(err) end
    end
    check("ready deadline expires locally", function()
        local f, market = ready_shop()
        f.update(2)
        assert(f.bridge().room_snapshot().remaining == 0)
        starting(f, "deadline")
        f.view(1, 2, 2, market, 0, 3, true)
        assert(f.node("ShopFront/BtnBattleLabel").text == "等待对手…")
        assert(f.node("ShopFront/BtnBattleHit").active)
    end)
    check("battle phase waits for verified replay", function()
        local f, market = ready_shop()
        f.view(1, 3, 2, market, 0, 2, false)
        starting(f, "battle phase")
        local id = release.pets[1].id
        local left = {{id = id, uid = 1, attack = 5, health = 5, level = 1, xp = 0}}
        local right = {{id = id, uid = 2, attack = 1, health = 1, level = 1, xp = 0}}
        f.receive("AP_RoomReplay", {65537, 1, 2, 1, 12345,
            online.encode_formation(left, "room", codec), online.encode_formation(right, "room", codec)})
        assert(f.app.raw.screen == "battle" and f.app.raw.battle_ctrl:has_battle())
        assert(not f.node("ShopFront").visible)
    end)
    check("elimination retains settlement", function()
        local f, market = ready_shop()
        f.view(1, 3, 2, market, 0, 0, false, false, nil, {0,5,5,5,5,5,5,5})
        assert(f.app.raw.screen == "settlement" and not f.node("ShopFront").visible)
        assert(f.signal(1) == 1)
    end)
    local function syncing(f)
        assert(f.app.raw.screen == "shop")
        assert(f.node("ShopFront/BtnBattleLabel").text == "等待同步…")
        assert(f.node("ShopFront/ToastBar").text == "连接已断开，等待重新同步…")
        assert(f.node("ShopFront/BtnBattleHit").active == false)
        assert(f.signal(1) == 1)
    end
    check("disconnected ready countdown preserves connection feedback", function()
        local f = ready_shop()
        f.bridge().mark_disconnected()
        f.update(2)
        assert(f.bridge().room_snapshot().remaining == 0)
        syncing(f)
    end)
    check("reattaching after the deadline waits for a fresh current-room view", function()
        local f, market = ready_shop()
        f.update(2)
        starting(f, "before detach")
        OnDisable()
        OnEnable()
        f.update(3)
        syncing(f)
        f.view(1, 3, 2, market, 0, 0, true, true)
        syncing(f)
        f.view(1, 3, 2, market, 0, 0, true, false, nil, nil, 0)
        syncing(f)
        f.view(1, 2, 2, market, 0, 4, true)
        assert(f.node("ShopFront/BtnBattleLabel").text == "等待对手…")
        assert(f.node("ShopFront/ToastBar").text == "已就绪，等待其他玩家…")
        assert(f.node("ShopFront/BtnBattleHit").active)
        f.view(1, 3, 2, market, 0, 2, false)
        starting(f, "fresh battle phase")
    end)
    assert(#failures == 0, table.concat(failures, "\n"))
    assert(passed == 5)
end

if arg and arg[1] == "room-battle-starting" then
    room_battle_starting()
    return
end

local function open_round(f, name, humans, round, team, previous, offers)
    local before_advance, before_buy = f.signal(2), f.signal(11)
    local old = stock(round - 1, 7, previous, team)
    local previous_seq = f.bridge().room_snapshot().next_sequence
    f.view(round - 1, 4, previous_seq, old, 0, 1)
    assert(f.app.raw.screen == "settlement")
    if name == "settlement" then
        f.click("SettlementFront/BtnNextRoundHit")
        local count, packet = f.signal(2)
        assert(count == before_advance + 1 and packet[6] == 65536 + round - 1)
    end

    f.view(round, 1, previous_seq, old)
    if name == "opening" then f.click("SettlementFront/BtnNextRoundHit") end
    assert(f.app.raw.screen == "settlement", "room opening exposed the previous market")
    for _, control in ipairs({"OfferFront", "TeamFront", "ShopFront", "TopHud"}) do
        local group = f.node(control)
        assert(group.visible == false and group.active == false, control .. " exposed on room opening")
    end
    assert(f.signal(2) == before_advance + (name == "settlement" and 1 or 0),
        "opening must not issue a preparation advance")
    local offer, target = round == 2 and 2 or 1, #team + 1
    local offer_hit, team_hit = "OfferFront/Offer" .. offer .. "/Hit", "TeamFront/Team" .. target .. "/Hit"
    -- Deliberately invoke old callbacks despite hidden controls.
    f.click(offer_hit)
    f.click(team_hit)
    assert(f.signal(11) == before_buy and not f.app.raw.shop_ctrl.selection)

    local new = stock(round, 10, offers, team)
    f.view(round, 2, 1, new, 0, 38)
    if name == "preparation" or name == "recovery" then
        assert(f.app.raw.screen == "settlement", "automatic open navigated without local confirmation")
        f.click("SettlementFront/BtnNextRoundHit")
    end

    local seq, expected_remaining = 1, 38
    if humans == 1 and name ~= "settlement" then
        local count, packet = f.signal(2)
        assert(count == before_advance + 1 and packet[6] == 65536 + round and packet[7] == 1)
        local advance = f.bridge().pending_action()
        assert(advance and advance.token == packet[11])
        assert(f.app.raw.screen == "settlement" and not f.node("OfferFront").visible)
        f.click(offer_hit)
        f.click(team_hit)
        assert(f.signal(11) == before_buy and not f.app.raw.shop_ctrl.selection)
        f.update(0.25)
        assert(f.bridge().room_snapshot().remaining == 37.75, "countdown paused while on settlement")
        if name == "recovery" and round == 2 then
            f.view(round, 2, 1, new, packet[11], 37)
            assert(f.bridge().last_rejection().reason == "action_rejected")
            expected_remaining = 37
        else
            if name == "recovery" then
                f.update(2.5)
                local resent, same = f.signal(2)
                assert(resent == count + 1 and same[11] == packet[11])
                local before_sync = f.signal(0)
                f.update(3.1)
                assert(not f.bridge().pending_action() and f.signal(0) == before_sync + 1)
                f.view(round, 2, 1, new, 0, 31)
                assert(f.app.raw.screen == "settlement", "timeout opened shop without a receipt")
                assert(f.node("SettlementFront/BtnNextRoundLabel").text == "确认下一轮")
                f.click("SettlementFront/BtnNextRoundHit")
                local retried, retry = f.signal(2)
                assert(retried == count + 2 and retry[7] == 1 and retry[11] ~= packet[11])
                packet = retry
            else
                f.view(round, 2, 1, new, packet[11], 38, false, true)
                assert(f.app.raw.screen == "settlement", "stale receipt opened shop without sequence consumption")
            end
            f.view(round, 2, 2, new, (round == 2 or name == "recovery") and packet[11] or 0, 60)
            seq, expected_remaining = 2, 60
        end
    end

    local snap = f.bridge().room_snapshot()
    assert(f.app.raw.screen == "shop", "authoritative market did not open")
    assert(snap.remaining == expected_remaining and snap.bot_count == 8 - humans and not snap.ready)
    assert(f.signal(11) == before_buy and not f.app.raw.shop_ctrl.selection, "hidden click was saved")
    assert(f.node("TopHud/GoldVal").text == "10" and f.node("OfferFront").visible)
    local offer_name = release.pet_by_id[codec.wire_to_pet[offers[offer]]].name
    local team_label = f.node("TeamFront/Team" .. target .. "/Name")
    assert(f.node("OfferFront/Offer" .. offer .. "/Name").text == offer_name and not team_label.visible)
    for i, existing in ipairs(team) do assert(snap.shop.team[i].uid == existing[2], "team slot changed during transition") end
    f.click(offer_hit)
    f.click(team_hit)
    local count, buy = f.signal(11)
    assert(count == before_buy + 1 and buy[6] == 65536 + round and buy[7] == seq and buy[8] == offer and buy[9] == target)
    assert(f.bridge().pending_action().token == buy[11] and f.bridge().shop_snapshot().gold == 10)
    team[target], offers[offer] = unit(offers[offer], target), 0
    f.view(round, 2, seq + 1, stock(round, 7, offers, team), buy[11], 42)
    assert(not f.bridge().pending_action() and f.node("TopHud/GoldVal").text == "7")
    assert(f.bridge().shop_snapshot().team[target].uid == target and not f.bridge().shop_snapshot().pets[offer])
    assert(team_label.visible and team_label.text == offer_name and not f.node("OfferFront/Offer" .. offer).visible)
    local before_ready = f.signal(1)
    f.click("ShopFront/BtnBattleHit")
    local readies, ready = f.signal(1)
    assert(readies == before_ready + 1 and ready[7] == seq + 1)
    f.view(round, 2, seq + 2, stock(round, 7, offers, team), ready[11], 41, true)
    assert(f.bridge().room_snapshot().ready and f.bridge().room_snapshot().remaining == 41)
    print(("PASS %s humans=%d seat=%d round=%d buy=%d ack=%d gold=10->7 offer=%d team=%d")
        :format(name, humans, snap.seat, round, buy[11], buy[11], offer, target))
end

local function return_to_lobby(f)
    local path = f.app.raw.screen == "shop" and "TopHud/BtnLobbyHit" or "SettlementFront/BtnToLobbyHit"
    f.click(path)
    f.click("Overlays/BtnConfirmHit")
    assert(f.app.raw.screen == "lobby")
end

local function continue_round(which)
    local f = setup(1)
    local team, offers = {unit(1, 1)}, {3, 2, 0}
    local old = stock(1, 7, offers, team)
    f.view(1, 2, 3, old, 0, 38)
    if which == "continue-normal" then
        return_to_lobby(f)
        f.view(1, 2, 3, old, 0, 37)
        assert(f.app.raw.screen == "lobby")
        f.click("LobbyFront/BtnContinueHit")
        assert(f.app.raw.screen == "shop" and f.node("TopHud/GoldVal").text == "7")
        assert(f.signal(2) == 0 and f.signal(11) == 0)
        f.click("OfferFront/Offer2/Hit")
        f.click("TeamFront/Team2/Hit")
        local count, buy = f.signal(11)
        assert(count == 1 and buy[8] == 2 and buy[9] == 2)
        return_to_lobby(f)
        f.click("LobbyFront/BtnContinueHit")
        assert(f.app.raw.screen == "shop" and f.signal(11) == 1 and f.signal(2) == 0)
        team[2], offers[2] = unit(2, 2), 0
        f.view(1, 2, 4, stock(1, 4, offers, team), buy[11], 36)
        assert(f.node("TopHud/GoldVal").text == "4" and f.node("TeamFront/Team2/Name").visible)
        local settled = stock(1, 4, offers, team)
        f.view(1, 4, 4, settled)
        return_to_lobby(f)
        f.view(2, 1, 4, settled)
        f.view(2, 2, 1, stock(2, 10, {3, 4, 5}, team), 0, 38)
        assert(f.app.raw.screen == "lobby", "automatic room advance must keep the lobby open")
        f.click("LobbyFront/BtnContinueHit")
        assert(f.app.raw.screen == "shop" and f.node("TopHud/GoldVal").text == "10" and f.signal(2) == 0)
        print("PASS " .. which)
        return
    end

    f.view(1, 4, 3, old, 0, 1)
    assert(f.app.raw.screen == "settlement")
    local new_offers = {3, 4, 5}
    local new = stock(2, 10, new_offers, team)
    local advance
    if which == "continue-pending" then
        f.view(2, 2, 1, new, 0, 38)
        f.click("SettlementFront/BtnNextRoundHit")
        local count, packet = f.signal(2)
        assert(count == 1 and f.bridge().pending_action().token == packet[11])
        advance = packet[11]
        return_to_lobby(f)
        f.view(2, 2, 1, new, 0, 37)
    else
        return_to_lobby(f)
        f.view(2, 1, 3, old)
    end
    assert(f.app.raw.screen == "lobby")
    f.click("LobbyFront/BtnContinueHit")
    local pending = f.bridge().pending_action()
    assert(f.app.raw.screen == "settlement" and not f.node("OfferFront").visible and not f.node("TopHud").visible,
        ("%s: Continue exposed a market before it was ready (gold=%s, pending=%s)"):format(
            which, tostring(f.node("TopHud/GoldVal").text), tostring(pending and pending.action)))
    assert(f.app.raw.last_settlement.round == 1)
    f.click("OfferFront/Offer2/Hit")
    f.click("TeamFront/Team2/Hit")
    assert(f.signal(11) == 0 and not f.app.raw.shop_ctrl.selection)
    if advance then
        f.view(2, 2, 1, new, advance, 37, false, true)
        assert(f.app.raw.screen == "settlement" and not f.bridge().pending_action())
        return_to_lobby(f)
        f.click("LobbyFront/BtnContinueHit")
        assert(f.app.raw.screen == "settlement" and f.signal(2) == 1)
        f.view(2, 2, 2, new, 0, 60)
    else
        f.view(2, 2, 1, new, 0, 38)
        assert(f.signal(2) == 0, "Continue must not request a countdown extension")
    end

    assert(f.app.raw.screen == "shop" and f.node("TopHud/GoldVal").text == "10")
    local label = release.pet_by_id[codec.wire_to_pet[4]].name
    assert(f.node("OfferFront/Offer2/Name").text == label and f.signal(11) == 0)
    f.click("OfferFront/Offer2/Hit")
    f.click("TeamFront/Team2/Hit")
    local count, buy = f.signal(11)
    local seq = advance and 2 or 1
    assert(count == 1 and buy[7] == seq and buy[8] == 2 and buy[9] == 2)
    team[2], new_offers[2] = unit(4, 2), 0
    f.view(2, 2, seq + 1, stock(2, 7, new_offers, team), buy[11], 36)
    assert(f.node("TopHud/GoldVal").text == "7" and not f.node("OfferFront/Offer2").visible)
    assert(f.node("TeamFront/Team2/Name").text == label)
    print("PASS " .. which)
end

local function missed_settlement(click_while_waiting)
    local f = setup(1)
    local old = stock(1, 7, {3, 2, 0}, {unit(1, 1)})
    f.view(1, 2, 3, old, 0, 38)
    return_to_lobby(f)
    f.view(2, 1, 3, old)
    f.click("LobbyFront/BtnContinueHit")
    if click_while_waiting and f.app.raw.screen == "settlement" then
        f.click("SettlementFront/BtnNextRoundHit")
        assert((f.app.raw.session.ack_settlement_round or 0) < 2, "waiting button acknowledged unfinished round 2")
    end

    local round_two = stock(2, 10, {3, 4, 5}, {unit(1, 1)})
    f.view(2, 2, 1, round_two, 0, 38)
    assert(f.app.raw.screen == "shop")
    f.view(2, 4, 1, round_two)
    assert(f.app.raw.screen == "settlement" and f.app.raw.last_settlement.round == 2)

    local round_three = stock(3, 10, {5, 6, 7}, {unit(1, 1)})
    f.view(3, 2, 1, round_three, 0, 38)
    local ack = f.app.raw.session.ack_settlement_round or 0
    assert(f.app.raw.screen == "settlement" and f.app.raw.last_settlement.round == 2 and ack < 2,
        ("real round 2 settlement was skipped (screen=%s, acknowledged=%d)"):format(f.app.raw.screen, ack))
    assert(not f.node("OfferFront").visible)
    f.click("SettlementFront/BtnNextRoundHit")
    local count, packet = f.signal(2)
    assert(count == 1 and packet[6] == 65536 + 3)
    f.view(3, 2, 2, round_three, packet[11], 60)
    assert(f.app.raw.screen == "shop" and f.app.raw.session.ack_settlement_round == 2)
    print(click_while_waiting and "PASS missed-settlement-wait-click" or "PASS missed-settlement")
end

local function ended_while_waiting()
    local f = setup(1)
    local old = stock(1, 7, {3, 2, 0}, {unit(1, 1)})
    f.view(1, 2, 3, old, 0, 38)
    return_to_lobby(f)
    f.view(2, 1, 3, old)
    f.click("LobbyFront/BtnContinueHit")
    f.view(3, 5, 1, stock(3, 10, {5, 6, 7}, {unit(1, 1)}))
    local last = f.app.raw.last_settlement
    assert(last.round == 3, ("terminal view reused the waiting round (round=%d)"):format(last.round))
    assert(f.app.raw.screen == "settlement" and last.ended and not last.can_next_round)
    assert(not f.node("OfferFront").visible and not f.app.can_continue())
    assert(f.signal(2) == 0 and f.signal(11) == 0)
    print("PASS ended-while-waiting")
end

local function switch_arena_food_group()
    local app, node, _, _, _, click = mount()
    click("LobbyFront/BtnArenaHit")
    click("Overlays/BtnCloseHit")
    click("OfferFront/Offer1/Hit")
    click("TeamFront/Team1/Hit")

    for round = 2, 3 do
        click("ShopFront/BtnBattleHit")
        if app.view_model().team_name_picker then
            click("Overlays/SettingsBody/ToggleSoundHit")
            click("Overlays/SettingsBody/ToggleShakeHit")
            click("Overlays/NameCommitHit")
        end
        click("BattleFront/BtnSkipHit")
        click("SettlementFront/BtnNextRoundHit")
        local shop = app.view_model().shop
        assert(shop.round == round)
        if round == 2 then
            assert(shop.pets[3].id == "pigeon", "seed 7 must offer a pigeon in round 2")
            click("OfferFront/Offer3/Hit")
            click("TeamFront/Team2/Hit")
        end
    end

    local label = node("ShopFront/BtnFoodNextLabel")
    local hit = node("ShopFront/BtnFoodNextHit")
    assert(not label.visible and not hit.active, "two foods must not show the switch")
    click("TeamFront/Team2/Hit")
    click("ShopFront/BtnSellHit")

    for index, names in ipairs({
        {"纸杯蛋糕", "蜂蜜"}, {"面包屑"}, {"蜂蜜", "面包屑"}, {"纸杯蛋糕", "蜂蜜"},
    }) do
        if index > 1 then click("ShopFront/BtnFoodNextHit") end
        assert(hit.active and label.visible, "selling the pigeon must enable the food switch")
        for slot = 1, 2 do
            local path = "OfferFront/Food" .. slot
            local expected = names[slot]
            assert(node(path).visible == (expected ~= nil), path .. " visibility in group " .. index)
            if expected then assert(node(path .. "/Name").text == expected, path .. " text in group " .. index) end
        end
        if index == 3 then
            click("OfferFront/Food2/Hit")
            assert(node("ShopFront/Tooltip/Header").text == "面包屑 · 食物",
                "the second visible slot must select the third food")
            assert(label.text == "切换食物 >", "unexpected food switch label: " .. tostring(label.text))
        end
    end
    -- Select a base offer before returning to the group that shows slots 2 and 3.
    click("OfferFront/Food2/Hit")
    click("ShopFront/BtnFoodNextHit")
    click("ShopFront/BtnFoodNextHit")
    click("OfferFront/Food2/Hit")
    click("TeamFront/Team1/Hit")

    local shop = app.view_model().shop
    assert(shop.foods[3].empty, "feeding must consume the third food")
    assert(not label.visible and not hit.active, "a consumed bonus food must hide and disable the switch")
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/Name").text == "纸杯蛋糕",
        "consuming the bonus food must restore the first base slot")
    assert(node("OfferFront/Food2").visible and node("OfferFront/Food2/Name").text == "蜂蜜",
        "consuming the bonus food must restore the second base slot")

    local gold = shop.gold
    click("OfferFront/Food2/Hit")
    click("TeamFront/Team1/Hit")
    shop = app.view_model().shop
    assert(shop.foods[1].id == "cupcake" and shop.foods[2].empty and shop.gold == gold - 3,
        "feeding from the restored second slot must buy honey and leave the first slot intact")
    print("PASS arena food group switch")
end

local function start_food_test_battle(app, click)
    click("ShopFront/BtnBattleHit")
    if app.view_model().team_name_picker then
        click("Overlays/SettingsBody/ToggleSoundHit")
        click("Overlays/SettingsBody/ToggleShakeHit")
        click("Overlays/NameCommitHit")
    end
end

local function skip_empty_arena_food_group()
    local app, node, _, _, _, click = mount(8)
    local function buy(offer, slot, id)
        assert(app.view_model().shop.pets[offer].id == id)
        click("OfferFront/Offer" .. offer .. "/Hit")
        click("TeamFront/Team" .. slot .. "/Hit")
    end
    local function feed(slot)
        click("OfferFront/Food" .. slot .. "/Hit")
        click("TeamFront/Team1/Hit")
    end
    local next_food = "ShopFront/BtnFoodNextHit"
    click("LobbyFront/BtnArenaHit")
    click("Overlays/BtnCloseHit")
    buy(1, 1, "beaver")
    buy(2, 2, "pigeon")
    for round = 2, 3 do
        start_food_test_battle(app, click)
        click("BattleFront/BtnSkipHit")
        click("SettlementFront/BtnNextRoundHit")
        assert(app.view_model().shop.round == round)
        buy(round == 2 and 1 or 3, round + 1, "pigeon")
    end
    for slot = 4, 2, -1 do
        click("TeamFront/Team" .. slot .. "/Hit")
        click("ShopFront/BtnSellHit")
    end
    local foods = app.view_model().shop.foods
    for slot = 3, 5 do assert(foods[slot].id == "bread_crumbs") end
    click(next_food)
    feed(1)
    feed(2)
    foods = app.view_model().shop.foods
    assert(foods[3].empty and foods[4].empty and foods[5].id == "bread_crumbs")

    click(next_food)
    assert(node("OfferFront/Food1/Name").text == "面包屑" and not node("OfferFront/Food2").visible,
        "the next nonempty food group must expose slot 5")
    click("OfferFront/Food1/Hit")
    click("ShopFront/BtnFreezeHit")
    foods = app.view_model().shop.foods
    assert(foods[5].frozen and not foods[1].frozen and not foods[2].frozen)

    -- The five-slot cycle still wraps, and Food2 on the next overlapping group is slot 5.
    click(next_food)
    assert(node("OfferFront/Food1/Name").text == foods[2].name)
    click(next_food)
    assert(not node("OfferFront/Food1").visible and node("OfferFront/Food2/Name").text == "面包屑")
    local attack = app.view_model().shop.team[1].attack
    feed(2)
    local shop = app.view_model().shop
    assert(shop.foods[5].empty and shop.foods[1].id == "apple" and shop.foods[2].id == "meat_bone")
    assert(shop.team[1].attack == attack + 1)
    assert(not node(next_food).active and not node("ShopFront/BtnFoodNextLabel").visible)
    print("PASS arena food switch skips an empty group and targets slot 5")
end

local function align_even_arena_food_group()
    local app, node, _, _, check_errors, click = mount(12)
    local function buy(offer, slot)
        click("OfferFront/Offer" .. offer .. "/Hit")
        click("TeamFront/Team" .. slot .. "/Hit")
    end
    local function sell(slot)
        click("TeamFront/Team" .. slot .. "/Hit")
        click("ShopFront/BtnSellHit")
    end
    local function advance()
        start_food_test_battle(app, click)
        click("BattleFront/BtnSkipHit")
        click("SettlementFront/BtnNextRoundHit")
    end
    local function select_food(visible, logical)
        click("OfferFront/Food" .. visible .. "/Hit")
        assert(app.raw.shop_ctrl.selection.index == logical)
    end
    local next_food = "ShopFront/BtnFoodNextHit"

    click("LobbyFront/BtnArenaHit")
    click("Overlays/BtnCloseHit")
    buy(1, 1)
    click("ShopFront/BtnRerollHit"); buy(1, 2)
    advance()
    click("ShopFront/BtnRerollHit"); buy(3, 3)
    click("ShopFront/BtnRerollHit"); buy(2, 4)
    advance(); buy(2, 5)
    for slot = 5, 3, -1 do sell(slot) end
    local foods = app.view_model().shop.foods
    assert(#foods == 5 and foods[1].id == "cupcake" and foods[2].id == "meat_bone")
    local first, second = foods[1].name, foods[2].name

    for _ = 1, 3 do click(next_food) end
    assert(node("OfferFront/Food1/Name").text == second)
    sell(2)
    assert(app.view_model().shop.foods[6].id == "bread_crumbs")
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/Name").text == first
        and node("OfferFront/Food2").visible and node("OfferFront/Food2/Name").text == second,
        "five to six slots must preserve access to slot 1")

    local tooltip = node("ShopFront/Tooltip")
    local header = node("ShopFront/Tooltip/Header")
    select_food(2, 2)
    assert(tooltip.visible and header.text:find(second, 1, true) == 1)
    OnUpdate(4.1)
    check_errors()
    assert(tooltip.visible and app.raw.shop_ctrl.selection.index == 2,
        "a same-page refresh must preserve the visible food selection")

    click(next_food)
    assert(node("OfferFront/Food2/Name").text == "面包屑")
    local old_tooltip_visible = tooltip.visible
    click("ShopFront/BtnFreezeHit")
    foods = app.view_model().shop.foods
    assert(not old_tooltip_visible and not foods[2].frozen and not foods[4].frozen,
        "leaving a food page must close its tooltip and block freeze on hidden food")
    click(next_food); click(next_food)
    assert(node("OfferFront/Food2/Name").text == second and not tooltip.visible,
        "returning to the first page must leave the old selection cleared")

    click(next_food); click(next_food)
    select_food(2, 6)
    click("TeamFront/Team1/Hit")
    click(next_food); click(next_food)
    select_food(2, 5)
    click("TeamFront/Team1/Hit")
    foods = app.view_model().shop.foods
    assert(foods[5].empty and foods[6].empty and foods[4].id == "bread_crumbs")
    select_food(2, 4)
    click("ShopFront/BtnFreezeHit")
    assert(app.view_model().shop.foods[4].frozen, "after five to four slots, visible slot 2 must still freeze original slot 4")

    click(next_food)
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/Name").text == first,
        "five to four slots must preserve access to slot 1")
    select_food(1, 1)
    click("TeamFront/Team1/Hit")
    foods = app.view_model().shop.foods
    assert(foods[1].empty and foods[2].id == "meat_bone" and foods[4].frozen)
    print("PASS arena food switch keeps slot 1 reachable across even shelf sizes")
end

local function room_stock_round_gate(from_lobby)
    local f = setup(2)
    local team = {unit(1, 1)}
    local old = stock(1, 7, {3, 2, 0}, team)
    old[5] = 1
    f.view(1, 2, 1, old, 0, 38)
    f.click("Overlays/BtnCloseHit")
    f.view(1, 4, 2, old, 0, 20, false, false, {1, 2})
    assert(f.app.raw.screen == "settlement" and f.node("WinVal").text == "0 胜")
    if from_lobby then
        return_to_lobby(f)
    else
        f.click("SettlementFront/BtnNextRoundHit")
        local count, advance = f.signal(2)
        assert(count == 1 and advance[6] == 65537)
        f.view(1, 4, 3, old, advance[11], 19, true, false, {1, 2})
    end

    -- The updated tally arrives during opening, while the market still belongs to Round 1.
    local opening_stock = stock(1, 7, {3, 2, 0}, team)
    opening_stock[5] = 2
    f.view(2, 1, 1, opening_stock)
    if from_lobby then f.click("LobbyFront/BtnContinueHit") end
    assert(f.app.raw.screen == "settlement" and f.node("WinVal").text == "1 胜")
    local bridge = f.bridge()
    assert(bridge.room_snapshot().own_wins == 1)

    local function assert_waiting()
        assert(f.app.raw.screen == "settlement" and not f.node("OfferFront").visible,
            "old stock opened Round 2 shop")
        assert(not bridge.room_snapshot().shop and not bridge.shop_snapshot(),
            "market cache exposed stock from another round")
        assert(bridge.room_snapshot().own_wins == 1 and f.node("WinVal").text == "1 胜")
    end
    f.view(2, 2, 1, old, 0, 38)
    assert_waiting()
    f.view(2, 2, 1, {}, 0, 37)
    assert_waiting()
    f.view(2, 2, 1, stock(3, 12, {8, 9, 10}, team), 0, 36)
    assert_waiting()
    f.click("OfferFront/Offer1/Hit")
    f.click("TeamFront/Team2/Hit")
    assert(f.signal(11) == 0 and not f.app.raw.shop_ctrl.selection)

    local fresh = stock(2, 10, {5, 6, 7}, team)
    fresh[5] = 2
    f.view(2, 2, 1, fresh, 0, 35)
    assert(f.app.raw.screen == "shop" and f.node("TopHud/GoldVal").text == "10")
    assert(f.node("TopHud/WinsVal").text == "1胜")
    local offer_uid = assert(bridge.shop_snapshot().pets[1].offer_uid)
    f.view(2, 2, 1, old, 0, 34)
    local current = bridge.room_snapshot().shop
    assert(current.round == 2 and current.pets[1].id == codec.wire_to_pet[5])
    assert(current.pets[1].offer_uid == offer_uid and bridge.room_snapshot().own_wins == 1)
    assert(bridge.round_snapshot(1).shop.round == 1)

    -- A reroll receipt on an old stock packet must carry over to the next current market.
    f.click("ShopFront/BtnRerollHit")
    local count, reroll = f.signal(10)
    assert(count == 1 and reroll[6] == 65538 and reroll[7] == 1)
    f.view(2, 2, 2, old, reroll[11], 33)
    assert(not bridge.pending_action() and bridge.shop_snapshot().reroll_pending)
    assert(bridge.shop_snapshot().pets[1].offer_uid == offer_uid)
    f.view(2, 2, 2, fresh, 0, 32)
    assert(not bridge.shop_snapshot().reroll_pending and bridge.shop_snapshot().pets[1].offer_uid ~= offer_uid)
    print("PASS room stock round gate through " .. (from_lobby and "Continue" or "settlement confirmation"))
end

local selected = arg and arg[1]
if selected then
    if selected == "stock-gate-settlement" or selected == "stock-gate-continue" then
        room_stock_round_gate(selected == "stock-gate-continue")
    elseif selected == "food-even-resize" then
        align_even_arena_food_group()
    elseif selected == "food-skip-empty" then
        skip_empty_arena_food_group()
    elseif selected == "food-group-switch" then
        switch_arena_food_group()
    elseif selected == "missed-settlement" or selected == "missed-settlement-wait-click" then
        missed_settlement(selected == "missed-settlement-wait-click")
    elseif selected == "ended-while-waiting" then
        ended_while_waiting()
    else
        assert(selected == "continue-opening" or selected == "continue-pending" or selected == "continue-normal")
        continue_round(selected)
    end
    return
end

for _, scenario in ipairs({
    {"opening", 1}, {"preparation", 1}, {"settlement", 1}, {"opening", 2, 1}, {"opening", 2, 2}, {"recovery", 1},
}) do
    local name, humans, seat = table.unpack(scenario)
    local f = setup(humans, false, seat)
    local team, previous = {unit(1, 1)}, {3, 2, 0}
    f.view(1, 2, 3, stock(1, 7, previous, team), 0, 38)
    local offers = {3, 4, 5}
    open_round(f, name, humans, 2, team, previous, offers)
    open_round(f, name, humans, 3, team, offers, {5, 6, 7})
end
setup(2, true)
print("PASS observer remains in lobby without a room subscription")

for _, mode in ipairs({"arena", "room"}) do
    local preview = client.new({seed = 7})
    assert(preview:start_mode(mode))
    assert(preview:buy_pet(1, 1))
    assert(preview:submit_turn())
    assert(preview:skip_battle())
    assert(preview:next_round())
    local vm = preview:view_model()
    assert(vm.screen == "shop" and vm.hud.round == 2 and vm.hud.gold == 10)
    assert(not vm.shop.team[1].empty)
    print("PASS " .. mode .. " offline preview")
end

for _, which in ipairs({"continue-opening", "continue-pending", "continue-normal"}) do
    continue_round(which)
end

missed_settlement(false)
missed_settlement(true)
ended_while_waiting()
room_battle_starting()
switch_arena_food_group()
skip_empty_arena_food_group()
align_even_arena_food_group()

room_stock_round_gate(false)
room_stock_round_gate(true)
