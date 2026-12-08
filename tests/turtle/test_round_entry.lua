-- Run from the repository root with lua5.4 -E tests/turtle/test_round_entry.lua.
local semantic_text = require("tests.support.semantic_ui_text")
package.path = "platform/?.lua;src/?.lua;" .. package.path
local client = require("turtle_client_state")
local online = require("turtle_online_bridge")
local release = require("autopets.release_data")
local codec = online.build_wire_codec("release")

local function noop() end
local function mount(seed, friend_duel)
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
    package.preload.turtle_client_pkg = function()
        local pkg = {
            online_bridge = friend_duel ~= false and online or nil,
            friend_duel = friend_duel ~= false,
        }
        for _, name in ipairs({"ui_common", "ui_shop", "ui_battle", "ui_overlays", "ui_online"}) do
            if name ~= "ui_online" or friend_duel ~= false then
                pkg[name] = require("turtle_" .. name)
            end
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
        if path == "BattleFront/BtnSkipHit" then
            for _ = 1, 100 do
                if stage_node(path).active and not app.view_model().battle.intro_alpha then break end
                OnUpdate(0.05)
            end
            assert(stage_node(path).active, "skip must become reachable after the opening")
        end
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

local function setup_duel(observer, seat)
    seat = seat or 1
    local app, node, handlers, requests, check_errors, click = mount(nil, true)
    local function receive(name, values) assert(handlers[name], name)(name, values) end
    local function last()
        return assert(requests[#requests])
    end
    local function lobby(command, request, match, phase, participant, latest)
        receive("AP_GameLobby", {match > 0 and 2 or 0, 2, 0, command, 0, request, 2,
            match > 0 and 4 or 0, 4, latest, match, phase, participant})
        check_errors()
    end
    receive("AP_SessionToken", {17, 23, 1})
    assert(last()[4] == 1 and last()[5] == 0)
    if observer then
        lobby(0, last()[7], 1, 2, 2, 0)
        assert(not handlers.AP_DuelSnapshot and not app.raw.session and app.raw.screen == "lobby")
        assert(not node("ShopFront").visible)
        return
    end
    lobby(0, last()[7], 0, 0, 0, 0)
    click("LobbyFront/BtnDuelHit")
    assert(last()[4] == 1 and last()[5] == 2)
    local choose = last()[7]
    lobby(2, choose, 1, 1, 1, choose)
    OnUpdate(3.5)
    assert(last()[4] == 1 and last()[5] == 0)
    lobby(0, last()[7], 1, 2, 1, choose)

    local version = 0
    local function view(round, phase_id, seq, market, ack, left, ready, repeat_ver, lives, opp_lives, match_id, result)
        if not repeat_ver then version = version + 1 end
        local wire_round = (match_id or 1) * 65536 + round
        if market and #market > 0 then
            receive("AP_DuelMarket", {wire_round, version, market})
        end
        local settled = phase_id == 1 or (phase_id == 2 and result ~= nil)
        local winner = phase_id == 2 and (lives == 0 and 3 - seat or seat) or 0
        receive("AP_DuelSnapshot", {2, seat, wire_round, phase_id, ready == true, false,
            settled and round or round - 1, version, seq, winner,
            0, left or 0, ack or 0, lives or 5, opp_lives or 5, result or (phase_id == 1 and 1 or 0)})
        check_errors()
    end
    local function signal(action)
        local count, packet = 0
        for _, req in ipairs(requests) do
            if req.signal == "AP_AuthAction" and req[4] == 2 and req[5] == action then
                count, packet = count + 1, req
            end
        end
        return count, packet
    end
    return {
        app = app, node = node, click = click, view = view, signal = signal, last = last, lobby = lobby,
        update = function(dt) OnUpdate(dt); check_errors() end,
        bridge = function() return assert(app.raw.session.online_bridge) end,
        receive = receive,
    }
end

local function return_to_lobby(f)
    local path = f.app.raw.screen == "shop" and "TopHud/BtnLobbyHit" or "SettlementFront/BtnToLobbyHit"
    f.click(path)
    f.click("Overlays/BtnConfirmHit")
    assert(f.app.raw.screen == "lobby")
end

local function duel_battle_starting()
    local function ready_shop()
        local f = setup_duel(false, 1)
        local market = stock(1, 7, {3, 2, 0}, {unit(1, 1)})
        f.view(1, 0, 1, market, 0, 3)
        f.app.raw.session.prefixId, f.app.raw.session.suffixId = 0, 0
        f.click("ShopFront/BtnBattleHit")
        local count, packet = f.signal(1)
        assert(count == 1, "ready was not sent")
        f.view(1, 0, 2, market, packet[8], 3, true)
        f.update(1)
        assert(f.bridge().room_snapshot().remaining == 2)
        assert(semantic_text(f.node("ShopFront/BtnBattleLabel")) == "等待对手…")
        assert(f.node("ShopFront/ToastBar").text == "已就绪，等待对手…")
        return f, market
    end

    local function starting(f, source)
        assert(f.app.raw.screen == "shop", source .. " left the shop before replay")
        local label = semantic_text(f.node("ShopFront/BtnBattleLabel"))
        assert(label == "正在开战…", source .. ": button showed " .. tostring(label))
        assert(f.node("ShopFront/ToastBar").text == "正在开战…")
        assert(f.node("ShopFront/BtnBattleHit").active == false)
        local feedback = f.app.raw.shop_ctrl.last_feedback
        f.click("ShopFront/BtnBattleHit")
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
        f.view(1, 0, 2, market, 0, 3, true)
        assert(semantic_text(f.node("ShopFront/BtnBattleLabel")) == "等待对手…")
        assert(f.node("ShopFront/BtnBattleHit").active)
    end)
    check("battle phase waits for verified replay", function()
        local f, market = ready_shop()
        f.view(1, 3, 2, market, 0, 2, false)
        starting(f, "battle phase")
        local id = release.pets[1].id
        local left = {{id = id, uid = 1, attack = 5, health = 5, level = 1, xp = 0}}
        local right = {{id = id, uid = 2, attack = 1, health = 1, level = 1, xp = 0}}
        f.receive("AP_DuelReplay", {65537, 12345, 1,
            online.encode_formation(left, "duel", codec), online.encode_formation(right, "duel", codec)})
        assert(f.app.raw.screen == "battle" and f.app.raw.battle_ctrl:has_battle())
        assert(not f.node("ShopFront").visible)
    end)
    check("elimination retains settlement", function()
        local f, market = ready_shop()
        f.view(1, 2, 2, market, 0, 0, false, false, 0, 5)
        assert(f.app.raw.screen == "settlement" and not f.node("ShopFront").visible)
        assert(f.signal(1) == 1)
    end)
    local function syncing(f)
        assert(f.app.raw.screen == "shop")
        assert(semantic_text(f.node("ShopFront/BtnBattleLabel")) == "等待同步…")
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
    check("reattaching after the deadline waits for a fresh current-duel view", function()
        local f, market = ready_shop()
        f.update(2)
        starting(f, "before detach")
        OnDisable()
        OnEnable()
        f.update(3)
        syncing(f)
        f.view(1, 3, 2, market, 0, 0, true, true)
        syncing(f)
        f.view(1, 3, 2, market, 0, 0, true, false, 5, 5, 0)
        syncing(f)
        f.view(1, 0, 2, market, 0, 4, true)
        assert(semantic_text(f.node("ShopFront/BtnBattleLabel")) == "等待对手…")
        assert(f.node("ShopFront/ToastBar").text == "已就绪，等待对手…")
        assert(f.node("ShopFront/BtnBattleHit").active)
        f.view(1, 3, 2, market, 0, 2, false)
        starting(f, "fresh battle phase")
    end)
    assert(#failures == 0, table.concat(failures, "\n"))
    assert(passed == 5)
end

local function duel_continue_and_advance()
    local f = setup_duel(false, 1)
    local team, offers = {unit(1, 1)}, {3, 2, 0}
    local old = stock(1, 7, offers, team)
    f.view(1, 0, 3, old, 0, 38)
    return_to_lobby(f)
    f.view(1, 0, 3, old, 0, 37)
    assert(f.app.raw.screen == "lobby")
    f.click("LobbyFront/BtnContinueHit")
    assert(f.app.raw.screen == "shop" and f.node("TopHud/GoldVal").text == "7")
    assert(f.signal(2) == 0 and f.signal(11) == 0)
    f.click("OfferFront/Offer2/Hit")
    f.click("TeamFront/Team2/Hit")
    local count, buy = f.signal(11)
    assert(count == 1 and buy[9] == 2 and buy[10] == 2)
    team[2], offers[2] = unit(2, 2), 0
    f.view(1, 0, 4, stock(1, 4, offers, team), buy[8], 36)
    assert(f.node("TopHud/GoldVal").text == "4" and f.node("TeamFront/Team2/LvPill").visible)

    -- Settlement -> Next Round -> Round 2 market
    f.view(1, 1, 4, stock(1, 4, offers, team), 0, 20)
    assert(f.app.raw.screen == "settlement")
    f.click("SettlementFront/BtnNextRoundHit")
    local adv_cnt, adv = f.signal(2)
    assert(adv_cnt == 1 and adv[6] == 65537)
    f.view(2, 0, 1, stock(2, 10, {3, 4, 5}, team), adv[8], 60)
    assert(f.app.raw.screen == "shop" and f.node("TopHud/GoldVal").text == "10")
    print("PASS duel continue and round advance")
end

local function solo_room_round_entry()
    local app, node, _, requests, _, click = mount(11, false)
    local function mp_request_count()
        local n = 0
        for _, req in ipairs(requests) do
            if req.signal ~= "AP_AudioBgm" and req.signal ~= "AP_StageExit" and req.signal ~= "AP_AchievementUnlock" then n = n + 1 end
        end
        return n
    end
    click("LobbyFront/BtnRoomHit")
    assert(app.raw.session and app.raw.session.mode == "solo_room" and app.raw.session.authority == "local_solo_room")
    assert(mp_request_count() == 0, "solo_room start must not send any multiplayer request")
    click("Overlays/BtnCloseHit")
    click("OfferFront/Offer1/Hit")
    click("TeamFront/Team1/Hit")
    click("ShopFront/BtnBattleHit")
    if app.view_model().team_name_picker then
        click("Overlays/SettingsBody/ToggleSoundHit")
        click("Overlays/SettingsBody/ToggleShakeHit")
        click("Overlays/NameCommitHit")
    end
    assert(app.raw.screen == "battle", "solo_room must enter battle immediately with zero countdown")
    click("BattleFront/BtnSkipHit")
    assert(app.raw.screen == "settlement")
    click("SettlementFront/BtnNextRoundHit")
    local vm = app.view_model()
    assert(vm.screen == "shop" and vm.hud.round == 2 and vm.hud.gold == 10)
    assert(#vm.standings == 8, "solo_room must maintain all 8 seats")
    assert(not vm.shop.team[1].empty)
    assert(mp_request_count() == 0, "solo_room round entry must remain 100% local")
    print("PASS solo_room immediate round entry (1+7 AI, 0 network requests)")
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
    click("ShopFront/BtnCtxActionHit")

    for index, names in ipairs({
        {"纸杯蛋糕", "蜂蜜"}, {"面包屑"}, {"蜂蜜", "面包屑"}, {"纸杯蛋糕", "蜂蜜"},
    }) do
        if index > 1 then click("ShopFront/BtnFoodNextHit") end
        assert(hit.active and label.visible, "selling the pigeon must enable the food switch")
        for slot = 1, 2 do
            local path = "OfferFront/Food" .. slot
            local expected = names[slot]
            assert(node(path).visible == (expected ~= nil), path .. " visibility in group " .. index)
            if expected then
                local want_price = expected == "面包屑" and "免费" or ""
                local price, die = node(path .. "/TopRight"), node(path .. "/TierDie")
                assert(price.text == want_price and price.visible, path .. " exception price in group " .. index)
                local visible_text = die.text:gsub("<color=#FFFFFF>.-</color>", "")
                local _, dots = visible_text:gsub("●", "")
                local real_offer = app.view_model().shop.foods[((index - 1) * 2 + slot - 1) % 3 + 1]
                assert(die.visible and dots == real_offer.tier, path .. " must show actual tier pips")
            end
        end
        if index == 3 then
            click("OfferFront/Food2/Hit")
            assert(node("ShopFront/Tooltip/Header").text:gsub("</?b>", "") == "面包屑",
                "the second visible slot must select the third food")
            assert(label.text == "切换食物 ›", "unexpected food switch label: " .. tostring(label.text))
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
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/TopRight").text == "",
        "consuming the bonus food must restore the first base slot")
    assert(node("OfferFront/Food2").visible and node("OfferFront/Food2/TopRight").text == "",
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
        click("ShopFront/BtnCtxActionHit")
    end
    local foods = app.view_model().shop.foods
    for slot = 3, 5 do assert(foods[slot].id == "bread_crumbs") end
    click(next_food)
    feed(1)
    feed(2)
    foods = app.view_model().shop.foods
    assert(foods[3].empty and foods[4].empty and foods[5].id == "bread_crumbs")

    click(next_food)
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/TopRight").text == "免费" and not node("OfferFront/Food2").visible,
        "the next nonempty food group must expose slot 5")
    click("OfferFront/Food1/Hit")
    assert(node("ShopFront/Tooltip/Header").text:gsub("</?b>", "") == "面包屑")
    click("ShopFront/BtnCtxActionHit")
    foods = app.view_model().shop.foods
    assert(foods[5].frozen and not foods[1].frozen and not foods[2].frozen)

    -- The five-slot cycle still wraps, and Food2 on the next overlapping group is slot 5.
    click(next_food)
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/TopRight").text == "")
    click(next_food)
    assert(not node("OfferFront/Food1").visible and node("OfferFront/Food2").visible and node("OfferFront/Food2/TopRight").text == "免费")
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
        click("ShopFront/BtnCtxActionHit")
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
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/TopRight").text == ""
        and node("OfferFront/Food2").visible and node("OfferFront/Food2/TopRight").text == "免费")
    sell(2)
    assert(app.view_model().shop.foods[6].id == "bread_crumbs")
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/TopRight").text == ""
        and node("OfferFront/Food2").visible and node("OfferFront/Food2/TopRight").text == "",
        "five to six slots must preserve access to slot 1")

    local tooltip = node("ShopFront/Tooltip")
    local header = node("ShopFront/Tooltip/Header")
    select_food(2, 2)
    assert(tooltip.visible and header.text:gsub("</?b>", ""):find(second, 1, true) == 1)
    OnUpdate(4.1)
    check_errors()
    assert(tooltip.visible and app.raw.shop_ctrl.selection.index == 2,
        "a same-page refresh must preserve the visible food selection")

    click(next_food)
    assert(node("OfferFront/Food2").visible and node("OfferFront/Food2/TopRight").text == "免费")
    local old_tooltip_visible = tooltip.visible
    click("ShopFront/BtnCtxActionHit")
    foods = app.view_model().shop.foods
    assert(not old_tooltip_visible and not foods[2].frozen and not foods[4].frozen,
        "leaving a food page must close its tooltip and block freeze on hidden food")
    click(next_food); click(next_food)
    assert(node("OfferFront/Food2").visible and node("OfferFront/Food2/TopRight").text == "" and not tooltip.visible,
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
    click("ShopFront/BtnCtxActionHit")
    assert(app.view_model().shop.foods[4].frozen, "after five to four slots, visible slot 2 must still freeze original slot 4")

    click(next_food)
    assert(node("OfferFront/Food1").visible and node("OfferFront/Food1/TopRight").text == "",
        "five to four slots must preserve access to slot 1")
    select_food(1, 1)
    assert(header.text:gsub("</?b>", ""):find(first, 1, true) == 1)
    click("TeamFront/Team1/Hit")
    foods = app.view_model().shop.foods
    assert(foods[1].empty and foods[2].id == "meat_bone" and foods[4].frozen)
    print("PASS arena food switch keeps slot 1 reachable across even shelf sizes")
end

local function battle_hud_lifecycle()
    local common = require("turtle_ui_common")
    local red, gray = common.hex(common.THEME.heart_on), common.hex(common.THEME.heart_off)
    local failures, reported = {}, {}
    local function expect(label, actual, expected)
        if actual ~= expected and not reported[label] then
            reported[label] = true
            failures[#failures + 1] = label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual)
        end
    end

    local function frame(app, node, label, round, player, enemy, enemy_wins)
        local vm = app.battle_frame_view_model()
        expect(label .. " screen", app.raw.screen, "battle")
        expect(label .. " round", vm.hud.round, round)
        expect(label .. " player lives", vm.hud.lives, player)
        for i = 1, 5 do
            local heart = node("Heart" .. i)
            expect(label .. " heart " .. i .. " visibility", heart.visible, true)
            expect(label .. " heart " .. i .. " color", heart.imageColor, i <= player and red or gray)
        end
        local enemy_stats = node("BattleFront/EnemyHeartVal")
        expect(label .. " enemy stats visibility", enemy_stats.visible, true)
        expect(label .. " enemy heart icon visibility", node("BattleFront/EnemyHeartIcon").visible, true)
        local tokens = {}
        for tok in tostring(enemy_stats.text or ""):gmatch("%S+") do tokens[#tokens + 1] = tok end
        expect(label .. " enemy lives", tokens[1], tostring(enemy))
        if enemy_wins ~= nil then
            expect(label .. " enemy win icon visibility", node("BattleFront/EnemyWinIcon").visible, true)
            expect(label .. " enemy wins", tokens[2], tostring(enemy_wins))
            expect(label .. " enemy round", tokens[3], tostring(round))
        else
            expect(label .. " enemy win icon visibility", node("BattleFront/EnemyWinIcon").visible, false)
            expect(label .. " enemy round", tokens[2], tostring(round))
            expect(label .. " player wins visibility", node("TopHud/WinsVal").visible, false)
        end
        return vm.battle
    end

    local function step_to_result(app, click, before_result)
        local battle = app.battle_frame_view_model().battle
        for _ = 1, battle.total_commits do
            click("BattleFront/BtnNextHit")
            local vm = app.battle_frame_view_model().battle
            if vm.frame and vm.frame.event and vm.frame.event.type == "result" then return end
            before_result()
        end
        error("fixture never reached a result frame")
    end

    local function settlement(app, node, label, lives, outcome)
        assert(app.raw.screen == "settlement", label)
        local view = assert(app.view_model().settlement)
        expect(label .. " round", view.round, 1)
        expect(label .. " lives", view.lives, lives)
        expect(label .. " outcome", view.outcome, outcome)
        expect(label .. " heart 5 color", node("Heart5").imageColor, lives == 5 and red or gray)
    end

    local app, node, _, _, _, click = mount(1)
    click("LobbyFront/BtnRoomHit")
    expect("AI shop lives", app.view_model().hud.lives, 5)
    click("OfferFront/Offer1/Hit")
    click("TeamFront/Team1/Hit")
    start_food_test_battle(app, click)
    local session = app.raw.session
    local authority = session.room:snapshot(session.player_id)
    local me = authority.seats[authority.seat]
    local opponent = authority.seats[me.opponent]
    assert(me.outcome == "loss" and me.lives == 4 and opponent.lives == 5 and opponent.wins == 1,
        "seed 1, offer 1 must be a real loss with a real AI win")
    expect("AI opening commit", frame(app, node, "AI opening", 1, 5, 5, 0).commit_index, 0)
    step_to_result(app, click, function()
        frame(app, node, "AI before result", 1, 5, 5, 0)
    end)
    frame(app, node, "AI result", 1, 4, 5, 1)
    click("BattleFront/BtnSkipHit")
    settlement(app, node, "AI settlement", 4, "loss")
    click("SettlementFront/BtnReplayHit")
    frame(app, node, "AI replay opening", 1, 5, 5, 0)
    OnDestroy()

    local id = release.pets[1].id
    local left = {{id = id, uid = 1, attack = 5, health = 5, level = 1, xp = 0}}
    local right = {{id = id, uid = 2, attack = 1, health = 1, level = 1, xp = 0}}
    local replay = {65537, 12345, 1, online.encode_formation(left, "duel", codec),
        online.encode_formation(right, "duel", codec)}
    local function duel(order, seat)
        local label = order .. " seat " .. seat
        local player, enemy = seat == 1 and 5 or 4, seat == 1 and 4 or 5
        local f = setup_duel(false, seat)
        local market = stock(1, 7, {3, 2, 0}, {unit(1, seat)})
        f.view(1, 0, 1, market, 0, 3, false, false, 5, 5)
        expect(label .. " preflight lives", f.app.view_model().hud.lives, 5)
        -- Keep team naming outside this timing fixture, as in duel_battle_starting.
        f.app.raw.session.prefixId, f.app.raw.session.suffixId = 0, 0
        f.click("ShopFront/BtnBattleHit")
        local count, request = f.signal(1)
        assert(count == 1, label .. " did not send Ready")
        f.view(1, 0, 2, market, request[8], 3, true, false, 5, 5)
        f.view(1, 3, 2, nil, 0, 0, true, false, 5, 5)
        local function finish_round_one()
            f.view(1, 1, 2, nil, 0, 0, false, false, player, enemy)
        end
        if order == "settlement-first" then finish_round_one() end
        f.receive("AP_DuelReplay", replay)
        assert(f.bridge().last_replay().verified, label .. " replay verification")
        expect(label .. " opening commit", frame(f.app, f.node, label .. " opening", 1, 5, 5).commit_index, 0)
        f.click("BattleFront/BtnNextHit")
        local commit = f.app.battle_frame_view_model().battle.commit_index
        if order == "replay-first" then finish_round_one() end
        local current = f.bridge().room_snapshot()
        assert(current.phase == "settlement" and current.lives == player and current.opponent_lives == enemy,
            label .. " round 1 settlement did not reach the bridge")
        expect(label .. " cursor after authority",
            frame(f.app, f.node, label .. " after authority", 1, 5, 5).commit_index, commit)
        step_to_result(f.app, f.click, function()
            frame(f.app, f.node, label .. " before result", 1, 5, 5)
        end)
        frame(f.app, f.node, label .. " result", 1, player, enemy)
        f.click("BattleFront/BtnPrevHit")
        frame(f.app, f.node, label .. " back before result", 1, 5, 5)
        f.click("BattleFront/BtnSkipHit")
        settlement(f.app, f.node, label .. " settlement", player, seat == 1 and "win" or "loss")
        local market2 = stock(2, 10, {2, 3, 0}, {unit(1, seat)})
        f.view(2, 0, 1, market2, 0, 3, false, false, player, enemy)
        f.click("SettlementFront/BtnReplayHit")
        expect(label .. " replay opening commit",
            frame(f.app, f.node, label .. " replay opening with round 2 current", 1, 5, 5).commit_index, 0)
        local player2, enemy2 = seat == 1 and player or player - 1, seat == 1 and enemy - 1 or enemy
        f.view(2, 1, 2, nil, 0, 0, false, false, player2, enemy2)
        current = f.bridge().room_snapshot()
        assert(current.round == 2 and current.phase == "settlement"
            and current.lives == player2 and current.opponent_lives == enemy2,
            label .. " round 2 settlement did not reach the bridge")
        step_to_result(f.app, f.click, function()
            frame(f.app, f.node, label .. " replay before result", 1, 5, 5)
        end)
        frame(f.app, f.node, label .. " replay result with round 2 settled", 1, player, enemy)
        OnDestroy()
    end

    for seat = 1, 2 do
        duel("settlement-first", seat)
        duel("replay-first", seat)
    end

    local function duel_edge(order, seat)
        local label = order .. " seat " .. seat
        local player, enemy = seat == 1 and 5 or 4, seat == 1 and 4 or 5
        local player2, enemy2 = seat == 1 and player or player - 1, seat == 1 and enemy - 1 or enemy
        local f = setup_duel(false, seat)
        local market = stock(1, 7, {3, 2, 0}, {unit(1, seat)})
        f.view(1, 0, 1, market, 0, 3, false, false, 5, 5)
        f.view(1, 3, 2, nil, 0, 0, true, false, 5, 5)
        local function send_opening()
            f.receive("AP_DuelReplay", replay)
            expect(label .. " opening", frame(f.app, f.node, label .. " opening HUD", 1, 5, 5).commit_index, 0)
        end

        if order ~= "successor-before-replay" then send_opening() end
        if order == "successor-without-preparation" then
            f.view(2, 1, 2, nil, 0, 0, false, false, player2, enemy2)
        else
            f.view(2, 0, 1, stock(2, 10, {2, 3, 0}, {unit(1, seat)}), 0, 3, false, false, player, enemy)
        end
        f.view(1, 1, 2, nil, 0, 0, false, false, player, enemy)
        assert(f.bridge().room_snapshot().round == 2 and f.bridge().round_snapshot(1).phase == "battle",
            label .. " the bridge should discard the old settlement packet")
        if order == "successor-before-replay" then send_opening() end
        step_to_result(f.app, f.click, function()
            frame(f.app, f.node, label .. " before result", 1, 5, 5)
        end)
        f.click("BattleFront/BtnSkipHit")

        if order == "successor-without-preparation" then
            local view = f.app.view_model().settlement
            expect(label .. " settlement round", view.round, 1)
            expect(label .. " unknown settlement lives", view.lives, nil)
            expect(label .. " unknown settlement hearts", f.node("Heart1").visible, false)
            expect(label .. " unknown settlement rank", view.standings[1].rank, nil)
            expect(label .. " hidden rank number", f.node("StandingsTable/Row1Text").text:find("#", 1, true), nil)
            f.click("SettlementFront/BtnReplayHit")
            step_to_result(f.app, f.click, function() end)
            expect(label .. " unknown result player lives", f.app.battle_frame_view_model().hud.lives, nil)
            expect(label .. " unknown result player hearts", f.node("Heart1").visible, false)
            expect(label .. " unknown result enemy hearts", f.node("BattleFront/EnemyHeartVal").visible, false)
        else
            settlement(f.app, f.node, label .. " initial settlement", player, seat == 1 and "win" or "loss")
            f.click("SettlementFront/BtnReplayHit")
            f.view(2, 1, 2, nil, 0, 0, false, false, player2, enemy2)
            step_to_result(f.app, f.click, function() end)
            frame(f.app, f.node, label .. " old result", 1, player, enemy)
            f.click("BattleFront/BtnSkipHit")
            settlement(f.app, f.node, label .. " old replay skip", player, seat == 1 and "win" or "loss")
            for _, row in ipairs(f.app.view_model().settlement.standings) do
                expect(label .. " old replay row " .. row.seat, row.lives, row.is_self and player or enemy)
            end
        end
        OnDestroy()
    end

    local function duel_generation_change()
        local f = setup_duel(false, 2)
        local market = stock(1, 7, {3, 2, 0}, {unit(1, 2)})
        f.view(1, 0, 1, market, 0, 3, false, false, 5, 5)
        f.receive("AP_DuelReplay", replay)
        assert(f.app.raw.screen == "battle")
        f.click("BattleFront/BtnSkipHit")
        return_to_lobby(f)
        f.receive("AP_GameLobby", {0, 2, 0, 0, 0, f.last()[7], 2, 0, 4, 0, 1, 0, 0})
        f.click("LobbyFront/BtnDuelHit")
        local choose = f.last()[7]
        f.lobby(2, choose, 2, 1, 1, choose)
        f.update(3.5)
        f.lobby(0, f.last()[7], 2, 2, 1, choose)
        f.view(1, 0, 1, market, 0, 3, false, false, 5, 5, 2)
        assert(f.app.raw.session.match_id == 2 and f.app.raw.screen == "shop", "new generation did not enter shop")
        f.view(2, 0, 1, stock(2, 10, {2, 3, 0}, {unit(1, 2)}), 0, 3, false, false, 4, 5, 1)
        f.view(1, 1, 2, nil, 0, 0, false, false, 4, 5, 1)
        f.receive("AP_DuelReplay", replay)
        assert(f.bridge().room_snapshot().match_id == 2 and f.bridge().room_snapshot().round == 1
            and not f.bridge().last_replay(), "old match changed the new match")
        f.receive("AP_DuelReplay", {131073, replay[2], replay[3], replay[4], replay[5]})
        frame(f.app, f.node, "new match frame 0", 1, 5, 5)
        f.view(1, 1, 2, nil, 0, 0, false, false, 4, 5, 2)
        step_to_result(f.app, f.click, function() end)
        frame(f.app, f.node, "new match result", 1, 4, 5)
        OnDestroy()
    end

    local function duel_historical_view(seat, terminal)
        local adapter = require("turtle_session_adapter")
        local round = terminal and 8 or 1
        local label = (terminal and "next-round terminal" or "next-round reversal") .. " seat " .. seat
        local pre = terminal and {1, 3} or {5, 5}
        local post = terminal and {1, 2} or {4, 5}
        local future = terminal and {0, 2} or {4, 4}
        local first_winner, next_winner = terminal and 1 or 2, terminal and 2 or 1
        local f = setup_duel(false, seat)
        local function view(r, phase, lives, result)
            local market = phase == 0 and stock(r, 7, {3, 2, 0}, {unit(1, seat)}) or nil
            f.view(r, phase, 2, market, 0, 3, false, false, lives[seat], lives[3 - seat], 1, result)
        end
        view(round, 0, pre)
        view(round, 1, post, first_winner)
        local first, second = replay[4], replay[5]
        if first_winner == 2 then first, second = second, first end
        f.receive("AP_DuelReplay", {65536 + round, 12345, first_winner, first, second})
        assert(f.bridge().last_replay() and f.bridge().last_replay().verified, label)
        f.click("BattleFront/BtnSkipHit")
        view(round + 1, 0, post)
        f.click("SettlementFront/BtnReplayHit")
        view(round + 1, terminal and 2 or 1, future, next_winner)
        local latest = f.bridge().room_snapshot()
        assert(latest.round == round + 1 and latest.phase == (terminal and "ended" or "settlement"), label)
        local live_rows = adapter.build_standings(latest, seat, "self")
        expect(label .. " live leader", live_rows[1].seat, terminal and 2 or 1)

        f.click("BattleFront/BtnSkipHit")
        local historical = assert(f.app.view_model().settlement)
        local outcome = seat == first_winner and "win" or "loss"
        expect(label .. " old round", historical.round, round)
        expect(label .. " old lives", historical.lives, post[seat])
        expect(label .. " old outcome", historical.outcome, outcome)
        expect(label .. " old leading seat", historical.standings[1].seat, 2)
        expect(label .. " old leading rank", historical.standings[1].rank, 1)
        expect(label .. " old leading lives", historical.standings[1].lives, post[2])
        expect(label .. " old trailing seat", historical.standings[2].seat, 1)
        expect(label .. " old trailing rank", historical.standings[2].rank, 2)
        expect(label .. " rendered old leader identity",
            f.node("StandingsTable/Row1Text").text:find("★", 1, true) ~= nil, seat == 2)
        expect(label .. " old title", historical.final_title, adapter.OUTCOME_LABELS[outcome])
        expect(label .. " rendered old title", f.node("SettlementFront/ResultTitle").text, adapter.OUTCOME_LABELS[outcome])
        expect(label .. " old mode badge", f.node("SettlementFront/ModeBadge").text, "好友 1v1 第 " .. round .. " 轮")
        if terminal then
            expect(label .. " live return button", semantic_text(f.node("SettlementFront/BtnNextRoundLabel")), "返回大厅")
            f.receive("AP_DuelReplay", {65537 + round, 12345, next_winner, replay[5], replay[4]})
            f.click("BattleFront/BtnSkipHit")
            expect(label .. " actual terminal round", f.app.view_model().settlement.round, round + 1)
            expect(label .. " actual terminal title", f.node("SettlementFront/ResultTitle").text,
                seat == 2 and "1v1 决斗获胜！" or "止步第 2 名")
        end
        OnDestroy()
    end

    for seat = 1, 2 do
        duel_historical_view(seat, false)
        duel_historical_view(seat, true)
        duel_edge("replay-before-successor", seat)
        duel_edge("successor-before-replay", seat)
        duel_edge("successor-without-preparation", seat)
    end
    duel_generation_change()

    assert(#failures == 0, "\n" .. table.concat(failures, "\n"))
    print("PASS battle HUD lifecycle")
end

local selected = arg and arg[1]
if selected then
    if selected == "hud-lifecycle" then
        battle_hud_lifecycle()
    elseif selected == "duel-battle-starting" then
        duel_battle_starting()
    elseif selected == "food-even-resize" then
        align_even_arena_food_group()
    elseif selected == "food-skip-empty" then
        skip_empty_arena_food_group()
    elseif selected == "food-group-switch" then
        switch_arena_food_group()
    elseif selected == "solo-room" then
        solo_room_round_entry()
    else
        duel_continue_and_advance()
    end
    return
end

setup_duel(true)
print("PASS observer remains in lobby without a duel subscription")

for _, mode in ipairs({"arena", "solo_room"}) do
    local preview = client.new({seed = 7})
    assert(preview:start_mode(mode))
    assert(preview:buy_pet(1, 1))
    assert(preview:submit_turn())
    assert(preview:skip_battle())
    assert(preview:next_round())
    local vm = preview:view_model()
    assert(vm.screen == "shop" and vm.hud.round == 2 and vm.hud.gold == 10)
    assert(not vm.shop.team[1].empty)
    print("PASS " .. mode .. " local round entry")
end

local function cp2b_solo_eliminated_and_arena_standings_guard()
    local app, node, _, _, check_errors, click = mount(nil, false)
    -- Arena hides standings and clicking BtnStandingsHit never opens StandingsTable
    click("LobbyFront/BtnArenaHit")
    check_errors()
    assert(app.raw.session.mode == "arena")
    assert(not node("TopHud/BtnStandingsBg").visible)
    click("TopHud/BtnStandingsHit")
    check_errors()
    assert(not node("StandingsTable").visible, "Arena must never open 8-row StandingsTable")

    -- Solo Room eliminated before room ends: BtnNextRound="再来一局", BtnFastForward="快进查看房间最终排行"
    app, node, _, _, check_errors, click = mount(nil, false)
    click("LobbyFront/BtnRoomHit")
    check_errors()
    local seat = app.raw.session.room.seats[app.raw.session.seat]
    seat.lives = 1
    assert(app.raw:buy_pet(1))
    seat.store.team[1].attack, seat.store.team[1].health = 1, 1
    local tries = 0
    while not (app.raw:view_model().settlement and app.raw:view_model().settlement.ended) and tries < 25 do
        tries = tries + 1
        local sc = app.raw.screen
        if sc == "shop" then
            if #seat.store.team == 0 then assert(app.raw:buy_pet(1)) end
            seat.store.team[1].attack, seat.store.team[1].health = 1, 1
            click("ShopFront/BtnBattleHit")
            if app.team_name_picker() then
                click("Overlays/SettingsBody/ToggleSoundHit")
                click("Overlays/SettingsBody/ToggleShakeHit")
                click("Overlays/NameCommitHit")
            end
        elseif sc == "battle" then
            click("BattleFront/BtnSkipHit")
        elseif sc == "settlement" then
            click("SettlementFront/BtnNextRoundHit")
        end
        check_errors()
    end
    local set = app.raw:view_model().settlement
    assert(set and set.ended == true and set.finale_state == "solo_eliminated")
    assert(semantic_text(node("SettlementFront/BtnNextRoundLabel")) == "再来一局",
        "eliminated player must see 再来一局, never 下一轮")
    assert(node("SettlementFront/BtnFastForwardHit").active == true)
    assert(semantic_text(node("SettlementFront/BtnFastForwardLabel")) == "快进查看房间最终排行")
    for i, row in ipairs(set.standings) do
        local expected = row.place and ("#" .. row.place) or "—"
        assert(node("StandingsTable/Row" .. i .. "Rank").text == expected)
    end
    local snap_before = app.raw.session.lineup_snapshot
    click("SettlementFront/BtnFastForwardHit")
    check_errors()
    assert(app.raw:view_model().settlement.room_ended == true, "BtnFastForward must finish remaining AI room")
    assert(node("StandingsTable").visible == true, "BtnFastForward must open final 8-row Leaderboard")
    assert(app.raw.session.lineup_snapshot == snap_before, "BtnFastForward must preserve business lineup_snapshot")
    click("Overlays/BtnCloseHit")
    assert(node("StandingsTable").visible and not node("Overlays").visible,
        "Closing the final standings modal must restore the inline eight-seat result")
    click("SettlementFront/BtnNextRoundHit")
    check_errors()
    assert(app.raw.screen == "shop" and app.raw:view_model().hud.round == 1,
        "clicking 再来一局 on finale must start a clean fresh solo_room run")
    print("PASS CP2-B solo_room eliminated BtnFastForward/Restart & Arena standings guard")
end

solo_room_round_entry()
cp2b_solo_eliminated_and_arena_standings_guard()
duel_continue_and_advance()
duel_battle_starting()
switch_arena_food_group()
skip_empty_arena_food_group()
align_even_arena_food_group()
