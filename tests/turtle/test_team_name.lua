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

local function test_compound_button_scale()
    local common = require("turtle_ui_common")
    local function part(x, y)
        local node = Node.new()
        node:SetAnchoredPosition(x, y)
        function node:GetAnchoredPosition() return self.x, self.y end
        function node:SetLocalScale(sx, sy) self.sx, self.sy = sx, sy end
        return node
    end
    local hit, icon, label = part(80, 124), part(56, 120), part(96, 126)
    local map = {BtnHit = hit, BtnIcon = icon, BtnLabel = label}
    local parent = {GetChild = function(_, name) return map[name] end}
    local borrowed_plate = part(80, 134)
    common.set_overlay_button_plates("Btn", {borrowed_plate})
    local parts = common.get_button_parts(parent, "Btn", true)
    common.set_overlay_button_plates("Btn")
    local function close(a, b) return math.abs(a - b) < 0.0001 end
    for _, scale in ipairs({{1.025, 1.025}, {0.96, 0.94}, {1, 1}}) do
        local sx, sy = table.unpack(scale)
        common.scale_button_parts(parts, sx, sy)
        assert(icon.sx == sx and label.sx == sx and icon.sy == sy and label.sy == sy)
        assert(close(icon.x, 80 - 24 * sx) and close(icon.y, 124 - 4 * sy))
        assert(close(label.x, 80 + 16 * sx) and close(label.y, 124 + 2 * sy))
        assert(hit.x == 80 and hit.y == 124, "animated parts must never move the hit")
        assert(borrowed_plate.x == 80 and borrowed_plate.y == 134 and borrowed_plate.sx == sx,
            "borrowed plates stay aligned in their own coordinate system")
    end
end

test_compound_button_scale()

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
    assert(overlay("NamePreviewText").x < 0 and overlay("NameCommitHit").x > 0)

    assert(not overlay("NameCommitHit").active)
    assert(not overlay("ModalHeaderBg").visible and not overlay("GuideBody").visible)
    assert(not overlay("BtnCloseHit").active and not overlay("BtnConfirmHit").active)
    assert(not overlay("BtnCloseHit").listeners.click and not overlay("BtnConfirmHit").listeners.click)
    assert(semantic_text(overlay("NamePreviewText")) == "…的…")
    click("Overlays/NameCommitHit")
    click("ShopFront/BtnBattleHit")
    assert(client:team_name_picker() == picker and rendered_battles == 0)

    local audio_mode = client.settings.audio_mode
    click("Overlays/SettingsBody/ToggleExtraHit")
    assert(semantic_text(overlay("NamePreviewText")) == "…的" .. picker.suffixes[3].text)
    assert(not overlay("NameCommitHit").active)
    click("Overlays/SettingsBody/ToggleSoundHit")
    assert(client.settings.audio_mode == audio_mode)
    assert(semantic_text(overlay("NamePreviewText")) == picker.prefixes[1].text .. "的" .. picker.suffixes[3].text)
    click("Overlays/SettingsBody/ToggleFlashHit")

    local chosen = picker.prefixes[3].text .. "的" .. picker.suffixes[3].text
    assert(semantic_text(overlay("NamePreviewText")) == chosen and overlay("NameCommitHit").active)
    assert(client.session.run.battle_rng.state == rng_before)
    local commit = assert(overlay("NameCommitHit").listeners.click)
    commit()
    commit()
    assert(rendered_battles == 1 and client.screen == "battle")
    assert(client:battle_frame_view_model().team_name == chosen)

    click("BattleFront/BtnPauseHit")
    assert(client:battle_frame_view_model().paused)
    click("TopHud/BtnSettingsHit")
    assert(client.settings_open)
    click("Overlays/BtnCloseHit", {touchId = 42})
    assert(not client.settings_open, "settings retains its own close action")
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
    assert(client:team_name_picker() ~= picker and client:team_name_picker().preview == nil)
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
