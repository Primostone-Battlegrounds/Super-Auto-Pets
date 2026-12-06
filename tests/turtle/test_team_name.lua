package.path = "./src/?.lua;./platform/?.lua;" .. package.path

local client_mod = require("turtle_client_state")
local semantic_text = require("tests.support.semantic_ui_text")

local function noop() end

local Node = {}
Node.__index = Node

function Node.new()
    return setmetatable({children = {}, listeners = {}, alive = true}, Node)
end

function Node:GetChild(name)
    if not self.children[name] then self.children[name] = Node.new() end
    return self.children[name]
end

function Node:FindChild(path)
    local node = self
    for part in path:gmatch("[^/]+") do node = node:GetChild(part) end
    return node
end

function Node:SetActive(value) self.active = value end
function Node:SetVisible(value) self.visible = value end
function Node:SetAnchoredPosition(x, y) self.x, self.y = x, y end
function Node:SetSizeDelta(w, h) self.w, self.h = w, h end
function Node:AddCursorEventListener(event, callback) self.listeners[event] = callback end
function Node:RemoveCursorEventListener(event) self.listeners[event] = nil end

local function close_presses(click)
    local index = 1
    while true do
        local name, value = debug.getupvalue(click, index)
        if name == "close_down" then return value end
        assert(name, "Close press tracking is missing")
        index = index + 1
    end
end

local function test_native_first_battle_button()
    local root, seed, rendered_battles = Node.new(), 17, 0
    local stage = root:GetChild("Stage")
    local common = setmetatable({
        apply_9slice_plates = noop,
        new_portrait_pool = function() return {clear_all = noop} end,
        new_audio = noop,
    }, {__index = require("turtle_ui_common")})
    local function show_panel(panel)
        return function(mounted_stage)
            common.set_vis(mounted_stage:GetChild(panel), true)
        end
    end
    local overlays = setmetatable({
        render_lobby = show_panel("LobbyFront"), render_settlement = show_panel("SettlementFront"),
    },
        {__index = require("turtle_ui_overlays")})
    local show_battle = show_panel("BattleFront")
    local client
    local package_mock = {
        ui_common = common,
        ui_shop = {
            render_hud = noop,
            render = show_panel("ShopFront"),
            reset_juice = noop,
            has_active_juice = function() return false end,
            food_slot_count = require("turtle_ui_shop").food_slot_count,
        },
        ui_overlays = overlays,
        ui_battle = {render = function(mounted_stage)
            rendered_battles = rendered_battles + 1
            show_battle(mounted_stage)
        end},
        create_client = function(opts)
            client = client_mod.new(opts)
            local wrapped = {raw = client}
            for name, method in pairs(client_mod) do
                if type(method) == "function" then
                    wrapped[name] = function(...) return method(client, ...) end
                end
            end
            return wrapped
        end,
    }

    local native = setmetatable({
        Enum = {CursorEventType = {CursorClick = "click", CursorDown = "down"}},
        script = {object = root, EnableUpdate = noop, GetParam = function() return seed end},
        require = function(name)
            assert(name == "turtle_client_pkg")
            return package_mock
        end,
        printerr = error,
    }, {__index = _G})
    assert(loadfile("./platform/turtle_ui.lua", "t", native))()
    native.OnStart()
    local function click(path, touch)
        local listeners = stage:FindChild(path).listeners
        if touch and listeners.down then listeners.down(touch) end
        assert(listeners.click, "missing CursorClick handler: " .. path)(touch)
    end
    local function overlay(path) return stage:FindChild("Overlays/" .. path) end

    click("LobbyFront/BtnArenaHit")
    click("ShopFront/BtnBattleHit")
    assert(client.screen == "shop" and not stage:GetChild("Overlays").visible)
    assert(client:buy_pet(1))
    local rng_before = client.session.run.battle_rng.state
    click("ShopFront/BtnBattleHit")
    assert(client.screen == "shop" and stage:GetChild("Overlays").visible,
        "the first battle button must open naming before starting combat")
    local picker = assert(client:team_name_picker())
    assert(#picker.prefixes == 3 and #picker.suffixes == 3 and rendered_battles == 0)
    for _, words in ipairs({picker.prefixes, picker.suffixes}) do
        assert(words[1].id ~= words[2].id and words[1].id ~= words[3].id and words[2].id ~= words[3].id)
    end
    assert(not overlay("Scrim").visible and not overlay("ModalPaper").visible and overlay("ScrimHit").active)
    assert(not stage:GetChild("ShopFront").visible and not stage:GetChild("PortraitPool").visible)
    local rows = {{"ToggleSound", "ToggleSpeed", "ToggleFlash"}, {"ToggleShake", "ToggleTips", "ToggleExtra"}}
    for _, row in ipairs(rows) do
        local previous
        for _, key in ipairs(row) do
            local hit = overlay("SettingsBody/" .. key .. "Hit")
            local word = overlay("SettingsBody/" .. key .. "Label")
            assert(hit.active and hit.w >= 188 and hit.h >= 56 and word.fontSize >= 20)
            assert(hit.x == word.x and hit.y == word.y and hit.w == word.w and hit.h == word.h)
            if previous then assert(hit.x - previous.x >= 216 and hit.y == previous.y) end
            previous = hit
        end
    end
    local upper = overlay("SettingsBody/ToggleSoundHit")
    local lower = overlay("SettingsBody/ToggleShakeHit")
    assert(upper.y - lower.y - (upper.h + lower.h) / 2 >= 16)
    assert(overlay("NamePreviewText").x < overlay("BtnCloseHit").x and overlay("NameCommitHit").x > 0)

    assert(not overlay("NameCommitHit").active)
    assert(semantic_text(overlay("BtnConfirmLabel")) == "选择后缀（3 选 1）"
        and overlay("BtnConfirmLabel").active and overlay("GuideBody").active
        and not overlay("BtnConfirmHit").active and not overlay("BtnConfirmHit").listeners.click,
        "The shared caption must stay non-interactive and NameCommit must remain the only submit button")
    click("Overlays/NameCommitHit")
    click("ShopFront/BtnBattleHit")
    assert(client:team_name_picker() == picker and rendered_battles == 0)

    -- Cycle through all 9 combinations via "换个组合" without redrawing words, changing IDs, or mutating RNG
    local orig_p = {picker.prefixes[1].id, picker.prefixes[2].id, picker.prefixes[3].id}
    local orig_s = {picker.suffixes[1].id, picker.suffixes[2].id, picker.suffixes[3].id}
    local seen_combos, first_combo = {}, nil
    for step = 1, 9 do
        click("Overlays/BtnCycleComboHit")
        local key = tostring(picker.prefixId) .. ":" .. tostring(picker.suffixId)
        assert(not seen_combos[key], "9-combo cycle repeated early at step " .. step)
        seen_combos[key] = true
        if step == 1 then first_combo = key end
        assert(semantic_text(overlay("NamePreviewText")) == picker.preview and overlay("NameCommitHit").active)
    end
    click("Overlays/BtnCycleComboHit")
    assert(tostring(picker.prefixId) .. ":" .. tostring(picker.suffixId) == first_combo,
        "10th cycle must wrap cleanly back to combo #1")
    for i = 1, 3 do
        assert(picker.prefixes[i].id == orig_p[i] and picker.suffixes[i].id == orig_s[i],
            "combo cycle must never redraw words or change stable IDs")
    end
    assert(client.session.run.battle_rng.state == rng_before, "combo cycle must never mutate battle RNG")

    -- Dedicated 2x3 word buttons (including row 3 ToggleFlash / ToggleExtra) must not mutate settings
    local audio_mode = client.settings.audio_mode
    click("Overlays/SettingsBody/ToggleSoundHit")
    assert(client.settings.audio_mode == audio_mode)
    click("Overlays/SettingsBody/ToggleExtraHit")
    assert(semantic_text(overlay("NamePreviewText")) == picker.prefixes[1].text .. picker.suffixes[3].text)

    -- Stale-touch protection on BtnCloseHit ("再想想") across disable/enable and long-hold expiry
    local close = overlay("BtnCloseHit").listeners
    local stale_count = 1024
    local old_click = assert(close.click)
    for touch_id = 1, stale_count do
        close.down({touchId = touch_id})
    end
    native.OnUpdate(3)
    native.OnDisable()
    native.OnEnable()
    old_click()
    for touch_id = 1, stale_count do
        local callback = touch_id % 2 == 0 and old_click or close.click
        callback({touchId = touch_id})
    end
    native.OnUpdate(1)
    for touch_id = 1, stale_count do
        local callback = touch_id % 2 == 0 and old_click or close.click
        callback({touchId = touch_id})
    end
    assert(client:team_name_picker() == picker, "duplicate stale cancel clicks must be ignored after re-enable")

    local held = {touchId = stale_count + 1}
    close.down(held)
    native.OnUpdate(1.1)
    local down = close_presses(close.click)
    local retained_stale = 0
    for touch_id = 1, stale_count do
        if down[touch_id] then retained_stale = retained_stale + 1 end
    end
    assert(retained_stale == 0, "expired stale Close presses retained: " .. retained_stale)
    native.OnUpdate(30)
    assert(close_presses(close.click)[held.touchId], "a long hold on the current picker must stay tracked")
    old_click()
    assert(client:team_name_picker() == picker, "an old callback must still be ignored after expiry")

    -- Releasing current long hold on "再想想" cancels naming cleanly back to Shop without locking name or submitting!
    close.click(held)
    assert(client:team_name_picker() == nil and client.screen == "shop" and rendered_battles == 0,
        "cancelling via 再想想 must return to Shop without starting battle")
    assert(client.session.prefixId == nil and client.session.suffixId == nil,
        "cancelling must not lock team name")
    assert(stage:GetChild("ShopFront").visible and stage:GetChild("PortraitPool").visible)
    assert(not overlay("ScrimHit").active)

    -- Clicking End Turn again MUST re-open the exact same deterministic naming flow (never skip naming!)
    click("ShopFront/BtnBattleHit")
    local picker2 = assert(client:team_name_picker(), "retrying battle after cancel must re-open naming")
    assert(picker2.preview == nil and not overlay("NameCommitHit").active)
    for i = 1, 3 do
        assert(picker2.prefixes[i].id == orig_p[i] and picker2.suffixes[i].id == orig_s[i],
            "re-opened naming must draw the exact same deterministic word pool")
    end

    -- Select the third option of each row and commit once.
    click("Overlays/SettingsBody/ToggleFlashHit")
    click("Overlays/SettingsBody/ToggleExtraHit")
    local chosen = picker2.prefixes[3].text .. picker2.suffixes[3].text
    assert(semantic_text(overlay("NamePreviewText")) == chosen and overlay("NameCommitHit").active)
    assert(client.session.run.battle_rng.state == rng_before)

    local close2 = overlay("BtnCloseHit").listeners
    local stale_cancel_click = assert(close2.click)
    local across_modal = {touchId = 42}
    if close2.down then close2.down(across_modal) end
    click("Overlays/NameCommitHit")
    click("Overlays/NameCommitHit")
    assert(rendered_battles == 1 and client.screen == "battle")
    assert(client:battle_frame_view_model().team_name == chosen)

    click("BattleFront/BtnPauseHit")
    assert(client:battle_frame_view_model().paused)
    click("TopHud/BtnSettingsHit")
    assert(client.settings_open)
    native.OnUpdate(6)
    stale_cancel_click()
    assert(client.settings_open, "a queued cancel callback must not close settings")
    close2.click(across_modal)
    assert(client.settings_open, "a cancel touch held across six seconds must not close settings")
    native.OnUpdate(1)
    close2.click(across_modal)
    assert(client.settings_open, "a duplicate stale close must not dismiss settings")
    click("Overlays/BtnCloseHit", across_modal)
    assert(not client.settings_open, "fresh touch must close settings")
    click("TopHud/BtnLobbyHit")
    assert(client.battle_menu_open and not client.confirm_lobby_open, "BtnLobbyHit toggles BattleMenu in battle")
    click("BattleMenu/BtnBattleLobbyHit")
    assert(client.confirm_lobby_open and not client.battle_menu_open)
    click("Overlays/BtnCloseHit")
    assert(not client.confirm_lobby_open and client.screen == "battle", "callback-only Close must dismiss lobby confirmation")
    assert(client:battle_frame_view_model().paused, "closing ConfirmLobby must restore prior paused state")

    local direct = client_mod.new({seed = seed})
    assert(direct:start_mode("arena") and direct:buy_pet(1) and direct:submit_turn())
    assert(client.session.run.battle_rng.state == direct.session.run.battle_rng.state)
    assert(client:skip_battle() and client:return_to_lobby() and client:continue_match())
    assert(client:view_model().team_name == chosen and client:next_round())
    click("TopHud/BtnSettingsHit")
    assert(overlay("SettingsBody/ToggleSoundHit").w == 56, "Primary settings shows compact 1x speed button")
    click("Overlays/SettingsBody/ToggleExtraHit")
    assert(client.settings_more and overlay("SettingsBody/ToggleSoundHit").w == 430, "Secondary More Settings restores 430px toggle rows")
    click("Overlays/BtnConfirmHit")
    assert(not client.settings_open and not client.settings_more)
    local before_second_battle = rendered_battles
    click("ShopFront/BtnBattleHit")
    assert(rendered_battles == before_second_battle + 1 and client:view_model().team_name == chosen)

    assert(client:restart() and client:buy_pet(1))
    click("ShopFront/BtnBattleHit")
    assert(client:team_name_picker() ~= picker2 and client:team_name_picker().preview == nil)
    assert(client.session.prefixId == nil and client.session.suffixId == nil)
    native.OnDestroy()
end

local function test_solo_room_naming()
    local client = client_mod.new({seed = 19})
    assert(client:start_mode("solo_room"))
    assert(client:buy_pet(1))
    assert(client:request_battle())
    local picker = assert(client:team_name_picker())
    assert(client:select_team_name_word("prefix", 1) and client:select_team_name_word("suffix", 2))
    local chosen = assert(client:team_name_picker().preview)
    assert(client:confirm_team_name())
    assert(client.screen == "battle" and client:battle_frame_view_model().team_name == chosen)
    assert(client:skip_battle() and client:next_round())
    assert(client:view_model().team_name == chosen)

    -- An eight-seat fixture with a forfeited guest gives the player the real room bye.
    client = client_mod.new({seed = 5})
    assert(client:start_mode("solo_room"))
    local session = client.session
    local room = require("autopets.turtle.multiplayer").new_room(5, {seats = 8, catalog = client.catalog})
    assert(room:join(session.player_id) == session.seat and room:join("fixture_guest"))
    assert(room:start() and room:leave("fixture_guest"))
    session.room = room
    assert(client:buy_pet(1) and client:request_battle())
    assert(client:select_team_name_word("prefix", 1) and client:select_team_name_word("suffix", 1))
    local ok, reason = client:confirm_team_name()
    assert(ok and reason == "bye" and client.screen == "settlement")
    assert(not client.battle_ctrl:has_battle() and not client.last_settlement.can_replay_battle)
    assert(client.last_settlement.lives_delta == 0 and client.last_settlement.wins_delta == 0)
    assert(not client:confirm_team_name() and client:view_model().team_name)
end

local function test_authoritative_ready_receipts()
    local bridge_mod = require("turtle_online_bridge")
    local catalog = require("autopets.turtle.catalog")
    local engine = require("autopets.turtle.engine")
    local codec = bridge_mod.build_wire_codec(catalog, "turtle")
    local left = {{id = "bison", uid = 1, attack = 12, health = 12, level = 1, xp = 0}}
    local right = {{id = "ant", uid = 2, attack = 2, health = 1, level = 1, xp = 0}}
    local red = assert(bridge_mod.encode_formation(left, "duel", codec))
    local blue = assert(bridge_mod.encode_formation(right, "duel", codec))
    assert(engine.resolve(left, right, 777, catalog).outcome == "win")
    local raw = {1, 1, 7, 0, 0, 1, 0, 0, 0, 0, 0, codec.pet_to_wire.bison, 1, 12, 12,
        bridge_mod.pack_level_perk(1, nil, codec), 0}
    for _ = 1, 24 do raw[#raw + 1] = 0 end

    local function connected_duel()
        local match_id, handlers, packets, ready = 1, {}, {}, {}
        local client = client_mod.new({seed = 17, friend_duel = true})
        local bridge = bridge_mod.new({
            wire_profile = "turtle",
            require_lifecycle = true,
            transport = {
                register = function(name, cb) handlers[name] = cb end,
                unregister = function(name) handlers[name] = nil end,
                send = function(name, fields)
                    local packet = {}
                    for i, field in ipairs(fields) do packet[i] = field[2] end
                    packets[#packets + 1] = packet
                    if name == "AP_DuelRequest" and packet[1] == 1 then ready[#ready + 1] = packet end
                end,
            },
            on_update = function(kind)
                if client.session and kind ~= "lobby" and kind ~= "action_timeout" then client:sync_server_state(kind) end
            end,
        })
        local function lobby(mode, requested, id, phase, participant)
            local token = packets[#packets][3]
            handlers.AP_GameLobby(nil, {mode, 2, 0, requested, 0, token, 2, mode == 0 and 0 or 4, 4,
                requested == 0 and 0 or token, id, phase, participant})
        end
        local function view(version, phase_id, sequence, is_ready, ack, remaining, id, seat)
            local wire_round = (id or match_id) * 65536 + 1
            handlers.AP_DuelMarket(nil, {wire_round, version, raw})
            handlers.AP_DuelSnapshot(nil, {2, seat or 1, wire_round, phase_id, is_ready, false,
                phase_id == 1 and 1 or 0, version, sequence, 0, 0, remaining or 60, ack or 0, 5, 5,
                phase_id == 1 and 1 or 0})
        end
        assert(bridge.connect())
        lobby(0, 0, 0, 0, 0)
        assert(bridge.request_mode("friend_duel"))
        lobby(2, 2, match_id, 1, 1)
        assert(bridge.query_lobby())
        lobby(2, 0, match_id, 2, 1)
        view(1, 0, 1, false)
        assert(client:start_mode("friend_duel", {online_bridge = bridge, require_online = true}))
        return {
            client = client, bridge = bridge, ready = ready, view = view, lobby = lobby,
            replay = function() handlers.AP_DuelReplay(nil, {match_id * 65536 + 1, 777, 1, red, blue}) end,
        }
    end

    local function choose(duel)
        local c = duel.client
        assert(c:request_battle())
        assert(c:select_team_name_word("prefix", 2) and c:select_team_name_word("suffix", 3))
        return assert(c:team_name_picker().preview)
    end

    local late = connected_duel()
    local c = late.client
    local wanted = choose(late)
    assert(#late.ready == 0 and c:confirm_team_name() and #late.ready == 1)
    assert(not c:confirm_team_name() and c:view_model().team_name_busy)
    local packet = late.ready[1]
    assert(packet[3] == 1)
    late.replay()
    late.view(4, 1, 2, false, 0)
    assert(not c:team_name_picker() and not c:view_model().team_name)
    late.view(3, 0, 2, true, packet[4] + 1)
    late.view(3, 0, 2, true, packet[4], 60, 2)
    late.view(3, 0, 2, true, packet[4], 60, 1, 2)
    late.view(3, 0, 3, true, packet[4])
    assert(not c:view_model().team_name and late.bridge.match_state().version == 4)
    late.view(3, 0, 2, true, packet[4])
    assert(c:battle_frame_view_model().team_name == wanted and late.bridge.match_state().phase == "settlement")
    assert(late.bridge.match_state().version == 4 and #late.ready == 1 and not c:confirm_team_name())
    assert(c:skip_battle() and c:return_to_lobby() and c:reconnect_player() and c:continue_match())
    assert(c:view_model().team_name == wanted)

    local retry = connected_duel()
    c = retry.client
    wanted = choose(retry)
    assert(c:disconnect_player())
    local ok, reason = c:confirm_team_name()
    assert(not ok and reason == "disconnected" and #retry.ready == 0)
    assert(c:team_name_picker().preview == wanted and not c:view_model().team_name_busy)
    assert(c:reconnect_player())
    retry.view(2, 0, 1, false)
    assert(c:confirm_team_name() and #retry.ready == 1)
    retry.view(3, 0, 1, false, retry.ready[1][4])
    assert(c:team_name_picker().preview == wanted and not c:view_model().team_name_busy)
    assert(c:select_team_name_word("prefix", 1))
    local edited = c:team_name_picker().preview
    assert(edited ~= wanted and c:confirm_team_name() and #retry.ready == 2)
    retry.view(3, 0, 1, false, retry.ready[1][4])
    assert(c:view_model().team_name_busy and not c:view_model().team_name)
    retry.view(4, 0, 2, true, retry.ready[2][4])
    assert(c:view_model().team_name == edited and not c:team_name_picker())

    local wrong_seat = connected_duel()
    c = wrong_seat.client
    wanted = choose(wrong_seat)
    assert(c:confirm_team_name() and #wrong_seat.ready == 1)
    local pending = assert(wrong_seat.bridge.pending_action())
    local token = wrong_seat.ready[1][4]
    wrong_seat.view(2, 0, 1, false, token, 60, 1, 2)
    assert(wrong_seat.bridge.pending_action() == pending)
    assert(not c:confirm_team_name() and #wrong_seat.ready == 1)
    wrong_seat.view(4, 1, 2, true, 0, 60, 1, 2)
    assert(wrong_seat.bridge.pending_action() == pending)
    local view = wrong_seat.bridge.match_state()
    assert(view.seat == 1 and view.version == 1 and view.phase == "preparation")
    assert(c:team_name_picker().preview == wanted and not c:view_model().team_name)
    wrong_seat.view(3, 0, 2, true, token)
    assert(c:view_model().team_name == wanted and not wrong_seat.bridge.pending_action())

    assert(wrong_seat.bridge.leave_match())
    wrong_seat.lobby(2, 4, 1, 2, 2)
    assert(c:abandon_match() and wrong_seat.bridge.query_lobby())
    wrong_seat.lobby(0, 0, 1, 0, 0)
    assert(wrong_seat.bridge.request_mode("friend_duel"))
    wrong_seat.lobby(2, 2, 2, 1, 1)
    assert(wrong_seat.bridge.query_lobby())
    wrong_seat.lobby(2, 0, 2, 2, 1)
    wrong_seat.view(1, 0, 1, false, 0, 60, 2)
    assert(c:start_mode("friend_duel", {online_bridge = wrong_seat.bridge, require_online = true}))
    assert(c.session.match_id == 2 and not c:view_model().team_name)
    wanted = choose(wrong_seat)
    assert(c:confirm_team_name() and #wrong_seat.ready == 2)
    wrong_seat.view(2, 0, 2, true, wrong_seat.ready[2][4], 60, 2)
    assert(c:view_model().team_name == wanted)

    local observer = connected_duel()
    observer.view(2, 0, 1, false, 0, 60, 1, 0)
    assert(observer.bridge.match_state().seat == 0 and not observer.bridge.pending_action())

    local reordered = connected_duel()
    c = reordered.client
    choose(reordered)
    assert(c:confirm_team_name())
    reordered.bridge.update(5.6, false)
    assert(c:confirm_team_name() and #reordered.ready == 2)
    reordered.view(2, 0, 1, false, reordered.ready[2][4])
    assert(c:select_team_name_word("prefix", 1))
    assert(c:confirm_team_name() and #reordered.ready == 3)
    reordered.view(2, 0, 1, false, reordered.ready[2][4])
    assert(c:view_model().team_name_busy)
    reordered.view(3, 0, 2, true, reordered.ready[1][4])
    assert(not c:view_model().team_name)
    reordered.view(4, 0, 2, true, reordered.ready[3][4])
    assert(not c:view_model().team_name, "the newer token may echo an older accepted READY")

    local resumed = connected_duel()
    c = resumed.client
    wanted = choose(resumed)
    assert(c:confirm_team_name() and #resumed.ready == 1)
    assert(c:disconnect_player() and c:reconnect_player())
    assert(not c:view_model().team_name)
    resumed.view(3, 1, 2, false)
    resumed.view(2, 0, 2, true, resumed.ready[1][4])
    assert(c:view_model().team_name == wanted and resumed.bridge.match_state().version == 3)

    local timed = connected_duel()
    c = timed.client
    choose(timed)
    timed.view(2, 0, 1, false, 0, 0)
    assert(c:team_name_picker() and #timed.ready == 0)
    timed.replay()
    timed.view(3, 1, 1, false)
    assert(not c:team_name_picker() and not c:view_model().team_name and #timed.ready == 0)
    assert(not c:confirm_team_name() and c:skip_battle())
    assert(c:view_model().settlement.round == 1)

    local unsolicited = connected_duel()
    c = unsolicited.client
    choose(unsolicited)
    unsolicited.view(2, 0, 2, true, 0)
    assert(not c:confirm_team_name() and not c:view_model().team_name and #unsolicited.ready == 0)
end

test_native_first_battle_button()
test_solo_room_naming()
test_authoritative_ready_receipts()
print("team naming tests passed (" .. _VERSION .. ")")
