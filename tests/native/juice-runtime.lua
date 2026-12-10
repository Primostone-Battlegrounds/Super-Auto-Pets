package.path = "src/?.lua;" .. package.path
local semantic_text = require("tests.support.semantic_ui_text")
package.preload["autopets.shop_input"] = function() return dofile("platform/shop-input.lua") end

local data = require("autopets.data")
local battle = require("autopets.battle")
local juice = require("autopets.juice")
local run = require("autopets.run")
local function near(actual, expected)
    assert(math.abs(actual - expected) < 1e-6, ("expected %.6f, got %.6f"):format(expected, actual))
end

local native_color = setmetatable({
    ToRGBA = function(value) return (value >> 16) & 255, (value >> 8) & 255, value & 255, (value >> 24) & 255 end,
}, {
    __call = function(_, r, g, b, a) return ((a or 255) << 24) | (r << 16) | (g << 8) | b end,
})

local function host(file, prefix, source, withTurtleOnline, seed, strict)
    local is_turtle = file == "platform/turtle_ui.lua"
    local ui, handlers, audio, requests = {}, {}, {}, {}
    local active, active_set, register_counts, ticking = nil, {}, {}, false
    local turtleApp
    local function active_voice_count()
        local n = 0
        for _, v in pairs(active_set) do if v then n = n + 1 end end
        return n
    end
    local function node(path)
        if strict then return strict:find(path) end
        if not ui[path] then
            ui[path] = {
                alive = true, x = 0, y = 27, w = 100, h = 100, sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0, active = true, children = {},
                imageColor = native_color(62, 99, 136, 255),
                FindChild = function(_, name) return node(path .. "/" .. name) end,
                GetChild = function(_, name) return node(path .. "/" .. name) end,
                GetChildren = function(self) return self.children end,
                SetActive = function(self, value) self.active = value end,
                SetVisible = function(self, value) self.visible = value end,
                GetAnchoredPosition = function(self) return self.x, self.y end,
                GetSizeDelta = function(self) return self.w, self.h end,
                SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
                SetSizeDelta = function(self, w, h) self.w, self.h = w, h end,
                SetLocalScale = function(self, sx, sy, sz) self.sx, self.sy, self.sz = sx, sy, sz end,
                SetLocalRotation = function(self, rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end,
                GetSiblingIndex = function(self) return self.sibling or 1 end,
                SetSiblingIndex = function(self, idx) self.sibling = idx end,
                SetAsLastSibling = function(self) self.sibling = 99 end,
                SetImage = function(self, _, id) self.imageId = id end,
                AddCursorEventListener = function(self, event, click) self[event] = click end,
                RemoveCursorEventListener = function(self, event, listener)
                    assert(self[event] == listener, "must remove the registered cursor listener")
                    self[event] = nil
                end,
                AddKeyEventListener = function() end,
                RemoveKeyEventListener = function() end,
            }
        end
        return ui[path]
    end
    local env = setmetatable({
        native_catalog = data, portrait_layers = 16, formal_room_ui = true,
        set_visual_plates = function() end, Color = native_color,
        loadAutoPetsModule = require,
        Enum = {CursorEventType = {CursorClick = "click", CursorDown = "down", CursorUp = "up", CursorBeginDrag = "begin",
            CursorDrag = "drag", CursorEndDrag = "finish", CursorEnter = "enter", CursorExit = "exit"}, KeyEventType = {},
            ImageSource = {StaticReference = 1}, ImageType = {Stretch = 1, Basic = 2}},
        standings = {bind = function() return function() end end},
        pets = data.pets, foods = data.foods,
        bind_online_badges = function() end,
        script = {
            object = strict and strict.roots[1] or {
                FindChild = function(_, path) return node(path) end, GetChild = function(_, path) return node(path) end,
            },
            EnableUpdate = function(_, value) ticking = value end, GetParam = function() return seed or 7 end,
            RegisterServerSignalHandler = function(_, key, callback)
                assert(not handlers[key], "duplicate signal handler registration: " .. key)
                handlers[key] = callback
                register_counts[key] = (register_counts[key] or 0) + 1
            end,
            UnregisterServerSignalHandler = function(_, key)
                assert(handlers[key], "unregistering absent signal handler: " .. key)
                handlers[key] = nil
            end,
        },
        game = {
            PlayAudio2D = function(id)
                if is_turtle then
                    assert(active_voice_count() < 2, "Turtle 2-voice pool must never exceed 2 concurrent voices")
                    audio[#audio + 1] = id
                    active_set[#audio] = true
                    active = #audio
                    return #audio
                end
                assert(not active, "PlayAudio2D must stop the previous instance first")
                audio[#audio + 1] = id
                active = #audio
                return active
            end,
            StopAudio = function(handle)
                if is_turtle then
                    assert(active_set[handle], "StopAudio must address a live instance")
                    active_set[handle] = nil
                    active = next(active_set)
                    return
                end
                assert(active == handle, "StopAudio must address the active instance")
                active = nil
            end,
            IsAudioAlive = is_turtle and function(handle) return active_set[handle] == true end or nil,
            ServerSignal = function(name)
                local values = {signal = name}
                return {
                    AddInt = function(_, v) values[#values + 1] = v end,
                    AddBool = function(_, v) values[#values + 1] = v end,
                    SendSignal = function() requests[#requests + 1] = values end,
                }
            end,
        },
        print = function() end,
    }, {__index = _G})
    if strict then
        for _, api in ipairs({"GetClientUIRoots", "FindClientUIRoot", "GetClientUIControl", "PrintClientUITree"}) do
            env.game[api] = function() strict:rejectCrossRoot(api) end
        end
        env.game.GetUICanvasSize = function() return strict:canvasSize() end
        env.print = function(message) strict.logs[#strict.logs + 1] = message end
        env.printerr = env.print
    end
    env.require = function(name)
        if name == "autopets.native_portrait" then return assert(loadfile("platform/native_portrait.lua", "t", env))() end
        if name == "autopets.shop_input" then return assert(loadfile("platform/shop-input.lua", "t", env))() end
        if name == "turtle_client_pkg" then
            local saved_path = package.path
            package.path = "platform/?.lua;src/?.lua;" .. saved_path
            local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
            _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
            local ok, pkg_or_err = pcall(function()
                local cs = require("turtle_client_state")
                local function wrap_client(raw)
                    local api = {raw = raw}
                    local mt = getmetatable(raw)
                    if type(mt) == "table" then
                        for k, fn in pairs(mt) do
                            if type(fn) == "function" then
                                api[k] = function(...) return fn(raw, ...) end
                            end
                        end
                    end
                    return api
                end
                return {
                    create_client = function(opts)
                        turtleApp = wrap_client(cs.new(opts))
                        return turtleApp
                    end,
                    achievements = require("turtle_achievements"),
                    ui_common = require("turtle_ui_common"),
                    ui_shop = require("turtle_ui_shop"),
                    ui_battle = require("turtle_ui_battle"),
                    ui_overlays = require("turtle_ui_overlays"),
                    solo_projection = strict and strict.projection,
                    ui_single_root = strict and assert(loadfile("platform/turtle_ui_single_root.lua", "t", env))(),
                    friend_duel = withTurtleOnline == true,
                    ui_online = withTurtleOnline and require("turtle_ui_online") or nil,
                    online_bridge = withTurtleOnline and require("turtle_online_bridge") or nil,
                }
            end)
            package.path = saved_path
            _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
            assert(ok, pkg_or_err)
            return pkg_or_err
        end
        return require(name)
    end
    local entry_path = file
    local get_app = function() return turtleApp end
    if strict and strict.chunks then
        local loaded = {}
        env.require = function(name)
            if loaded[name] ~= nil then return loaded[name] end
            local chunk = assert(strict.chunks[name], "missing native package readback " .. name)
            loaded[name] = assert(load(chunk, "@GIL/" .. name, "t", env))()
            return loaded[name]
        end
        env.loadAutoPetsModule = function(name) error("packaged runtime requested an external module " .. name, 0) end
        entry_path = "GIL/auto_pets_turtle_v3"
        get_app = function()
            -- Observe the controller created by the packaged entry without replacing any package functions.
            local index = 1
            while true do
                local name, value = debug.getupvalue(env.OnStart, index)
                if name == "app" then return value end
                assert(name, "could not observe the client created by the packaged entry")
                index = index + 1
            end
        end
    end
    local entry = source and assert(load(source, "@" .. entry_path, "t", env)) or assert(loadfile(file, "t", env))
    entry()
    return env, function(path) return node(prefix .. path) end, function(path)
        local hit, event = node(prefix .. path .. "/Hit"), {touchId = 1}
        if hit.down then hit.down(event) end
        hit.click(event)
    end,
        function(name, values) assert(handlers[name], "missing handler: " .. name)(name, values) end,
        audio, function() return is_turtle and next(active_set) or active end, requests, handlers, register_counts, function() return ticking end,
        get_app
end

if arg and arg[1] == "--strict-host" then
    local NativeHost = require("tests.support.turtle_native_host")
    local authored = assert(load(io.read("*a"), "@platform/turtle_layout.mjs", "t", {ipairs = ipairs, pairs = pairs}))()
    local contexts = {}
    local function new_context(seed, omit_view, omit_role)
        local omitted
        if omit_role then
            local path = assert(authored.role_paths[omit_view][omit_role], "unknown omitted role " .. omit_role)
            omitted = {[path] = true}
        end
        local context = NativeHost.new(authored.layout, authored.role_paths, omitted)
        context.projection = authored.solo_projection
        context.chunks = authored.chunks
        local env, _, _, _, _, _, requests, _, _, is_ticking, app_ref =
            host("platform/turtle_ui.lua", "", authored.chunks and authored.chunks.auto_pets_turtle_v3, false, seed, context)
        _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
        context.env, context.requests, context.isTicking = env, requests, is_ticking
        context.client = function() return assert(app_ref(), "client not started").raw end
        context:assertSingleRoot()
        contexts[#contexts + 1] = context
        return context
    end

    local function json(value)
        local kind = type(value)
        if kind == "string" then
            return '"' .. value:gsub('[%z\1-\31\\"]', function(character)
                return ("\\u%04x"):format(character:byte())
            end) .. '"'
        elseif kind == "table" then
            local items = {}
            if #value > 0 then
                for index, item in ipairs(value) do items[index] = json(item) end
                return "[" .. table.concat(items, ",") .. "]"
            end
            for key, item in pairs(value) do items[#items + 1] = json(key) .. ":" .. json(item) end
            table.sort(items)
            return "{" .. table.concat(items, ",") .. "}"
        end
        assert(kind == "boolean" or kind == "number", "invalid runtime evidence type " .. kind)
        return tostring(value)
    end

    local faults = require("tests.native.turtle-native-faults")
    local scenario = arg[2]
    if scenario == nil or scenario == "--asset-consistency" then
        package.path = "platform/?.lua;" .. package.path
        require("tests.native.turtle-asset-consistency")(new_context, scenario and json)
        if scenario then return end
    end
    if scenario == "--metrics" then
        print(_VERSION .. " strict Turtle metrics " .. json(faults.measure(new_context)))
        return
    end
    if scenario == "--first-battle-recovery" or scenario == "--fault" then
        local id = scenario == "--first-battle-recovery" and "FI-01" or assert(arg[3], "need FI id")
        local case = assert(faults[id:gsub("-", "")], "unknown fault scenario " .. id)
        print(_VERSION .. " " .. id .. " " .. json(case(new_context)))
        return
    end
    assert(scenario == nil or scenario == "--flows", "unknown strict host scenario")
    local flows = require("tests.native.turtle-native-flow")(new_context)
    if scenario == "--flows" then
        print(_VERSION .. " strict Turtle flows " .. json(flows))
        if authored.chunks then
            assert(#contexts == 2, "expected independent native entry boots for both modes")
            local startup
            local function startup_evidence(line) return line:match("^AUTO_PETS_BUILD sha=%w+ build=[%w-]+$") end
            for _, context in ipairs(contexts) do
                context:assertSingleRoot()
                local this_startup = 0
                for _, line in ipairs(context.logs) do
                    if startup_evidence(line) then
                        assert(not startup or startup == line, "native entry build identity drift across flows")
                        startup, this_startup = line, this_startup + 1
                    end
                end
                assert(this_startup == 1, "expected one packaged native build identity per mode")
            end
            print("SAP_RUNTIME_READBACK=" .. json({
                schema = 1, runtime = _VERSION, rootCount = 1, crossRootCalls = 0, auxiliaryMounts = 0,
                entry = "auto_pets_turtle_v3", buildStartup = startup, sourceHashes = authored.sourceHashes,
                flowModes = {"arena", "solo_room"}, flows = flows,
            }))
        end
        return
    end
    local observed = {}
    for index = 1, 14 do
        local id = ("FI-%02d"):format(index)
        observed[id] = faults[id:gsub("-", "")](new_context)
        print(_VERSION .. " " .. id .. " " .. json(observed[id]))
    end

    local context = new_context(7)
    context.env.OnStart()
    local physical = context:assertSingleRoot()
    local stage = assert(context:find("Stage"))
    local missing = stage:GetChild("__SAP_Missing_Control__")
    assert(missing == nil and stage:FindChild("LobbyFront/BtnDuelHit") == nil, "strict solo layout contract")
    local function count(node)
        local result = 1
        for _, child in ipairs(node:GetChildren()) do result = result + count(child) end
        return result
    end
    local layout = {
        source = "platform/turtle_layout.mjs", profile = "solo", mode = "single-authored-root",
        rootCount = physical.rootCount, group1Nodes = count(context.roots[1]), group2Nodes = 0,
        missingChild = type(missing), auxiliaryMounts = 0,
    }
    context.env.OnDestroy()
    context:assertSingleRoot()
    print("SAP_RUNTIME_EVIDENCE=" .. json({
        schema = 2, runtime = _VERSION, layout = layout, flows = flows, faults = observed,
        metrics = faults.measure(new_context),
    }))
    return
end

-- Opt-in regression: lua5.4 -E tests/native/juice-runtime.lua --solo-mode-switch
if arg and arg[1] == "--solo-mode-switch" then
    local env, node, _, _, _, _, requests, _, _, _, app_ref =
        host("platform/turtle_ui.lua", "Stage/", nil, false, 8)
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    env.printerr = error

    local touch = 0
    local function press(path)
        local hit = node(path .. "Hit")
        assert(hit.click and hit.visible ~= false and hit.active ~= false, path)
        touch = touch + 1
        local event = {touchId = touch}
        if hit.down then hit.down(event) end
        if hit.up then hit.up(event) end
        hit.click(event)
    end

    env.OnStart()
    local client = app_ref().raw
    local function view() return client:view_model() end
    local function check_friend_disabled()
        local lobby = view().lobby
        assert(lobby.friend_duel == false and #lobby.modes == 2)
        assert(node("LobbyFront/BtnDuelHit").click == nil)
        for _, request in ipairs(requests) do
            assert(request.signal == "AP_AudioBgm", "unexpected signal: " .. request.signal)
        end
    end
    check_friend_disabled()
    press("LobbyFront/BtnArena")
    local arena = client.session
    assert(arena.mode == "arena" and arena.authority == "local_arena")
    for slot, offer in ipairs({3, 1, 2}) do
        press("OfferFront/Offer" .. offer .. "/")
        press("TeamFront/Team" .. slot .. "/")
    end
    for _, pair in ipairs({{1, 2}, {2, 3}}) do
        press("TeamFront/Team" .. pair[1] .. "/")
        press("TeamFront/Team" .. pair[2] .. "/")
    end
    press("OfferFront/Food1/")
    press("ShopFront/BtnCtxAction")
    local shop = view().shop
    assert(shop.team_size == 3 and shop.gold == 1 and shop.foods[1].frozen)
    press("ShopFront/BtnBattle")
    press("Overlays/SettingsBody/ToggleSound")
    press("Overlays/SettingsBody/ToggleShake")
    press("Overlays/NameCommit")
    local battle = view()
    local score = assert(battle.battle.hud_snapshot)
    assert(battle.screen == "battle" and score.mode == "arena")
    assert(score.pre.player.wins == 0 and score.post.player.wins == 1)
    assert(battle.settlement == nil and battle.completed_battles == 0)

    press("TopHud/BtnLobby")
    press("Overlays/BtnConfirm")
    assert(view().screen == "lobby" and client.session == arena and view().can_continue)
    press("LobbyFront/BtnRoom")
    assert(view().confirm_abandon.target == "solo_room" and client.session == arena)
    press("Overlays/BtnClose")
    press("LobbyFront/BtnContinue")
    local resumed = view()
    assert(resumed.screen == "battle" and client.session == arena)
    assert(resumed.battle.hud_snapshot == score and resumed.shop.foods[1].frozen)

    press("TopHud/BtnLobby")
    press("Overlays/BtnConfirm")
    press("LobbyFront/BtnRoom")
    assert(view().confirm_abandon.target == "solo_room")
    local confirm_hit = node("Overlays/BtnConfirmHit")
    local old_confirm = assert(confirm_hit.click)
    touch = touch + 1
    local held = {touchId = touch}
    assert(confirm_hit.down)(held)
    press("Overlays/BtnConfirm")
    local room = client.session
    assert(room ~= arena and room.mode == "solo_room" and room.authority == "local_solo_room")

    local function check_fresh_room()
        local current = view()
        assert(client.session == room and current.screen == "shop" and node("ShopFront").visible)
        assert(current.shop.team_size == 0 and current.shop.gold == 10 and current.shop.selection == nil)
        for _, offers in ipairs({current.shop.pets, current.shop.foods}) do
            for _, offer in pairs(offers) do assert(not offer.frozen) end
        end
        assert(current.hud.mode == "solo_room" and current.hud.capacity == 8)
        assert(current.hud.round == 1 and current.hud.wins == 0 and current.hud.lives == 5)
        assert(not current.battle.active and current.battle.hud_snapshot == nil)
        assert(current.settlement == nil and current.completed_battles == 0)
    end
    check_fresh_room()
    press("OfferFront/Offer1/")
    press("TeamFront/Team1/")
    press("OfferFront/Food1/")
    press("ShopFront/BtnCtxAction")
    local room_shop = view().shop
    local room_pet = assert(room_shop.team[1])
    assert(room_shop.team_size == 1 and room_shop.gold == 7 and room_shop.foods[1].frozen)

    local function check_room_data(current)
        assert(client.session == room and current.mode == "solo_room")
        assert(current.shop.team_size == 1 and current.shop.gold == room_shop.gold)
        local pet = assert(current.shop.team[1])
        assert(pet.uid == room_pet.uid and pet.id == room_pet.id)
        assert(pet.attack == room_pet.attack and pet.health == room_pet.health)
        local food = current.shop.foods[1]
        assert(food.id == room_shop.foods[1].id and food.frozen)
        assert(current.hud.round == 1 and current.hud.wins == 0 and current.hud.lives == 5)
        assert(not current.battle.active and current.battle.hud_snapshot == nil and current.settlement == nil)
    end
    local function check_new_confirmation()
        local current = view()
        assert(current.screen == "shop" and current.active_overlay == "confirm_lobby")
        assert(confirm_hit.visible and confirm_hit.active)
        check_room_data(current)
    end

    press("TopHud/BtnLobby")
    local new_confirm = assert(confirm_hit.click)
    assert(new_confirm ~= old_confirm)
    check_new_confirmation()

    if confirm_hit.up then confirm_hit.up(held) end
    old_confirm(held)
    assert(confirm_hit.click == new_confirm, "queued Arena click consumed the Solo Room confirmation")
    check_new_confirmation()
    new_confirm(held)
    assert(confirm_hit.click == new_confirm, "touch pressed in Arena confirmed the Solo Room dialog")
    check_new_confirmation()

    press("Overlays/BtnConfirm")
    local lobby = view()
    assert(lobby.screen == "lobby" and lobby.active_overlay == nil and lobby.can_continue)
    check_room_data(lobby)
    press("LobbyFront/BtnContinue")
    local continued = view()
    assert(continued.screen == "shop" and continued.active_overlay == nil)
    check_room_data(continued)
    check_friend_disabled()
    env.OnDestroy()
    print("TASK28_SOLO_SWITCH_OK " .. _VERSION .. " arena staged=0->1 solo_room wins=0 fresh_gold=10 stale_confirm=ignored current_confirm=completed friend_duel=false")
    return
end

-- Manual regression: lua5.4 -E tests/native/juice-runtime.lua arena-ten-wins
if ... == "arena-ten-wins" then
    -- P = pet offer, T = team slot, F = food offer. Two slots are clicked in order.
    local rounds = {
        {"P3 T1 P1 T2 P2 T3 T1 T2 T2 T3", "win", 1, 5},
        {"P2 T4 P1 T5 T2 T5 P3 T5 T1 T4 T2 T3 T3 T4", "win", 2, 5},
        {"P3 T1 F2 T1 F1 T1", "loss", 2, 4},
        {"P1 T2 P3 T3 F1 T2", "loss", 2, 3},
        {"T5 Sell P2 T5 F1 T1 Reroll P1 T5 T2 T5 T4 T5", "loss", 2, 2},
        {"P4 T2 P2 T1 F1 T2", "win", 3, 2},
        {"F2 T3 Reroll T5 Sell P2 T5 F2 T1 T1 T2 T3 T5", "loss", 3, 1},
        {"F1 T3 Reroll F1 T1", "win", 4, 1},
        {"T4 Sell P5 T5 F2 F2 F1 T1 T3 T5 T4 T5", "win", 5, 1},
        {"F2 T1 Reroll F2 T1 T2 T3", "win", 6, 1},
        {"T5 Sell P4 T5 P5 T4 F1 T1 T2 T5 T3 T4 T4 T5", "win", 7, 1},
        {"T4 Sell P5 T5 Reroll P3 T4 F1 T1 T3 T5", "win", 8, 1},
        {"P3 T5 F2 T2 Reroll P3 T1 T4 T5", "win", 9, 1},
        {"F2 T3 Reroll Reroll F1 T1", "win", 10, 1},
    }
    local env, node, _, _, _, _, _, _, _, _, app_ref = host("platform/turtle_ui.lua", "", nil, false, 8)
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    env.printerr = error

    local touch = 0
    local function press(path)
        local hit = node("Stage/" .. path .. "Hit")
        assert(hit.click and hit.visible ~= false and hit.active ~= false, path)
        touch = touch + 1
        local event = {touchId = touch}
        if hit.down then hit.down(event) end
        if hit.up then hit.up(event) end
        hit.click(event)
    end

    env.OnStart()
    press("LobbyFront/BtnArena")
    local client = app_ref().raw
    local session = client.session
    local run = session.run
    assert(session.seed == 8 and session.mode == "arena" and session.authority == "local_arena")
    assert(run.wins == 0 and run.lives == 5)

    local slots = {P = "OfferFront/Offer", T = "TeamFront/Team", F = "OfferFront/Food"}
    for round, step in ipairs(rounds) do
        local clicks, outcome, wins, lives = table.unpack(step)
        assert(client.screen == "shop" and run.shop.round == round)
        for token in clicks:gmatch("%S+") do
            local kind, index = token:match("^([PTF])(%d)$")
            press(kind and (slots[kind] .. index .. "/") or ("ShopFront/Btn" .. token))
        end
        press("ShopFront/BtnBattle")
        if round == 1 then
            press("Overlays/SettingsBody/ToggleSound")
            press("Overlays/SettingsBody/ToggleShake")
            press("Overlays/NameCommit")
        end
        assert(client.screen == "battle" and run.battle.status == "resolved")
        assert(run.battle.outcome == outcome, "unexpected battle outcome at round " .. round)
        press("BattleFront/BtnSkip")
        assert(client.screen == "settlement" and client.completed_battles == round)
        assert(run.wins == wins and run.lives == lives, "unexpected score at round " .. round)
        assert(node("Stage/WinVal").text == wins .. "/10")
        if round < #rounds then press("SettlementFront/BtnNextRound") end
    end

    local function assert_champion()
        local settlement = client.last_settlement
        assert(client.screen == "settlement" and node("Stage/SettlementFront").visible)
        assert(run.phase == "ended" and run.final == "win" and run.wins == 10 and run.lives == 1)
        assert(settlement.ended and settlement.victory and not settlement.can_next_round)
        assert(client.completed_battles == #rounds and client.last_completed_run.rounds == #rounds)
        assert(semantic_text(node("Stage/SettlementFront/ResultTitle")) == "十胜夺冠！")
        assert(node("Stage/WinVal").text == "10/10")
        assert(semantic_text(node("Stage/SettlementFront/BtnNextRoundLabel")) == "再来一局")
    end
    assert_champion()
    local ok, reason = run:settle()
    assert(not ok and reason == "wrong_phase")
    ok, reason = client:next_round()
    assert(not ok and reason == "match_ended")
    press("SettlementFront/BtnReplay")
    assert(client.screen == "battle" and client.is_replaying_battle)
    press("BattleFront/BtnSkip")
    assert_champion()

    press("SettlementFront/BtnNextRound")
    local restarted = client.session.run
    assert(client.screen == "shop" and restarted ~= run and restarted.shop.round == 1)
    assert(restarted.wins == 0 and restarted.lives == 5)
    print("Turtle Arena Lua Host: seed 8 reached 10/10 in round 14, replay stable, restart OK")
    return
end

-- Opt-in TASK-49 replay. Run from the repository root:
-- lua5.4 -E tests/native/juice-runtime.lua --solo-room-winner
if arg and arg[1] == "--solo-room-winner" then
    -- Seed 1074 is run 2 in test_solo_room_perf.lua. One row per shop round.
    local turns = {
        {{"buy_pet", 3, 1}, {"buy_pet", 1, 2}, {"buy_pet", 2, 3}},
        {{"buy_pet", 2, 4}, {"buy_pet", 1, 5}, {"feed_food", 1, 1}, {"move_pet", 4, 3}, {"move_pet", 5, 4}},
        {{"combine_pet", 2, 5}, {"feed_food", 2, 5}, {"feed_food", 1, 5},
         {"move_pet", 5, 1}, {"move_pet", 5, 2}, {"move_pet", 5, 3}, {"move_pet", 5, 4}},
        {{"sell_pet", 5}, {"buy_pet", 1, 5}, {"combine_pet", 2, 4},
         {"feed_food", 1, 1}, {"move_pet", 4, 2}, {"move_pet", 5, 3}},
        {{"combine_pet", 4, 1}, {"combine_pet", 3, 3}, {"sell_pet", 5},
         {"buy_pet", 1, 5, true}, {"move_pet", 3, 2}, {"move_pet", 5, 4}},
        {{"feed_food", 1, 2}, {"feed_food", 2, 3}, {"reroll"}, {"feed_food", 1, 4}},
        {{"combine_pet", 2, 5}, {"sell_pet", 3}, {"buy_pet", 4, 5},
         {"feed_food", 2, 5}, {"move_pet", 5, 1}, {"move_pet", 5, 2}, {"move_pet", 5, 3}, {"move_pet", 5, 4}},
        {{"feed_food", 1, 2}, {"reroll"}, {"feed_food", 1, 2}, {"feed_food", 2, 2}},
        {{"combine_pet", 3, 3}, {"sell_pet", 5}, {"buy_pet", 1, 5, true},
         {"reroll"}, {"feed_food", 1, 2}, {"move_pet", 5, 3}, {"move_pet", 5, 4}},
        {{"combine_pet", 3, 4}, {"feed_food", 2, 3}, {"reroll"}, {"combine_pet", 3, 5}},
        {{"reroll"}, {"sell_pet", 5}, {"buy_pet", 5, 5},
         {"sell_pet", 1}, {"buy_pet", 3, 5}, {"feed_food", 2, 4}, {"move_pet", 4, 1}, {"move_pet", 4, 2}, {"move_pet", 5, 3}},
        {{"feed_food", 2, 3}, {"reroll"}, {"reroll"}, {"combine_pet", 2, 5}, {"move_pet", 3, 2}, {"move_pet", 5, 4}},
        {{"reroll"}, {"combine_pet", 3, 5}, {"feed_food", 2, 3}},
        {{"combine_pet", 4, 2}, {"feed_food", 2, 3}, {"reroll"}, {"combine_pet", 4, 4}, {"move_pet", 3, 2}},
        {{"reroll"}, {"combine_pet", 4, 1}, {"feed_food", 1}, {"move_pet", 3, 2}, {"move_pet", 5, 4}},
        {{"feed_food", 1}, {"reroll"}, {"combine_pet", 4, 1}, {"feed_food", 1}, {"move_pet", 5, 3}, {"move_pet", 5, 4}},
        {{"combine_pet", 4, 1}, {"feed_food", 1}, {"reroll"}, {"feed_food", 2, 1}},
        {{"feed_food", 2}, {"reroll"}, {"combine_pet", 3, 4}, {"feed_food", 1}, {"move_pet", 4, 2}, {"move_pet", 4, 3}},
    }

    local function living_seats(snapshot)
        local count = 0
        for _, seat in ipairs(snapshot.seats) do
            if seat.lives > 0 then count = count + 1 end
        end
        return count
    end

    local env, node, _, _, _, _, signals, _, _, _, app_ref = host("platform/turtle_ui.lua", "")
    local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    env.printerr = function(message) error(message) end

    local touch = 0
    local function press(path)
        touch = touch + 1
        local hit = assert(node("Stage/" .. path .. "Hit").click, "missing " .. path)
        hit({touchId = touch})
    end

    local function check_champion_unlocks(checkpoint, expected)
        local count = 0
        for _, signal in ipairs(signals) do
            if signal.signal == "AP_AchievementUnlock" and signal[1] == 5 then
                count = count + 1
            end
        end
        print(("TASK49_CHAMPION_UNLOCKS checkpoint=%s count=%d expected=%d"):format(checkpoint, count, expected))
        assert(count == expected, ("%s: expected %d champion unlocks, got %d"):format(checkpoint, expected, count))
    end

    env.OnStart()
    local client = app_ref().raw
    assert(client:start_mode("solo_room", {seed = 1074}))
    assert(client:close_mode_intro())
    local session = client.session
    local function snapshot()
        return assert(session.room:snapshot(session.player_id))
    end
    local initial = snapshot()
    assert(initial.capacity == 8 and initial.human_count == 1 and initial.bot_count == 7)
    assert(initial.lives == 5 and living_seats(initial) == 8)

    for round, actions in ipairs(turns) do
        assert(client.screen == "shop" and snapshot().round == round)
        for step, action in ipairs(actions) do
            local method = action[1]
            local ok, reason = client[method](client, table.unpack(action, 2))
            assert(ok, ("round %d action %d (%s): %s"):format(round, step, method, tostring(reason)))
        end

        env.OnUpdate(0.016)
        local completed = client.completed_battles
        press("ShopFront/BtnBattle")
        if round == 1 then
            assert(client:team_name_picker())
            press("Overlays/SettingsBody/ToggleSound")
            press("Overlays/SettingsBody/ToggleShake")
            press("Overlays/NameCommit")
        end
        local played = client.screen == "battle"
        if played then press("BattleFront/BtnSkip") end
        assert(client.screen == "settlement")
        assert(client.completed_battles == completed + (played and 1 or 0))

        local settlement = assert(client:view_model().settlement)
        local settled = snapshot()
        assert(settlement.round == round and settlement.mode == "solo_room")
        if round == 17 then
            assert(settlement.wins == 10 and settlement.can_next_round)
            assert(settled.phase == "settlement" and living_seats(settled) == 2)
            check_champion_unlocks("round17_before_continue", 0)
        end
        if round < #turns then
            assert(not settlement.ended and not settlement.room_ended and not client.last_completed_run)
            press("SettlementFront/BtnNextRound")
        else
            assert(played and client.completed_battles == 15 and settlement.wins == 11 and settlement.lives == 2)
            assert(settled.phase == "ended" and settled.reason == "last_player" and living_seats(settled) == 1)
            assert(settlement.ended and settlement.room_ended and settlement.victory and settlement.place == 1)
            assert(settled.winner == initial.seat and settlement.winner_seat == initial.seat)
            assert(#settlement.standings == 8 and semantic_text(node("Stage/SettlementFront/ResultTitle")) == "八人锦标赛夺冠！")
            check_champion_unlocks("round18_before_lobby", 1)
        end
    end

    local run = assert(client.last_completed_run)
    assert(run.mode == "solo_room" and run.outcome_code == 1 and run.placement == 1 and run.rounds == 18)
    press("SettlementFront/BtnToLobby")
    assert(client.confirm_lobby_open and client.screen == "settlement")
    press("Overlays/BtnConfirm")
    env.OnUpdate(0.016)
    assert(client.screen == "lobby" and not client:can_continue() and not client.confirm_lobby_open)
    assert(client.last_completed_run == run and client.completed_battles == 15)
    check_champion_unlocks("returned_to_lobby", 1)
    for _, signal in ipairs(signals) do
        assert(signal.signal ~= "AP_StageExit")
    end
    env.OnDestroy()
    _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
    print("TASK49_SOLO_ROOM_WINNER_OK seed=1074 round=18 battles=15 champion_unlocks=1 lobby=true")
    return
end

local function practice()
    local env, node, click, _, audio, active = host("platform/m1_ui.lua", "")
    env.OnStart()
    click("Menu/Continue")
    click("Shop/Pet1")
    click("Shop/Buy")
    assert(audio[1] == juice.SOUND_HOOKS.buy.staticId)
    click("Primary")
    local session = run.new(7, "standard", data)
    assert(session:shop_action("buy", 1))
    assert(session:submit())
    return env, node, click, audio, active, juice.compile(session:snapshot().battle.events)
end

local function formation(id, uid, attack, health)
    local code
    for index, pet in ipairs(data.pets) do if pet.id == id then code = index end end
    return {id = id, uid = uid, attack = attack, health = health, level = 1}, {1, assert(code), uid, attack, health, 1, 0}
end

local function room(left_id, right_id, seat, with_badges)
    local env, node, click, receive, audio, active = host("platform/m3_room_ui.lua", "Match/")
    local picture = {}
    for _, name in ipairs({"Own", "Enemy"}) do
        for slot = 1, 5 do
            local label = node("Replay/" .. name .. slot)
            label.x, label.y = (name == "Own" and -1 or 1) * (50 + 100 * (slot - 1)), -35
            local image = node("Replay/Picture" .. name .. slot)
            image.name, image.x, image.y = "Portrait", label.x, label.y + 74
            table.insert(node("Replay").children, image)
            picture[name .. slot] = image
        end
    end
    if with_badges then
        local path = "platform/multiplayer-standings.mjs"
        local file = assert(io.open(path))
        local source = assert(file:read("*a"):match("export const onlineBadgeSource = `(.-)`;"))
        file:close()
        env.bind_online_badges = assert(load(source .. "\nreturn bind_online_badges", "@" .. path, "t", env))()
    end
    env.OnStart(nil, {view = function() end, replay = function() end},
        with_badges and env.script.object:GetChild("BadgePool"))
    receive("AP_RoomView", {1, 3, 1, seat, 1, 2, 0, true, {5,5,5,5,5,5,5,5}, {0,0,0,0,0,0,0,0},
        {2,1,4,3,6,5,8,7}, {0,0,0,0,0,0,0,0}, {}, 0, 0})
    local left, first = formation(left_id, 11, 4, 14)
    local right, second = formation(right_id, 22, 1, 5)
    local result = battle.resolve({left}, {right}, 7, data)
    receive("AP_RoomReplay", {1, 1, 2, ({win = 1, loss = 2, draw = 3})[result.outcome], 7, first, second})
    return env, node, click, picture, audio, active, juice.compile(result.events), receive
end

local function check_motion(update, plan, side, picture, origin, speed)
    local attack
    for _, beat in ipairs(plan.beats) do
        if beat.commit[1].event.type == "attack" then attack = beat; break end
    end
    local actor = assert(attack).commit[1].board[side][1]
    local origin_y = picture.y
    local t = 0
    for _, offset in ipairs({40, 140, 240, 319}) do
        local at = attack.startMs + offset
        update((at - t) / (1000 * speed))
        local frame = juice.sample(plan, at)
        local pose = frame.poses[actor.uid]
        near(picture.x - origin, (side == "player" and 1 or -1) * (pose.dx + frame.shake.x))
        near(picture.y - origin_y, pose.dy + frame.shake.y)
        t = at
    end
end

local failed = false
local function await_battle_controls(env, app)
    for _ = 1, 100 do
        local battle = app.view_model().battle
        if battle and not battle.intro_alpha then return end
        env.OnUpdate(0.05)
    end
    error("battle controls did not appear after the opening")
end

local function test(name, check)
    local ok, problem = pcall(check)
    if not ok then failed = true; io.stderr:write(name, ": ", problem, "\n") end
end

test("practice keeps a single clock at all three speeds", function()
    for speed = 1, 3 do
        local env, node, click, _, _, plan = practice()
        for _ = 2, speed do click("Battle/Fast") end
        assert(node("Battle/Fast/Title").text == ("速度：%d 倍"):format(speed))
        check_motion(env.OnUpdate, plan, "player", node("Team1/Portrait"), 0, speed)
        for _ = speed, 3 do click("Battle/Fast") end
        assert(node("Battle/Fast/Title").text == "速度：1 倍")
        env.OnDestroy()
    end
end)

test("practice stops audio on pause, disable and destroy", function()
    local env, _, click, audio, active = practice()
    for _ = 1, 120 do
        env.OnUpdate(0.02)
        if active() then break end
    end
    assert(active() and #audio > 1, "expected replay audio after the shop sound")
    click("Battle/Auto")
    assert(not active())
    click("Battle/Auto")
    for _ = 1, 120 do
        env.OnUpdate(0.02)
        if active() then break end
    end
    assert(active(), "expected audio after resuming")
    env.OnDisable()
    assert(not active())
    local count = #audio
    env.OnUpdate(10)
    assert(#audio == count)
    env.OnDestroy()
    assert(not active())
end)

test("room mirrors the second seat and samples the same poses at 3x", function()
    local env, node, click, picture, audio, _, plan = room("alder_marmot", "alder_marmot", 2)
    click("Replay/Speed")
    click("Replay/Speed")
    assert(node("Replay/Speed/Text").text == "倍速 · 3x")
    check_motion(env.OnUpdate, plan, "enemy", picture.Own1, -50, 3)
    click("Replay/Speed")
    assert(node("Replay/Speed/Text").text == "倍速 · 1x")
    env.OnUpdate(10)
    assert(audio[#audio] == juice.SOUND_HOOKS.defeat.staticId, "a left-side win is defeat for the right seat")
    env.OnDestroy()
end)

test("room shows both reciprocal damage popups at 481 ms", function()
    local env, node, click, _, _, _, plan = room("alder_marmot", "alder_marmot", 1, true)
    local pool = env.script.object:GetChild("BadgePool")
    local primary, target = pool:GetChild("Price1"), pool:GetChild("Price3")
    local sampled = juice.sample(plan, 481)
    assert(#sampled.popups == 2, "expected both reciprocal popups in the sampled frame")
    env.OnUpdate(0.481)
    for _, cue in ipairs({primary, target}) do
        assert(cue.active and cue.visible, "both damage badges must be visible")
    end
    assert(primary.text == "−4" or primary.text == "-4", "enemy badge must show 4 damage")
    assert(target.text == "−1" or target.text == "-1", "player badge must show 1 damage")
    near(primary.x, node("Replay/Enemy1").x)
    near(target.x, node("Replay/Own1").x)
    env.OnUpdate(0.298) -- 779 ms, just before the popups expire.
    assert(primary.visible and target.visible and (target.text == "-1" or target.text == "−1"))
    assert(juice.sample(plan, 779).cursorSeq == juice.sample(plan, 781).cursorSeq)
    env.OnUpdate(0.002)
    assert(not primary.visible and (not target.visible or target.text == "目标"),
        "expired damage must clear between event commits")
    env.OnUpdate(0.020)
    assert(primary.visible and target.visible, "expected the next impact's damage badges")
    click("Replay/Follow")
    assert(not primary.visible and not target.visible, "skipping playback must clear the damage badges")
    env.OnDestroy()
end)

test("room preempts a skill with a guard and a guard with victory", function()
    local env, _, click, _, audio, active, plan = room("reed_turtle", "alder_marmot", 1)
    local guard, result
    for _, cue in ipairs(plan.sounds) do
        if not guard and cue.soundKey == "guard" then guard = cue end
        if cue.soundKey == "victory" then result = cue end
    end
    assert(guard and result, "battle fixture must include shield absorption and victory")
    env.OnUpdate((guard.atMs - 1) / 1000)
    assert(active() and audio[#audio] == juice.SOUND_HOOKS.skill.staticId, "expected the opening skill transient")
    env.OnUpdate(0.002)
    assert(active() and audio[#audio] == juice.SOUND_HOOKS.guard.staticId, "guard must win the update's arbitration")
    env.OnUpdate((result.atMs - guard.atMs) / 1000)
    assert(active() and audio[#audio] == juice.SOUND_HOOKS.victory.staticId, "victory must replace the guard instance")
    click("Replay/Previous")
    assert(not active(), "manual steps must clear audio")
    click("Replay/Auto")
    env.OnUpdate(10)
    assert(#audio == 3, "victory must be heard once per battle")
    env.OnDestroy()

    env, _, _, _, audio, active, plan = room("ember_swift", "alder_marmot", 1)
    local t = 0
    for _, cue in ipairs(plan.sounds) do
        if cue.soundKey == "hurt" then
            t = cue.atMs + 1
            env.OnUpdate(t / 1000)
            break
        end
    end
    assert(t > 0 and audio[#audio] == juice.SOUND_HOOKS.hurt.staticId and active(), "standalone damage must play hurt")
    for _, cue in ipairs(plan.sounds) do
        if cue.soundKey == "impact" then env.OnUpdate((cue.atMs + 1 - t) / 1000); break end
    end
    assert(#audio == 2 and audio[#audio] == juice.SOUND_HOOKS.impact.staticId and active(), "impact must supply the paired hurt transient once")
    env.OnDestroy()
    assert(not active(), "room teardown must stop replay audio")
end)

test("room gates distinct confirmed shop requests by occupancy and per-key gap", function()
    local env, _, click, receive, audio, active, requests = host("platform/m3_room_ui.lua", "Match/")
    env.OnStart()
    local stock = {1, 1, 10, 0, 0, 2, 1, 2, 3, 1, 2}
    for i = #stock + 1, 41 do stock[i] = 0 end
    local function view(revision, ack)
        receive("AP_RoomView", {revision, 2, 1, 1, revision, 2, 0, false, {5,5,5,5,5,5,5,5},
            {0,0,0,0,0,0,0,0}, {2,1,4,3,6,5,8,7}, {0,0,0,0,0,0,0,0}, stock, ack, 10})
    end
    view(1, 0)
    click("Shop/Reroll")
    assert(requests[#requests][1] == 10 and not active(), "requests are silent before confirmation")
    local first_ack = requests[#requests][7]
    view(2, first_ack)
    assert(audio[1] == juice.SOUND_HOOKS.reroll.staticId and active(), "confirmed reroll must play its native hook")
    view(2, first_ack)
    assert(#audio == 1)
    click("Shop/Reroll")
    assert(requests[#requests][7] ~= first_ack, "expected a distinct reroll request")
    view(3, requests[#requests][7])
    assert(#audio == 1, "two rerolls confirmed in the same update must share the minimum gap")
    click("Shop/Freeze1")
    assert(requests[#requests][1] == 17, "expected a distinct equal-priority hook")
    view(4, requests[#requests][7])
    assert(#audio == 1, "an equal-priority hook must respect the active occupancy")
    env.OnUpdate(0.129)
    click("Shop/Reroll")
    view(5, requests[#requests][7])
    assert(#audio == 1, "reroll remains gated after occupancy ends and before 130 ms")
    env.OnUpdate(0.001)
    click("Shop/Reroll")
    view(6, requests[#requests][7])
    assert(#audio == 2 and audio[2] == juice.SOUND_HOOKS.reroll.staticId and active(), "reroll may play again at 130 ms")
    env.OnDisable()
    assert(not active(), "room OnDisable must stop audio")
    env.OnDestroy()
end)

test("practice advances and gates confirmed shop audio outside battle", function()
    local env, _, click, _, audio, active, _, _, _, ticking = host("platform/m1_ui.lua", "")
    env.OnStart()
    click("Menu/Continue")
    assert(ticking(), "standalone shop needs updates for its audio clock")
    click("Shop/Reroll")
    click("Shop/Reroll")
    assert(#audio == 1 and audio[1] == juice.SOUND_HOOKS.reroll.staticId and active())
    env.OnUpdate(0.130)
    click("Shop/Reroll")
    assert(#audio == 2 and audio[2] == juice.SOUND_HOOKS.reroll.staticId)
    env.OnDisable()
    assert(not active() and not ticking())
    env.OnDestroy()
end)

local function first_cue(plan, kind, side)
    for _, beat in ipairs(plan.beats) do
        for _, cue in ipairs(beat.cues) do
            if cue.kind == kind and cue.side == side and (kind ~= "damage" or cue.value > 0) then return cue end
        end
    end
    error("fixture is missing " .. kind .. " for " .. side)
end

local function assert_tint(layer, original, flash, opacity)
    local r, g, b, a = native_color.ToRGBA(original)
    assert(layer.imageColor == native_color(
        math.floor(r + (255 - r) * flash + 0.5),
        math.floor(g + (255 - g) * flash + 0.5),
        math.floor(b + (255 - b) * flash + 0.5),
        math.floor(a * opacity + 0.5)), "portrait tint must match the sampled flash and opacity")
end

test("practice brightens the hit portrait and returns its original tint", function()
    local env, node, _, _, _, plan = practice()
    local cue = first_cue(plan, "damage", "player")
    local layer = node("Team1/Portrait/Layer1")
    local original = layer.imageColor
    local t = cue.atMs + 45
    local pose = assert(juice.sample(plan, t).poses[cue.uid])
    assert(pose.flashAlpha > 0 and pose.flashAlpha < 1)
    env.OnUpdate(t / 1000)
    assert_tint(layer, original, pose.flashAlpha, 1)
    env.OnUpdate(0.055)
    assert(layer.imageColor == original, "flash must restore the original practice tint")
    env.OnDestroy()
end)

test("room applies flash and summon fade and restores both base colors", function()
    local env, _, _, pictures, _, _, plan = room("alder_marmot", "cottontail_rabbit", 1)
    local own, enemy = pictures.Own1:GetChild("Layer1"), pictures.Enemy1:GetChild("Layer1")
    local own_color = native_color(40, 80, 120, 193)
    local enemy_color = native_color(90, 120, 150, 255)
    own.imageColor, enemy.imageColor = own_color, enemy_color

    local damage = first_cue(plan, "damage", "player")
    local flash_t = damage.atMs + 45
    local hit = assert(juice.sample(plan, flash_t).poses[damage.uid])
    assert(hit.flashAlpha > 0 and hit.flashAlpha < 1)
    env.OnUpdate(flash_t / 1000)
    assert_tint(own, own_color, hit.flashAlpha, 1)
    env.OnUpdate(0.055)
    assert(own.imageColor == own_color, "room flash must restore RGB and original alpha")

    local summon = first_cue(plan, "summon", "enemy")
    local fade_t = summon.atMs + 40
    local fading = assert(juice.sample(plan, fade_t).poses[summon.uid])
    assert(fading.alpha < 1)
    env.OnUpdate((fade_t - flash_t - 55) / 1000)
    assert_tint(enemy, enemy_color, 0, fading.alpha)
    local _, _, _, faded_alpha = native_color.ToRGBA(enemy.imageColor)
    assert(faded_alpha < 255, "room summon must fade in")
    env.OnUpdate(0.090)
    assert(enemy.imageColor == enemy_color, "alpha must return to 255 while the summon settles")
    env.OnDestroy()
end)

test("practice consumes juice scaleX/scaleY and stage shake without moving HUD", function()
    local env, node, _, _, _, plan = practice()
    local attack
    for _, beat in ipairs(plan.beats) do
        if beat.commit[1].event.type == "attack" then attack = beat; break end
    end
    local actor = assert(attack).commit[1].board.player[1]
    local picture = node("Team1/Portrait")
    local layer1 = node("Team1/Portrait/Layer1")
    local field = node("Field")
    local primary = node("Primary")
    local auto_btn = node("Battle/Auto")
    local base_w, base_h = picture.w, picture.h
    local base_lw, base_lh = layer1.w, layer1.h
    local field_x, field_y = field.x, field.y
    local primary_x, primary_y = primary.x, primary.y
    local auto_x, auto_y = auto_btn.x, auto_btn.y

    local lunge_t = attack.startMs + 140
    env.OnUpdate(lunge_t / 1000)
    local lunge_pose = juice.sample(plan, lunge_t).poses[actor.uid]
    assert(lunge_pose.scaleX ~= 1 and lunge_pose.scaleY ~= 1, "expected non-unit scale during lunge")
    near(picture.w, base_w * lunge_pose.scaleX)
    near(picture.h, base_h * lunge_pose.scaleY)
    near(layer1.w, base_lw * lunge_pose.scaleX)
    near(layer1.h, base_lh * lunge_pose.scaleY)

    local impact_t = attack.startMs + 196
    env.OnUpdate((impact_t - lunge_t) / 1000)
    local impact_frame = juice.sample(plan, impact_t)
    assert(impact_frame.shake.x ~= 0 or impact_frame.shake.y ~= 0, "expected nonzero stage shake at impact")
    near(field.x - field_x, impact_frame.shake.x)
    near(field.y - field_y, impact_frame.shake.y)
    near(primary.x, primary_x)
    near(primary.y, primary_y)
    near(auto_btn.x, auto_x)
    near(auto_btn.y, auto_y)

    env.OnUpdate(10)
    near(field.x, field_x)
    near(field.y, field_y)
    near(picture.w, base_w)
    near(picture.h, base_h)
    near(layer1.w, base_lw)
    near(layer1.h, base_lh)
    env.OnDestroy()
end)

test("room consumes juice scaleX/scaleY and stage shake without moving buttons", function()
    local env, node, _, picture, _, _, plan = room("alder_marmot", "alder_marmot", 1)
    local attack
    for _, beat in ipairs(plan.beats) do
        if beat.commit[1].event.type == "attack" then attack = beat; break end
    end
    local actor = assert(attack).commit[1].board.player[1]
    local own = picture.Own1
    local layer1 = own:GetChild("Layer1")
    layer1.x, layer1.y, layer1.w, layer1.h = 6, -4, 30, 20
    local stage = node("Replay/Stage")
    local auto_btn = node("Replay/Auto")
    local status = node("Status")
    local base_w, base_h = own.w, own.h
    local stage_x, stage_y = stage.x, stage.y
    local auto_x, auto_y = auto_btn.x, auto_btn.y
    local status_x, status_y = status.x, status.y

    local lunge_t = attack.startMs + 140
    env.OnUpdate(lunge_t / 1000)
    local lunge_pose = juice.sample(plan, lunge_t).poses[actor.uid]
    assert(lunge_pose.scaleX ~= 1 and lunge_pose.scaleY ~= 1, "expected non-unit scale during room lunge")
    near(own.w, base_w * lunge_pose.scaleX)
    near(own.h, base_h * lunge_pose.scaleY)
    near(layer1.w, 30 * lunge_pose.scaleX)
    near(layer1.h, 20 * lunge_pose.scaleY)
    near(layer1.x, 6 * lunge_pose.scaleX)
    near(layer1.y, -4 * lunge_pose.scaleY)

    local impact_t = attack.startMs + 196
    env.OnUpdate((impact_t - lunge_t) / 1000)
    local impact_frame = juice.sample(plan, impact_t)
    assert(impact_frame.shake.x ~= 0 or impact_frame.shake.y ~= 0, "expected nonzero stage shake at room impact")
    near(stage.x - stage_x, impact_frame.shake.x)
    near(stage.y - stage_y, impact_frame.shake.y)
    near(auto_btn.x, auto_x)
    near(auto_btn.y, auto_y)
    near(status.x, status_x)
    near(status.y, status_y)

    env.OnUpdate(10)
    near(stage.x, stage_x)
    near(stage.y, stage_y)
    near(own.w, base_w)
    near(own.h, base_h)
    near(layer1.w, 30)
    near(layer1.h, 20)
    near(layer1.x, 6)
    near(layer1.y, -4)
    env.OnDestroy()
end)

test("standalone Turtle updates its sample battle and stops audio on disable and destroy", function()
    local env, node, _, _, audio, _, _, _, _, ticking, app_ref = host("platform/turtle_ui.lua", "")
    local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
    local live_handles, next_h = {}, 0
    local function active_count()
        local n = 0
        for _, v in pairs(live_handles) do if v then n = n + 1 end end
        return n
    end
    local function active() return active_count() > 0 end
    env.game.audio = {
        play = function(id)
            next_h = next_h + 1
            audio[#audio + 1] = id
            live_handles[next_h] = true
            assert(active_count() <= 2, "Turtle 2-voice pool must never exceed 2 concurrent voices")
            return next_h
        end,
        stop = function(handle)
            assert(live_handles[handle], "StopAudio must address a live instance")
            live_handles[handle] = nil
        end,
        is_alive = function(handle) return live_handles[handle] == true end,
    }
    env.game.PlayAudio2D, env.game.StopAudio, env.game.IsAudioAlive = nil, nil, nil
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    local ok, err = pcall(function()
        local stage = node("Stage")
        local slots = {}
        for i = 1, 13 do slots[i] = node("Stage/PortraitPool/Slot" .. i) end
        local function press(path)
            local h = node(path)
            assert(type(h.click) == "function", "missing click binding on " .. path)
            h.click({touchId = 1})
        end
        env.OnStart()
        assert(ticking(), "Turtle v4 must enable updates on start")
        -- Lobby -> Arena Shop -> Buy 1 pet -> Name the team -> Start Battle
        press("Stage/LobbyFront/BtnArenaHit")
        press("Stage/OfferFront/Offer1/Hit")
        press("Stage/TeamFront/Team1/Hit")
        press("Stage/ShopFront/BtnBattleHit")
        local picker = assert(app_ref().team_name_picker())
        local settings_body = "Stage/Overlays/SettingsBody/"
        local settings_hits = {
            {"ToggleSoundHit", "audio_mode"},
            {"ToggleShakeHit", "screen_shake"},
            {"ToggleSpeedHit", "default_speed"},
            {"ToggleTipsHit", "beginner_tips"},
        }
        local queued_settings_clicks = {}
        for i, hit in ipairs(settings_hits) do
            queued_settings_clicks[i] = assert(node(settings_body .. hit[1]).click)
        end
        press("Stage/Overlays/SettingsBody/ToggleSoundHit")
        local queued_suffix_click = assert(node("Stage/Overlays/SettingsBody/ToggleExtraHit").click)
        queued_suffix_click({touchId = 1})
        assert(picker.suffixId == picker.suffixes[3].id, "third suffix must remain selectable")
        press("Stage/Overlays/NameCommitHit")
        assert(app_ref().raw.screen == "battle" and not app_ref().team_name_picker())
        queued_suffix_click({touchId = 1})
        assert(app_ref().raw.screen == "battle", "queued third suffix click must not return to lobby")
        local client = app_ref().raw
        local settings_regressions = {}
        local function check_closed_settings(context)
            assert(not client.settings_open)
            local settings = client.settings
            for i, hit in ipairs(settings_hits) do
                local field = hit[2]
                local before = settings[field]
                queued_settings_clicks[i]({touchId = 1})
                if settings[field] ~= before then
                    settings_regressions[#settings_regressions + 1] = context .. ": " .. field
                end
            end
        end
        check_closed_settings("after naming")
        press("Stage/TopHud/BtnLobbyHit")
        assert(client.battle_menu_open and not client.confirm_lobby_open, "BtnLobbyHit in battle toggles BattleMenu")
        press("Stage/BattleMenu/BtnBattleLobbyHit")
        assert(client.confirm_lobby_open and not client.battle_menu_open)
        check_closed_settings("during lobby confirmation")
        assert(#settings_regressions == 0, "queued settings clicks changed " .. table.concat(settings_regressions, ", "))
        press("Stage/Overlays/BtnConfirmHit")
        assert(client.screen == "lobby")
        press("Stage/LobbyFront/BtnSettingsHit")
        assert(client.settings_open and not client.settings_more)
        press("Stage/Overlays/SettingsBody/ToggleExtraHit")
        assert(client.settings_open and client.settings_more, "ToggleExtra opens secondary settings layer")
        local tips = client.settings.beginner_tips
        press("Stage/Overlays/SettingsBody/ToggleTipsHit")
        assert(client.settings.beginner_tips ~= tips)
        assert(client.settings_open and client.screen == "lobby", "settings layer toggle leaves settings open")
        press("Stage/Overlays/BtnCloseHit")
        assert(not client.settings_open)
        press("Stage/LobbyFront/BtnArenaHit")
        assert(client.screen == "battle", "resume returns to the same battle")

        local base_x, base_y = {}, {}
        for i = 1, 13 do base_x[i], base_y[i] = slots[i].x, slots[i].y end
        local moved, scaled, shaken = false, false, false
        for _ = 1, 200 do
            env.OnUpdate(0.016)
            for i = 1, 13 do
                local s = slots[i]
                if s.x ~= base_x[i] or s.y ~= base_y[i] then moved = true end
                if s.sx ~= 1 or s.sy ~= 1 then scaled = true end
            end
            shaken = shaken or stage.x ~= 0 or stage.y ~= 0
            if moved and scaled and shaken and #audio > 0 and active() then break end
        end
        assert(moved and scaled and #audio > 0, "Turtle v4 must animate parent portrait and play sampled cues")
        env.OnDisable()
        assert(not ticking() and not active(), "OnDisable must stop updates and active audio")
        env.OnEnable()
        assert(ticking(), "OnEnable must resume updates")
        -- Skip to settlement, start a fresh round, buy & battle again
        press("Stage/BattleFront/BtnSkipHit")
        press("Stage/SettlementFront/BtnNextRoundHit")
        press("Stage/ShopFront/BtnBattleHit")
        for _ = 1, 150 do
            env.OnUpdate(0.016)
            if active() then break end
        end
        assert(ticking() and active(), "Turtle v4 next round battle must play fresh audio cues")
        env.OnDestroy()
        assert(not ticking() and not active(), "OnDestroy must stop updates and active audio")
    end)
    _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
    assert(ok, err)
end)

for _, missing in ipairs({"controller", "transport"}) do
    test("Turtle native online entry remains in the lobby without its " .. missing, function()
        local env, node, _, _, _, _, requests, _, _, _, app_ref =
            host("platform/turtle_ui.lua", "", nil, missing == "transport")
        if missing == "transport" then env.game.ServerSignal = nil end
        local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
        _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
        local ok, err = pcall(function()
            env.OnStart()
            local app, calls = assert(app_ref()), 0
            local start_mode = app.start_mode
            app.start_mode = function(...)
                calls = calls + 1
                return start_mode(...)
            end
            local tip = node("Stage/LobbyFront/LobbyTip")
            local initial_tip = tip.text
            if missing == "controller" then
                assert(node("Stage/LobbyFront/BtnDuelHit").click == nil, "BtnDuelHit must be unbound in solo build")
            else
                assert(node("Stage/LobbyFront/BtnDuelHit").click)({touchId = 1})
                assert(calls == 0 and app.raw.session == nil, "online duel click must not start an offline session")
                assert(node("Stage/LobbyFront").visible and not node("Stage/ShopFront").visible)
                assert(tip.text ~= initial_tip and tip.text:find("联机", 1, true), "show a visible online error in the lobby")
            end
            for _, req in ipairs(requests) do
                assert(req.signal == "AP_AudioBgm", "unexpected multiplayer signal: " .. tostring(req.signal))
            end
            -- Both solo_room (BtnRoomHit) and arena (BtnArenaHit) MUST start locally even without transport.
            assert(node("Stage/LobbyFront/BtnRoomHit").click)({touchId = 1})
            assert(calls == 1 and app.raw.session and app.raw.session.mode == "solo_room")
            app.abandon_match()
            assert(node("Stage/LobbyFront/BtnArenaHit").click)({touchId = 1})
            assert(calls == 2 and app.raw.session and app.raw.session.mode == "arena")
            env.OnDestroy()
        end)
        _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
        assert(ok, err)
    end)
end

test("mounted Turtle authenticates and preserves authoritative lifecycle across menu actions", function()
    local env, node, _, receive, _, _, requests, handlers, _, _, app_ref =
        host("platform/turtle_ui.lua", "", nil, true)
    local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    local ok, err = pcall(function()
        env.OnStart()
        local app = app_ref()
        local function press(path, touch)
            local hit, event = node("Stage/" .. path), {touchId = touch or 1}
            if hit.down then hit.down(event) end
            if hit.up then hit.up(event) end
            assert(hit.click, path)(event)
        end
        local function last_auth(kind, command, match_id)
            local req = requests[#requests]
            assert(req.signal == "AP_AuthAction" and req[4] == kind and req[5] == command)
            if match_id then assert(req[8] == match_id) end
            return req[7]
        end
        local stock = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2}
        for i = #stock + 1, 41 do stock[i] = 0 end
        local function lobby(mode, cmd, req, id, phase, participant, reason, present)
            present = present or 2
            local duel_reason = mode ~= 0 and 4 or (present == 2 and 0 or 1)
            receive("AP_GameLobby", {mode, present, 0, cmd, reason or 0, req, 2, duel_reason, 4, cmd == 0 and 0 or req,
                id, phase, participant})
        end
        local function view(id, version)
            local wire_round = id * 65536 + 1
            receive("AP_DuelMarket", {wire_round, version, stock})
            receive("AP_DuelSnapshot", {2, 1, wire_round, 0, false, false, 0, version, 1, 0, 0, 60, 0, 5, 5, 0})
        end
        assert(handlers.AP_SessionToken and requests[1].signal == "AP_GameChooseMode" and #requests[1] == 4)
        receive("AP_SessionToken", {123456, 789012, 42})
        local poll = last_auth(1, 0, 0)
        lobby(0, 0, poll, 0, 0, 0)
        press("LobbyFront/BtnDuelHit")
        lobby(2, 2, last_auth(1, 2, 0), 1, 1, 1)
        assert(app.raw.session == nil and semantic_text(node("Stage/LobbyFront/BtnContinueLabel")) == "取消开局")
        press("LobbyFront/BtnContinueHit")
        lobby(2, 3, last_auth(1, 3, 1), 1, 3, 1)
        env.OnUpdate(4)
        lobby(0, 0, last_auth(1, 0, 0), 1, 0, 0)

        press("LobbyFront/BtnDuelHit")
        lobby(2, 2, last_auth(1, 2, 1), 2, 1, 1)
        view(2, 1)
        assert(app.raw.session == nil, "do not expose the shop before RUNNING")
        env.OnUpdate(4)
        lobby(2, 0, last_auth(1, 0, 0), 2, 2, 1)
        local current = assert(app.raw.session)
        assert(current.match_id == 2 and app.raw.screen == "shop")
        press("Overlays/BtnCloseHit")
        press("TopHud/BtnLobbyHit")
        local host_press = {}
        env.press = host_press
        press("Overlays/BtnConfirmHit")
        assert(env.press == host_press, "confirmation must preserve host globals")
        env.press = nil
        assert(app.raw.session == current and app.raw.screen == "lobby")
        view(2, 2)
        assert(app.raw.screen == "lobby", "new server state must not navigate away from the lobby")
        press("LobbyFront/BtnContinueHit")
        assert(app.raw.session == current and app.raw.screen == "shop")
        last_auth(2, 0)
        press("TopHud/BtnLobbyHit")
        press("Overlays/BtnConfirmHit")

        press("LobbyFront/BtnArenaHit")
        assert(node("Stage/Overlays/ModalTitle").text == "放弃本局")
        local queued_confirm = assert(node("Stage/Overlays/BtnConfirmHit").click)
        local request_count = #requests
        app.close_abandon()
        queued_confirm({touchId = 1})
        assert(app.raw.session == current and #requests == request_count, "cleared abandon must not confirm")
        press("LobbyFront/BtnArenaHit")
        app.open_abandon("arena", true)
        local replacement = assert(app.raw.confirm_abandon)
        queued_confirm({touchId = 1})
        assert(app.raw.confirm_abandon == replacement and app.raw.session == current and #requests == request_count,
            "queued confirm must not consume a replacement abandon")
        press("Overlays/BtnCloseHit")
        assert(app.raw.session == current)

        local function leave_count()
            local count = 0
            for _, req in ipairs(requests) do
                if req.signal == "AP_AuthAction" and req[4] == 1 and req[5] == 4 then count = count + 1 end
            end
            return count
        end
        press("LobbyFront/BtnArenaHit")
        local hit = node("Stage/Overlays/BtnConfirmHit")
        local switch_confirm = assert(hit.click)
        assert(app.raw.confirm_abandon.target == "arena")
        local held, ax, ay = {touchId = 71}, hit.x, hit.y
        assert(hit.down, "confirmation must listen for presses")(held)
        press("Overlays/BtnCloseHit", 72)
        assert(not hit.click, "cancel must unregister the old confirmation listener")
        press("LobbyFront/BtnAbandonHit", 72)
        assert(hit.active and hit.visible and hit.x == ax and hit.y == ay)
        local abandon = assert(app.raw.confirm_abandon)
        assert(abandon.target == nil)
        assert(node("Stage/Overlays/GuideBody").text == "确认放弃后，就不能继续当前对局。")
        assert(hit.click and hit.click ~= switch_confirm, "replacement must register its own listener")
        local before = leave_count()
        switch_confirm(held)
        local stale_leaves = leave_count() - before
        assert(stale_leaves == 0, ("stale Arena confirmation sent %d LEAVE(s) for replacement dialog"):format(stale_leaves))
        assert(app.raw.confirm_abandon == abandon)
        local fresh = {touchId = 72}
        assert(hit.down, "confirmation must listen for presses")(fresh)
        if hit.up then hit.up(held) end
        assert(hit.click)(held)
        local held_leaves = leave_count() - before
        assert(held_leaves == 0, ("press on A and release on B sent %d LEAVE(s)"):format(held_leaves))
        assert(app.raw.confirm_abandon == abandon)
        if hit.up then hit.up(fresh) end
        assert(hit.click)(fresh)
        local current_leaves = leave_count() - before
        assert(current_leaves == 1, "current abandon must send exactly one LEAVE")
        print(("confirm generations: stale=%d held=%d current=%d"):format(stale_leaves, held_leaves, current_leaves))
        lobby(2, 4, last_auth(1, 4, 2), 2, 2, 1, 9)
        assert(app.raw.session == current and app.raw.screen == "lobby")

        press("LobbyFront/BtnArenaHit")
        assert(hit.click)()
        lobby(2, 4, last_auth(1, 4, 2), 2, 3, 2)
        assert(app.raw.session == current and app.raw.screen == "lobby", "wait for authoritative cleanup")
        env.OnUpdate(4)
        lobby(0, 0, last_auth(1, 0, 0), 2, 0, 0)
        assert(app.raw.session and app.raw.session.mode == "arena" and app.raw.screen == "shop")
        view(2, 99)
        assert(app.raw.session.mode == "arena" and app.raw.screen == "shop")

        local arena = app.raw.session
        press("Overlays/BtnCloseHit")
        press("TopHud/BtnLobbyHit")
        press("Overlays/BtnConfirmHit")
        env.OnUpdate(4)
        lobby(0, 0, last_auth(1, 0, 0), 2, 0, 0)
        press("LobbyFront/BtnDuelHit")
        press("Overlays/BtnConfirmHit")
        assert(app.raw.session == arena, "keep Arena until the requested online shop is ready")
        lobby(0, 2, last_auth(1, 2, 2), 2, 0, 0, 9)
        assert(app.raw.session == arena and app.can_continue(), "a refused request must preserve Arena")
        press("LobbyFront/BtnDuelHit")
        press("Overlays/BtnConfirmHit")
        env.OnUpdate(6.1)
        assert(app.raw.session == arena and app.can_continue(), "a timed-out request must preserve Arena")
        lobby(0, 0, last_auth(1, 0, 0), 2, 0, 0)
        press("LobbyFront/BtnDuelHit")
        press("Overlays/BtnConfirmHit")
        lobby(2, 2, last_auth(1, 2, 2), 3, 1, 1)
        view(3, 1)
        assert(app.raw.session == arena)
        env.OnUpdate(4)
        lobby(2, 0, last_auth(1, 0, 0), 3, 2, 1)
        assert(app.raw.session.match_id == 3 and app.raw.screen == "shop", "RUNNING completes the confirmed switch")

        env.OnDisable()
        assert(not handlers.AP_SessionToken)
        env.OnDestroy()
    end)
    _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
    assert(ok, err)
end)

for _, scenario in ipairs({"stale snapshot", "new running generation", "retried abandon"}) do
    test("mounted Turtle reconnect handles " .. scenario, function()
        local env, node, _, receive, _, _, requests, handlers, _, _, app_ref =
            host("platform/turtle_ui.lua", "", nil, true)
        local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
        _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
        local ok, err = pcall(function()
            env.OnStart()
            local app = app_ref()
            local function press(path)
                local hit, touch = node("Stage/" .. path), {touchId = 1}
                if hit.down then hit.down(touch) end
                if hit.up then hit.up(touch) end
                assert(hit.click, path)(touch)
            end
            local function last_lobby_request(command)
                for i = #requests, 1, -1 do
                    local req = requests[i]
                    if req.signal == "AP_AuthAction" and req[4] == 1 and req[5] == command then return req[7] end
                end
                error("missing lobby request " .. command)
            end
            local function lobby(id, participant, command, token)
                receive("AP_GameLobby", {2, 2, 0, command, 0, token, 2, 4, 4, command == 0 and 0 or token,
                    id, 2, participant})
            end
            local stock = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2}
            for i = #stock + 1, 41 do stock[i] = 0 end
            local function view(id, version, terminal)
                local wire_round = id * 65536 + 1
                if not terminal then receive("AP_DuelMarket", {wire_round, version, stock}) end
                receive("AP_DuelSnapshot", {2, 1, wire_round, terminal and 2 or 0, false, false, 0,
                    version, 1, terminal and 2 or 0, 0, 60, 0, terminal and 0 or 5, 5, terminal and 2 or 0})
            end
            receive("AP_SessionToken", {123456, 789012, 42})
            lobby(2, 1, 0, last_lobby_request(0))
            view(2, 8)
            assert(app.raw.session == nil and app.raw.screen == "lobby", "boot must not auto-enter friend_duel without explicit choice")
            press("LobbyFront/BtnContinueHit")
            local original = assert(app.raw.session)
            assert(original.match_id == 2 and app.raw.screen == "shop")
            press("Overlays/BtnCloseHit")

            local leave_token
            if scenario == "stale snapshot" then
                view(2, 9, true)
                assert(app.raw.last_settlement.ended and app.raw.screen == "settlement")
            else
                press("TopHud/BtnLobbyHit")
                press("Overlays/BtnConfirmHit")
                press("LobbyFront/BtnArenaHit")
                press("Overlays/BtnConfirmHit")
                leave_token = last_lobby_request(4)
            end
            env.OnDisable()
            assert(not handlers.AP_DuelSnapshot)
            env.OnEnable()
            assert(handlers.AP_DuelSnapshot)
            local reconnect_poll = last_lobby_request(0)

            if scenario == "stale snapshot" then
                lobby(2, 1, 0, reconnect_poll)
                local settlement = app.raw.last_settlement
                view(2, 8)
                assert(original.online_bridge.room_snapshot().phase == "ended",
                    "an older duel snapshot after reconnect restored a finished match")
                view(2, 9, true)
                assert(app.raw.last_settlement == settlement and not app.can_continue(),
                    "a repeated terminal version after reconnect reapplied settlement")
            elseif scenario == "new running generation" then
                local before = #requests
                lobby(3, 1, 0, reconnect_poll)
                lobby(2, 2, 4, leave_token)
                view(2, 99)
                local syncs = 0
                for i = before + 1, #requests do
                    local req = requests[i]
                    if req.signal == "AP_AuthAction" and req[4] == 2 and req[5] == 0 and req[6] == 3 * 65536 then
                        syncs = syncs + 1
                    end
                end
                assert(syncs == 1, "reconnect must sync the newly observed running duel exactly once")
                assert(app.raw.session == original and app.raw.screen == "lobby" and not app.can_continue())
                press("LobbyFront/BtnSettingsHit")
                view(3, 1)
                press("Overlays/BtnCloseHit")
                press("LobbyFront/BtnContinueHit")
                assert(app.raw.session.match_id == 3 and app.raw.session.mode == "friend_duel" and app.raw.screen == "shop")
                lobby(2, 2, 4, leave_token)
                assert(app.raw.session.match_id == 3 and app.raw.screen == "shop")
            else
                lobby(2, 1, 0, reconnect_poll)
                press("LobbyFront/BtnAbandonHit")
                press("Overlays/BtnConfirmHit")
                local retry = last_lobby_request(4)
                assert(retry > leave_token)
                lobby(2, 2, 4, leave_token)
                assert(original.online_bridge.lobby_state().pending and app.raw.session == original
                    and app.raw.screen == "lobby", "the first abandon reply resolved the second request")
                lobby(2, 2, 4, retry)
                lobby(2, 2, 4, retry)
                assert(not original.online_bridge.lobby_state().pending and app.raw.session == nil
                    and app.raw.screen == "lobby", "only the second abandon should complete without entering Arena")
            end
            env.OnDestroy()
        end)
        _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
        assert(ok, err)
    end)
end

test("formal game_ui OnDisable and show_section stop room audio and unbind AP_RoomView", function()
    local env, node, click, receive, audio, active, requests, handlers, register_counts = host("platform/game_ui.lua", "")
    env.online_portrait_home = "PortraitPool"
    env.online_badge_home = "BadgePool"
    env.shared_portrait_homes = {"Shop/Pet1", "Shop/Pet2", "Shop/Pet3", "Shop/Food1", "Shop/Food2"}
    env.room_view = function()
        local room_env = setmetatable({}, {__index = env})
        assert(loadfile("platform/m3_room_ui.lua", "t", room_env))()
        return {
            start = room_env.OnStart,
            enable = room_env.OnEnable,
            disable = room_env.OnDisable,
            update = room_env.OnUpdate,
            destroy = room_env.OnDestroy,
            refresh = function() end,
        }
    end
    env.OnStart()
    -- Sync lobby and enter formal eight-player room (broadcast token = 0)
    receive("AP_GameLobby", {8, 2, 0, 8, 0, 0, 2, 4, 4, 0})
    assert(handlers["AP_RoomView"] ~= nil, "entering Room must register AP_RoomView")
    assert(register_counts["AP_RoomView"] == 1)

    receive("AP_RoomView", {1, 3, 1, 1, 1, 2, 0, true, {5,5,5,5,5,5,5,5}, {0,0,0,0,0,0,0,0},
        {2,1,4,3,6,5,8,7}, {0,0,0,0,0,0,0,0}, {}, 0, 0})
    local left, first = formation("reed_turtle", 11, 4, 14)
    local right, second = formation("alder_marmot", 22, 1, 5)
    local result = battle.resolve({left}, {right}, 7, data)
    receive("AP_RoomReplay", {1, 1, 2, ({win = 1, loss = 2, draw = 3})[result.outcome], 7, first, second})
    for _ = 1, 60 do
        env.OnUpdate(0.02)
        if active() then break end
    end
    assert(active() ~= nil, "expected active replay audio in formal room")

    -- Root OnDisable must stop audio and unbind AP_RoomView
    env.OnDisable()
    assert(active() == nil, "root OnDisable must clear active room audio handle")
    assert(handlers["AP_RoomView"] == nil, "root OnDisable must unregister AP_RoomView")
    assert(handlers["AP_RoomBattle"] == nil and handlers["AP_RoomReplay"] == nil)
    local played = #audio
    env.OnUpdate(2)
    assert(#audio == played, "disabled room must not emit replay audio")

    -- Root OnEnable must re-register AP_RoomView once and request a fresh snapshot
    local req_before = #requests
    env.OnEnable()
    env.OnEnable()
    assert(handlers["AP_RoomView"] ~= nil, "root OnEnable must re-register AP_RoomView")
    assert(register_counts["AP_RoomView"] == 2, "AP_RoomView must register once on resume")
    assert(#requests > req_before and requests[#requests].signal == "AP_RoomRequest")

    -- Trigger audio again via a confirmed reroll in shop phase, then return to Lobby (show_section)
    local stock = {2, 1, 10, 0, 0, 2, 1, 2, 3, 1, 2}
    for i = #stock + 1, 41 do stock[i] = 0 end
    receive("AP_RoomView", {2, 2, 2, 1, 2, 2, 0, false, {5,5,5,5,5,5,5,5}, {0,0,0,0,0,0,0,0},
        {2,1,4,3,6,5,8,7}, {0,0,0,0,0,0,0,0}, stock, 0, 30})
    click("Room/Match/Shop/Reroll")
    local reroll_ack = requests[#requests][7]
    receive("AP_RoomView", {3, 2, 2, 1, 3, 2, 0, false, {5,5,5,5,5,5,5,5}, {0,0,0,0,0,0,0,0},
        {2,1,4,3,6,5,8,7}, {0,0,0,0,0,0,0,0}, stock, reroll_ack, 29})
    assert(active() ~= nil, "expected active reroll audio before returning to Lobby")

    click("Room/Back")
    assert(active() == nil, "returning to Lobby must stop active room audio")
    assert(handlers["AP_RoomView"] == nil, "returning to Lobby must unregister AP_RoomView")

    local req_reenter = #requests
    click("Lobby/Continue")
    assert(handlers["AP_RoomView"] ~= nil, "re-entering Room must re-register AP_RoomView")
    assert(register_counts["AP_RoomView"] == 3, "re-entering Room must register AP_RoomView exactly once")
    assert(#requests > req_reenter and requests[#requests].signal == "AP_RoomRequest")

    env.OnDestroy()
    assert(active() == nil and handlers["AP_RoomView"] == nil and handlers["AP_GameLobby"] == nil)
end)

test("Turtle formation drag uses the current source after a second touch swaps its slot", function()
    local env, node, _, _, _, _, _, _, _, _, app_ref = host("platform/turtle_ui.lua", "Stage/")
    local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    local ok, problem = pcall(function()
        env.OnStart()
        node("LobbyFront/BtnArenaHit").click({touchId = 2})
        local app = assert(app_ref())
        local store = assert(app.raw.session.run.shop)
        local otter = assert(store:summon_shop("otter", 1))
        local ant = assert(store:summon_shop("ant", 2, {perk = "garlic"}))
        env.OnEnable()
        local c = require("turtle_ui_common").COORDS
        local function event(touch, slot)
            return {touchId = touch, GetUIPos = function() return 640 + c.shop_team_x[slot], 360 + c.shop_team_y end}
        end
        local source = node("TeamFront/Team1/Hit")
        local other = node("TeamFront/Team2/Hit")
        local level = node("TeamFront/Team1/LvPill")
        local perk = node("TeamFront/Team1/PerkIcon")
        source.down(event(1, 1))
        source.begin(event(1, 1))
        source.drag(event(1, 5))
        assert(not level.visible and not perk.visible)
        other.down(event(2, 2))
        other.click(event(2, 2))
        source.down(event(2, 1))
        source.click(event(2, 1))
        assert(store.team[1] == ant and store.team[2] == otter and level.visible and perk.visible)
        source.drag(event(1, 5))
        assert(level.visible and perk.visible, "the old drag must leave the replacement visible")
        source.finish(event(1, 5))
        assert(store.team[1] == ant and store.team[2] == otter and not store.team[5])
        env.OnDestroy()
    end)
    _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
    assert(ok, problem)
end)

for _, phase in ipairs({"pressed", "dragging", "dragging without down", "unnumbered touch", "released", "without trailing click"}) do
    test("Turtle food pagination cancels the old gesture: " .. phase, function()
        local env, node, _, _, _, _, _, _, _, _, app_ref = host("platform/turtle_ui.lua", "Stage/")
        local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
        _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
        local ok, err = pcall(function()
            local function event(touch, x, y)
                return {touchId = touch, GetUIPos = function() return 640 + x, 360 + y end}
            end
            local touch = phase ~= "unnumbered touch" and 40 or nil
            local start, freeze, empty = event(touch, 208, -146), event(touch, 0, -296), event(touch, 600, 200)
            local food1, food2 = node("OfferFront/Food1/Hit"), node("OfferFront/Food2/Hit")
            local pager, label = node("ShopFront/BtnFoodNextHit"), node("ShopFront/BtnFoodNextLabel")
            local toast, card1 = node("ShopFront/ToastBar"), node("OfferFront/Food1")
            local function next_page() pager.click({touchId = 41}) end

            env.OnStart()
            node("LobbyFront/BtnArenaHit").click({touchId = 41})
            local app = assert(app_ref())
            local store = assert(app.raw.session.run.shop)
            for _, id in ipairs({"honey", "cupcake", "meat_bone"}) do assert(store:add_food_offer(id)) end
            env.OnEnable()
            local shop = assert(app.view_model().shop)
            assert(pager.active and #shop.foods == 4 and card1.visible)
            if phase ~= "dragging without down" then food1.down(start) end
            if phase ~= "pressed" then
                food1.begin(start)
                food1.drag(freeze)
                assert(toast.visible and toast.text == "松手冻结")
            end
            if phase == "released" then food1.finish(empty) end

            next_page()
            assert(label.text == "切换食物 ›" and card1.visible)
            local vm_after_page = app.view_model()
            local idle_msg = (vm_after_page.coach and vm_after_page.coach.active and vm_after_page.coach.text) or vm_after_page.hud.beginner_tip
            assert(not toast.visible or toast.text == idle_msg,
                "pagination must clear the old drag prompt")
            if phase == "pressed" then food1.begin(start) end
            if phase ~= "released" then
                food1.drag(freeze)
                food1.finish(freeze)
            end
            assert(not store.foods[1].frozen and not store.foods[3].frozen and store.gold == 10,
                "the cancelled release must not change either page's stock")
            if phase ~= "without trailing click" then
                local other = event(42, 354, -146)
                food2.down(other)
                food1.click(freeze)
                local stale = app.raw.shop_ctrl.selection
                assert(not stale, stale and ("old click selected %s slot %d"):format(stale.kind, stale.index))
                food2.click(other)
                assert(app.raw.shop_ctrl.selection.index == 4, "a different touch must still select food")
                food2.down(other)
                food2.click(other)
            end

            food1.down(start)
            food1.click(start)
            assert(app.raw.shop_ctrl.selection.index == 3, "a new gesture can reuse the old touch ID")
            food1.down(start)
            food1.click(start)
            food1.down(start)
            food1.begin(start)
            food1.drag(freeze)
            food1.finish(freeze)
            food1.click(freeze)
            assert(store.foods[3].frozen and not store.foods[1].frozen, "a fresh drag uses the new page")
            next_page()
            assert(label.text == "切换食物 ›" and card1.visible)
            env.OnDestroy()
        end)
        _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
        assert(ok, err)
    end)
end

local function test_paged_food_interleave(name, scenario)
    test("Turtle food pagination ownership: " .. name, function()
        local env, node, _, _, _, _, _, _, _, _, app_ref = host("platform/turtle_ui.lua", "Stage/")
        local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
        _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
        local ok, err = pcall(function()
            local function event(touch, x, y)
                return {touchId = touch, GetUIPos = function() return 640 + x, 360 + y end}
            end
            env.OnStart()
            node("LobbyFront/BtnArenaHit").click({touchId = 41})
            local app = assert(app_ref())
            local store = assert(app.raw.session.run.shop)
            for _, id in ipairs({"honey", "cupcake", "meat_bone"}) do assert(store:add_food_offer(id)) end
            env.OnEnable()

            local food1, food2 = node("OfferFront/Food1/Hit"), node("OfferFront/Food2/Hit")
            local pager, label = node("ShopFront/BtnFoodNextHit"), node("ShopFront/BtnFoodNextLabel")
            local function next_page()
                assert(pager.active)
                pager.click({touchId = 41})
                assert(label.text == "切换食物 ›")
            end
            local function selection_index()
                local selected = app.raw.shop_ctrl.selection
                return selected and selected.index
            end
            scenario(food1, food2, next_page, selection_index, event, store, node("ShopFront/ToastBar"))
            env.OnDestroy()
        end)
        _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
        assert(ok, err)
    end)
end

test_paged_food_interleave("presses on two different controls", function(food1, food2, next_page, selected, event)
    local first, second = event(40, 208, -146), event(42, 354, -146)
    food1.down(first)
    food2.down(second)
    next_page()

    local independent = event(43, 354, -146)
    food2.click(independent)
    assert(selected() == 4, "a Click from a third touch needs no preceding Down")
    food2.click(independent)
    food1.click(first)
    assert(not selected(), "the first touch's late Click must not select on the new page")
    food2.click(second)
    assert(not selected(), "the second touch's late Click must not select on the new page")
    food1.down(first)
    food1.click(first)
    assert(selected() == 3, "the same touch ID can start a gesture on the new page")
end)

test_paged_food_interleave("numbered Down and unnumbered Click", function(food1, food2, next_page, selected, event)
    food1.down(event(40, 208, -146))
    next_page()

    local independent = event(nil, 354, -146)
    food2.click(independent)
    assert(selected() == 4, "an unnumbered Click on a different control is independent")
    food2.click(independent)
    food1.click(event(nil, 208, -146))
    assert(not selected(), "an unnumbered Click must match the old press by its control")
    food1.down(event(40, 208, -146))
    food1.click(event(nil, 208, -146))
    assert(selected() == 3, "a fresh Down can finish through an unnumbered Click")
end)

for _, no_id in ipairs({"old EndDrag", "new drag"}) do
    test_paged_food_interleave(no_id .. " without touchId", function(food1, food2, next_page, selected, event, store, toast)
        local old_touch, old_end_touch, new_touch = 40, 40, 42
        if no_id == "old EndDrag" then old_end_touch = nil else new_touch = nil end
        local old_start, new_start = event(old_touch, 208, -146), event(new_touch, 354, -146)
        local old_end, new_end = event(old_end_touch, 0, -296), event(new_touch, 0, -296)
        food1.down(old_start)
        food1.begin(old_start)
        next_page()

        food2.down(new_start)
        food2.begin(new_start)
        food2.drag(new_end)
        assert(toast.visible and toast.text == "松手冻结")
        food1.finish(old_end)
        assert(not store.foods[1].frozen and not store.foods[4].frozen and toast.visible,
            "a late EndDrag from the old hit node must leave the new drag active")
        food2.finish(new_end)
        food2.click(new_end)
        assert(store.foods[4].frozen and not store.foods[1].frozen and not selected() and store.gold == 10,
            "only the new drag's own EndDrag may freeze stock")
    end)
end

test_paged_food_interleave("numbered release after an unnumbered drag", function(food1, _, _, selected, event, store)
    local start, release = event(nil, 208, -146), event(40, 0, -296)
    food1.down(start)
    food1.begin(start)
    food1.finish(release)
    assert(store.foods[1].frozen and store.gold == 10, "the numbered EndDrag must freeze the food")
    food1.click(release)
    assert(not selected(), "the same numbered trailing Click must be suppressed")
end)

test_paged_food_interleave("numbered release after paging cancels an unnumbered drag",
    function(food1, _, next_page, selected, event, store)
        local start = event(nil, 208, -146)
        local release = event(40, 0, -296)
        local independent = event(42, 208, -146)
        food1.down(start)
        food1.begin(start)
        next_page()
        food1.finish(release)
        assert(not store.foods[1].frozen and not store.foods[3].frozen and store.gold == 10)
        food1.click(independent)
        assert(selected() == 3, "a distinct numbered Click must still select on the new page")
        food1.click(independent)
        food1.click(release)
        assert(not selected(), "the old drag's trailing Click must not select on the new page")
        local fresh = event(40, 208, -146)
        food1.down(fresh)
        food1.click(fresh)
        assert(selected() == 3, "a fresh Down can reuse the cancelled drag's ID")
    end)

test_paged_food_interleave("independent click and fresh Down after a numbered release", function(food1, _, _, selected, event, store)
    local start, release = event(nil, 208, -146), event(40, 0, -296)
    local independent = event(42, 208, -146)
    food1.down(start)
    food1.begin(start)
    food1.finish(release)
    assert(store.foods[1].frozen, "the first drag must freeze the food")
    food1.click(independent)
    assert(selected() == 1, "a distinct touch on the same hit node can click independently")
    food1.click(independent)
    food1.click(release)
    assert(not selected(), "an independent Click must leave the trailing Click owned by its drag")

    food1.down(start)
    food1.begin(start)
    food1.finish(release)
    assert(not store.foods[1].frozen, "the second drag must unfreeze the food")
    local fresh = event(40, 208, -146)
    food1.down(fresh)
    food1.click(fresh)
    assert(selected() == 1, "a fresh Down can reuse the ID before the old trailing Click arrives")
end)

test("Turtle food pagination returns to the base slots after the last bonus food is used", function()
    local env, node, _, _, _, _, _, _, _, _, app_ref = host("platform/turtle_ui.lua", "Stage/")
    local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    local ok, err = pcall(function()
        local function event(touch, x, y)
            return {touchId = touch, GetUIPos = function() return 640 + x, 360 + y end}
        end
        env.OnStart()
        node("LobbyFront/BtnArenaHit").click({touchId = 41})
        local app = assert(app_ref())
        local store = assert(app.raw.session.run.shop)
        store.pets[1].id = "ant"
        assert(app.buy_pet(1, 1))
        for _, id in ipairs({"honey", "cupcake", "meat_bone"}) do assert(store:add_food_offer(id)) end
        env.OnEnable()

        local card1, card2 = node("OfferFront/Food1"), node("OfferFront/Food2")
        local pager, label = node("ShopFront/BtnFoodNextHit"), node("ShopFront/BtnFoodNextLabel")
        local food1, food2 = node("OfferFront/Food1/Hit"), node("OfferFront/Food2/Hit")
        local foods = app.view_model().shop.foods
        assert(pager.active and label.visible and label.text == "切换食物 ›")
        assert(card1.visible and card2.visible and #foods == 4)
        pager.click({touchId = 41})
        assert(card1.visible and card2.visible)

        local first, last = event(43, 208, -146), event(44, 354, -146)
        food1.down(first)
        food1.begin(first)
        local team = require("turtle_ui_common").COORDS
        food1.finish(event(43, team.shop_team_x[1], team.shop_team_y))
        food1.click(first)
        assert(not store.foods[3] and store.foods[4] and pager.active and label.visible
            and not card1.visible and card2.visible,
            "a live fourth slot keeps the bonus page despite the empty third slot")

        food2.down(last)
        food2.begin(last)
        food2.finish(event(44, team.shop_team_x[1], team.shop_team_y))
        food2.click(last)
        local after = app.view_model().shop.foods
        assert(#after == 4 and after[3].empty and after[4].empty, "the view model retains the empty rows")
        assert(not pager.active and not label.visible, "the effective slot count must hide the pager")
        assert(card1.visible and card2.visible,
            "the base food slots must reappear without a page click")
        assert(not app.raw.shop_ctrl.selection, "the trailing Click must not select the visible base food")
        env.OnDestroy()
    end)
    _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
    assert(ok, err)
end)

for _, mode in ipairs({
    {id = "arena", button = "Arena"},
    {id = "solo_room", button = "Room"},
    {id = "friend_duel", button = "Duel", wire = 2},
}) do
    test("mounted Turtle " .. mode.id .. " shop renders the five-life ribbon down to zero", function()
        local env, node, _, receive, _, _, requests, _, _, _, app_ref =
            host("platform/turtle_ui.lua", "", nil, mode.wire ~= nil)
        local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
        _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
        local ok, err = pcall(function()
            env.OnStart()
            local function lobby(selection, match, phase)
                local request = assert(requests[#requests])
                assert(request.signal == "AP_AuthAction" and request[4] == 1 and request[5] == selection)
                receive("AP_GameLobby", {selection, 2, 0, selection, 0, request[7], 2, selection == 0 and 0 or 4, 4,
                    selection == 0 and 0 or request[7], match, phase, selection == 0 and 0 or 1})
            end
            if mode.wire then
                receive("AP_SessionToken", {123456, 789012, 42})
                lobby(0, 0, 0)
            end
            node("Stage/LobbyFront/Btn" .. mode.button .. "Hit").click({touchId = 1})
            if mode.wire then
                lobby(mode.wire, 1, 2)
                local stock = {1, 1, 10, 0, 0, 0, 1, 2, 3, 1, 2}
                for i = #stock + 1, 41 do stock[i] = 0 end
                local round = 65536 + 1
                receive("AP_DuelSnapshot", {2, 1, round, 0, false, false, 0, 1, 1, 0, 0, 60, 0, 5, 5, 0})
                receive("AP_DuelMarket", {round, 1, stock})
            end

            local vm = app_ref().view_model()
            assert(vm.screen == "shop" and vm.hud.mode == mode.id)
            assert(vm.hud.max_lives == 5 and vm.hud.lives == 5)
            local function assert_hearts(filled)
                for i = 1, 5 do
                    local heart = node("Stage/Heart" .. i)
                    assert(heart.visible == true)
                    assert(heart.imageId == 100186 and heart.w == 18 and heart.h == 18)
                    assert(heart.x == -447 + (i - 3) * 22 and heart.y == 321)
                    assert(heart.imageColor == (i <= filled and 0xffe53535 or 0xff9e9386),
                        ("heart %d has the wrong color at %d lives"):format(i, filled))
                end
            end
            assert_hearts(5)
            -- Project lower values through the shop renderer. Server elimination can leave the shop.
            local shop_ui = require("turtle_ui_shop")
            for _, lives in ipairs({1, 0}) do
                vm.hud.lives = lives
                shop_ui.render_hud(node("Stage"), vm)
                assert_hearts(lives)
            end
            env.OnDestroy()
        end)
        _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
        assert(ok, err)
    end)
end

for _, canvas in ipairs({{1600, 900}, {1280, 720}, {960, 540}}) do
    local width, height = table.unpack(canvas)
    test(("Turtle empty-team shop hint at %dx%d"):format(width, height), function()
        local env, node, _, _, _, _, _, _, _, _, app_ref = host("platform/turtle_ui.lua", "Stage/")
        local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
        _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
        local ok, problem = pcall(function()
            env.game.GetUICanvasSize = function() return width, height end
            env.script.GetParam = function() return 24 end
            local function tap(path) node(path).click({touchId = 1}) end
            local function wait_for_feedback()
                for _ = 1, 50 do env.OnUpdate(0.1) end
            end

            env.OnStart()
            tap("LobbyFront/BtnArenaHit")
            -- Non-blocking Round-1 coach: zero blocking intro modal wall!
            assert(not node("Overlays").visible, "first Arena entry must NOT block with a modal intro wall")
            local app, toast = assert(app_ref()), node("ShopFront/ToastBar")
            local sign = node("ShopFront/FrontSign")
            assert(sign.text == "战斗", "shop FrontSign must show decorative 战斗 sign matching prototype")
            assert(app.view_model().shop.team_size == 0)
            local coach1 = assert(app.view_model().coach)
            assert(coach1.active and coach1.step == 1 and toast.visible and toast.text == coach1.text,
                "Round-1 Step 1 coach prompt must appear in ToastBar")
            assert(node("ShopFront/BtnCoachSkipHit").active, "skip coach button must be active during coach")

            -- Strictly contextual Freeze & Sell (unified BtnCtxAction): hidden when idle!
            assert(not node("ShopFront/BtnCtxActionBg").visible and not node("ShopFront/BtnCtxActionHit").active)

            tap("ShopFront/BtnBattleHit")
            local feedback = assert(app.view_model().last_feedback).text
            assert(toast.visible and feedback ~= coach1.text and toast.text == feedback, "action feedback must take priority")
            wait_for_feedback()
            assert(toast.visible and toast.text == coach1.text, "coach prompt must return when feedback expires")

            tap("TopHud/BtnSettingsHit")
            tap("Overlays/SettingsBody/ToggleExtraHit")
            tap("Overlays/SettingsBody/ToggleFlashHit")
            assert(app.view_model().settings.reduce_flash == true, "ToggleFlash must enable reduce_flash")
            tap("Overlays/SettingsBody/ToggleTipsHit")
            tap("Overlays/BtnCloseHit")
            assert(not app.view_model().coach.active and not toast.visible, "tips setting must hide coach and empty-team hint")
            tap("TopHud/BtnSettingsHit")
            tap("Overlays/SettingsBody/ToggleExtraHit")
            tap("Overlays/SettingsBody/ToggleTipsHit")
            tap("Overlays/BtnCloseHit")
            assert(toast.visible and toast.text == coach1.text, "enabling tips must replay Round-1 coach")

            local offer = node("OfferFront/Offer1/Hit")
            tap("OfferFront/Offer1/Hit")
            local tooltip, body = node("ShopFront/Tooltip"), node("ShopFront/Tooltip/Body")
            assert(tooltip.visible and body.text and body.text ~= "", "pet selection must show near-object tooltip")
            assert(node("ShopFront/BtnCtxActionBg").visible and node("ShopFront/BtnCtxActionHit").active, "selecting offer reveals contextual Freeze")
            assert(semantic_text(node("ShopFront/BtnCtxActionLabel")) == "冻结", "selecting unfrozen offer shows 冻结 on BtnCtxAction")
            local function pointer(x, y)
                local scale = width / 1280
                return {touchId = 2, GetUIPos = function() return width / 2 + x * scale, height / 2 + y * scale end}
            end
            local c = require("turtle_ui_common").COORDS
            local start = pointer(c.shop_offer_x[1], c.shop_shelf_y)
            local target = pointer(c.shop_team_x[5], c.shop_team_y)
            local source_name = semantic_text(node("ShopFront/Tooltip/Header"))
            local source_body = body.text
            offer.down(start)
            offer.begin(start)
            offer.drag(target)
            assert(tooltip.visible and semantic_text(node("ShopFront/Tooltip/Header")) == source_name
                and source_name ~= "" and body.text == source_body, "keep the actual dragged pet and its effect visible")
            assert(toast.visible and toast.text == "松手购买上阵", "drag prompt must take priority")
            offer.finish(target)
            assert(not tooltip.visible, "release on the team clears the purchased source card")
            local shop = app.view_model().shop
            assert(shop.team_size == 1 and shop.team_slots[1].empty and not shop.team_slots[5].empty
                and node("TeamFront/Team5/LvPill").visible and not node("TeamFront/Team1/LvPill").visible,
                "buying the first pet must preserve the highlighted fifth slot")
            assert(app.view_model().coach.step == 2 or app.view_model().coach.step == 3, "buying pet advances coach")
            tap("ShopFront/BtnCoachSkipHit")
            assert(not app.view_model().coach.active, "skip button dismisses coach cleanly")
            wait_for_feedback()
            assert(not toast.visible, "toast stays clean once coach is skipped and feedback expires")

            tap("ShopFront/BtnBattleHit")
            tap("Overlays/SettingsBody/ToggleSoundHit")
            tap("Overlays/SettingsBody/ToggleExtraHit")
            local longest = "乐呵呵的纸飞机"
            assert(semantic_text(node("Overlays/NamePreviewText")) == longest, "TeamName preview must show composed name: " .. tostring(node("Overlays/NamePreviewText").text))
            tap("Overlays/NameCommitHit")
            assert(node("BattleFront/PlayerTag").text:find(longest, 1, true))
            await_battle_controls(env, app)
            tap("BattleFront/BtnSkipHit")
            assert(node("Summary").text == "第 1 轮", "round settlement summary shows round badge")
            tap("SettlementFront/BtnNextRoundHit")
            assert(app.view_model().screen == "shop")
            assert(sign.text == "战斗", "shop FrontSign remains decorative 战斗 sign")
            env.OnDestroy()
        end)
        _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
        assert(ok, problem)
    end)
end

test("Turtle battle UI flies lethal knockbacks monotonically past full bbox and isolates UIDs", function()
    local saved_path = package.path
    package.path = "platform/?.lua;src/?.lua;" .. saved_path
    local old_color, old_enum = _G.Color, _G.Enum
    _G.Color = native_color
    _G.Enum = {ImageSource = {StaticReference = 1}, ImageType = {Stretch = 1, Basic = 2}}
    local ok, problem = pcall(function()
        local engine = require("autopets.turtle.engine")
        local catalog = require("autopets.turtle.catalog")
        local art = require("autopets.art_turtle")
        local petpedia = require("turtle_petpedia")
        local common = require("turtle_ui_common")
        local battle_ui = require("turtle_ui_battle")
        local ctrl_mod = require("turtle_battle_controller")
        local pet_index = petpedia.build_index(catalog, art)

        local function make_stage()
            local nodes = {}
            local function make_node(path)
                if not nodes[path] then
                    nodes[path] = {
                        x = 0, y = 0, w = 100, h = 100, sx = 1, sy = 1, sz = 1, rx = 0, ry = 0, rz = 0,
                        active = true, visible = false, imageColor = native_color(255, 255, 255, 255), text = "",
                        FindChild = function(_, name) return make_node(path .. "/" .. name) end,
                        GetChild = function(_, name) return make_node(path .. "/" .. name) end,
                        SetActive = function(self, v) self.active = v end,
                        SetVisible = function(self, v) self.visible = v end,
                        GetAnchoredPosition = function(self) return self.x, self.y end,
                        SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
                        SetSizeDelta = function(self, w, h) self.w, self.h = w, h end,
                        SetLocalScale = function(self, sx, sy, sz) self.sx, self.sy, self.sz = sx, sy, sz end,
                        SetLocalRotation = function(self, rx, ry, rz) self.rx, self.ry, self.rz = rx, ry, rz end,
                        SetImage = function() end,
                    }
                end
                return nodes[path]
            end
            return make_node("Stage"), make_node
        end

        -- A sparse opening uses physical cards, then changes slots without reallocating the portrait.
        do
            local stage, get_node = make_stage()
            local pool = common.new_portrait_pool(stage, art)
            local battle = engine.resolve({[5] = {id = "fish", uid = 41, attack = 4, health = 30}},
                {[4] = {id = "duck", uid = 52, attack = 3, health = 30}}, 18, catalog)
            local ctrl = ctrl_mod.new({speed = 1, pet_index = pet_index})
            assert(ctrl:load(battle.events))
            local function paint()
                battle_ui.render(stage, pool, {battle = ctrl:view_model(), hud = {lives = 5, max_lives = 5, wins = 0},
                    settings = {screen_shake = false}}, pet_index, 0, true)
            end
            local function card(slot) return get_node("Stage/TeamFront/Team" .. slot) end
            paint()
            local initial_hit = get_node("Stage/TeamFront/Team5/Hit")
            assert(card(5).visible and not card(1).visible and initial_hit.active
                and math.abs(card(5).x + initial_hit.x - common.COORDS.battle_player_x[5]) < 0.01,
                "sparse opening must mount the unit and its inspection hit region at slot 5")
            local fish_portrait = assert(pool.get_key("bu_player_41"))
            local advance
            for _, event in ipairs(battle.events) do
                if event.type == "advance" then advance = event; break end
            end
            assert(advance and advance.board.player[1].slot == 1)
            local shifted = false
            for _ = 1, 120 do
                ctrl:update(0.016)
                local frame = ctrl:view_model().frame
                if frame.cursorSeq == advance.seq then
                    paint()
                    assert(card(1).visible and not card(5).visible)
                    assert(pool.get_key("bu_player_41") == fish_portrait)
                    shifted = true
                    break
                end
            end
            assert(shifted, "replay must render the advance event before the first collision")
        end

        -- 1. Mutual lethal clash: continuous slot ownership, monotonic Group B 420ms flyout (435px/520deg), smooth alpha fade, clean retirement
        do
            local stage, get_node = make_stage()
            local pool = common.new_portrait_pool(stage, art)
            local b = engine.resolve({{id = "ant", attack = 3, health = 2}}, {{id = "fish", attack = 3, health = 2}}, 17, catalog)
            local ctrl = ctrl_mod.new({speed = 1, pet_index = pet_index})
            assert(ctrl:load(b.events))
            assert(ctrl.plan.tailMs == 220, "empty-board mutual draw must replace endFreeze with 220ms emptyTailMs")
            local p_slot, e_slot
            local prev_px, prev_ex, min_px, max_ex = nil, nil, 0, 0
            local max_p_rot, max_e_rot = 0, 0
            local p_first_alpha, p_last_alpha = nil, nil
            local p_seen_kb, e_seen_kb = false, false
            local p_retired, e_retired = false, false
            for _ = 1, 240 do
                ctrl:update(0.016)
                local bvm = ctrl:view_model()
                battle_ui.render(stage, pool, {battle = bvm, hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = false}}, pet_index, 0)
                local pk = pool.get_key("bu_player_1")
                local ek = pool.get_key("bu_enemy_2")
                if pk then
                    assert(not p_retired, "player portrait must not reappear after flyout retirement")
                    p_slot = p_slot or pk
                    assert(pk == p_slot, "player portrait must keep same PortraitPool slot across live -> ghost")
                    local sn = get_node("Stage/PortraitPool/" .. pk)
                    assert(sn.visible, "active player portrait slot must be visible")
                    local pose = bvm.frame.poses[1]
                    if pose and pose.knockback then
                        if p_seen_kb then assert(sn.x < prev_px, ("player slot x must move monotonically left: %f vs %f"):format(sn.x, prev_px)) end
                        p_seen_kb, prev_px = true, sn.x
                        if sn.x < min_px then min_px = sn.x end
                        if math.abs(sn.rz) > max_p_rot then max_p_rot = math.abs(sn.rz) end
                        local slot_data = pool.renderer.get_slot(pk)
                        p_first_alpha = p_first_alpha or slot_data.cur_layer_alpha
                        p_last_alpha = slot_data.cur_layer_alpha
                    end
                elseif p_seen_kb then
                    p_retired = true
                end
                if ek then
                    assert(not e_retired, "enemy portrait must not reappear after flyout retirement")
                    e_slot = e_slot or ek
                    assert(ek == e_slot, "enemy portrait must keep same PortraitPool slot across live -> ghost")
                    local sn = get_node("Stage/PortraitPool/" .. ek)
                    local pose = bvm.frame.poses[2]
                    if pose and pose.knockback then
                        if e_seen_kb then assert(sn.x > prev_ex, ("enemy slot x must move monotonically right: %f vs %f"):format(sn.x, prev_ex)) end
                        e_seen_kb, prev_ex = true, sn.x
                        if sn.x > max_ex then max_ex = sn.x end
                        if math.abs(sn.rz) > max_e_rot then max_e_rot = math.abs(sn.rz) end
                    end
                elseif e_seen_kb then
                    e_retired = true
                end
                if ctrl.finished then break end
            end
            assert(p_seen_kb and p_retired and min_px < -450 and max_p_rot > 400,
                ("player Group B flyout must travel left with ~520deg spin: min_x=%f rot=%f"):format(min_px, max_p_rot))
            assert(e_seen_kb and e_retired and max_ex > 450 and max_e_rot > 400,
                ("enemy Group B flyout must travel right with ~520deg spin: max_x=%f rot=%f"):format(max_ex, max_e_rot))
            assert(p_first_alpha and p_first_alpha >= 200 and p_last_alpha and p_last_alpha < p_first_alpha,
                ("player flyout must start opaque and fade cleanly: first=%s last=%s"):format(tostring(p_first_alpha), tostring(p_last_alpha)))
        end

        -- 2. Simultaneous 4+ AoE deaths: ALL 4 ghosts render simultaneously (no gc>=3 flicker, zero disappearance)
        do
            local stage, get_node = make_stage()
            local pool = common.new_portrait_pool(stage, art)
            local b = engine.resolve(
                {{id = "hedgehog", attack = 3, health = 2}, {id = "ant", attack = 2, health = 2}, {id = "duck", attack = 2, health = 2}},
                {{id = "fish", attack = 3, health = 2}, {id = "pig", attack = 2, health = 2}, {id = "beaver", attack = 2, health = 2}},
                17, catalog
            )
            local ctrl = ctrl_mod.new({speed = 1, pet_index = pet_index})
            assert(ctrl:load(b.events))
            local max_simultaneous_ghosts = 0
            local retired = {}
            for _ = 1, 450 do
                ctrl:update(0.016)
                local bvm = ctrl:view_model()
                battle_ui.render(stage, pool, {battle = bvm, hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = false}}, pet_index, 0)
                local active_ghost_slots = 0
                local seen_keys = {}
                for uid, old in pairs(bvm.frame.ghosts or {}) do
                    local gp = bvm.frame.poses and bvm.frame.poses[uid]
                    if gp and not gp.offscreen and (gp.alpha or 0) > 0.03 then
                        local tag = "bu_" .. old.side .. "_" .. tostring(uid)
                        local key = pool.get_key(tag)
                        assert(key, ("ghost uid %d must receive a PortraitPool slot without gc>=3 eviction"):format(uid))
                        assert(not seen_keys[key], "two simultaneous ghosts must not share a PortraitPool slot")
                        seen_keys[key] = true
                        local sn = get_node("Stage/PortraitPool/" .. key)
                        assert(sn.visible, "active ghost slot must be visible")
                        active_ghost_slots = active_ghost_slots + 1
                    end
                end
                if active_ghost_slots > max_simultaneous_ghosts then max_simultaneous_ghosts = active_ghost_slots end
                for _, kb in ipairs(ctrl.plan.knockbacks) do
                    local tag = "bu_" .. kb.side .. "_" .. tostring(kb.uid)
                    local key = pool.get_key(tag)
                    if key then
                        assert(not retired[kb.uid], ("uid %d flickered back after retirement"):format(kb.uid))
                    elseif ctrl.clock_ms > kb.launchMs + 20 then
                        retired[kb.uid] = true
                    end
                end
                if ctrl.finished then break end
            end
            assert(max_simultaneous_ghosts >= 4, ("expected >= 4 simultaneous AoE ghosts rendered at once, got %d"):format(max_simultaneous_ghosts))
        end

        -- 3. Same-slot summon UID isolation: dying Cricket flies left while newly summoned Zombie Cricket stays neutral at slot 1
        do
            local stage, get_node = make_stage()
            local pool = common.new_portrait_pool(stage, art)
            local b = engine.resolve({{id = "cricket", attack = 1, health = 2}}, {{id = "fish", attack = 3, health = 5}}, 17, catalog)
            local ctrl = ctrl_mod.new({speed = 1, pet_index = pet_index})
            assert(ctrl:load(b.events))
            local summon_c
            for _, c in ipairs(ctrl.plan.commits) do
                if c.event.type == "summon" and c.event.id == "zombie_cricket" then summon_c = c; break end
            end
            assert(summon_c, "expected zombie_cricket summon commit")
            local z_tag = "bu_player_" .. tostring(summon_c.event.uid)
            -- Advance in normal 16ms frames until right after summon starts while dying cricket uid=1 is STILL flying!
            while ctrl.clock_ms < summon_c.atMs + 10 do
                ctrl:update(0.016)
            end
            local bvm = ctrl:view_model()
            battle_ui.render(stage, pool, {battle = bvm, hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = false}}, pet_index, 0)
            local k_old = assert(pool.get_key("bu_player_1"), "dying cricket uid=1 must still be flying")
            local k_new = assert(pool.get_key(z_tag), "summoned zombie_cricket must have its own slot")
            assert(k_old ~= k_new, "summoned uid must never share or steal dying actor's PortraitPool slot")
            local n_old = get_node("Stage/PortraitPool/" .. k_old)
            local n_new = get_node("Stage/PortraitPool/" .. k_new)
            assert(n_old.x < -300 and math.abs(n_old.rz) > 200, ("dying cricket must be flying left with tumble spin: x=%f rz=%f"):format(n_old.x, n_old.rz))
            near(n_new.x, common.COORDS.battle_player_x[1])
            assert(math.abs(n_new.rz) <= 1, ("summoned zombie_cricket must not inherit spin: %f"):format(n_new.rz))
        end

        -- 4. Skip cleans all ghost slots & Long-frame at 3x still renders visible knockback & Replay repeats identically
        do
            local stage, get_node = make_stage()
            local pool = common.new_portrait_pool(stage, art)
            local b = engine.resolve({{id = "ant", attack = 3, health = 2}}, {{id = "fish", attack = 3, health = 2}}, 17, catalog)
            local ctrl = ctrl_mod.new({speed = 3, pet_index = pet_index})
            assert(ctrl:load(b.events))
            local launch_ms = ctrl.plan.knockbacks[1].launchMs
            while ctrl.clock_ms < launch_ms - 55 do ctrl:update(0.016) end
            ctrl:update(0.400) -- 400ms long frame at 3x (1200ms battle delta)
            local bvm = ctrl:view_model()
            battle_ui.render(stage, pool, {battle = bvm, hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = false}}, pet_index, 0)
            local k1 = assert(pool.get_key("bu_player_1"), "400ms long frame at 3x must visibly launch player knockback")
            assert(get_node("Stage/PortraitPool/" .. k1).visible)
            ctrl:skip_to_end()
            battle_ui.render(stage, pool, {battle = ctrl:view_model(), hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = false}}, pet_index, 0)
            assert(pool.get_key("bu_player_1") == nil and pool.get_key("bu_enemy_2") == nil, "skip_to_end must leave zero stuck ghost slots")
            -- Replay at 1x cleanly replays knockback
            ctrl:restart(1)
            while ctrl.clock_ms < launch_ms + 180 do ctrl:update(0.016) end
            battle_ui.render(stage, pool, {battle = ctrl:view_model(), hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = false}}, pet_index, 0)
            local rk1 = assert(pool.get_key("bu_player_1"), "replay must render player knockback again")
            assert(get_node("Stage/PortraitPool/" .. rk1).x < -200, "replayed player must fly left")
        end

        -- 5. A5.1 + A5.2 + WS3 + O1: zero empty-stage SkillGlow1/2, truthful EventText, lunge ProjTrail, rotated projectiles, shield VFX, sound_cues, reduce_flash
        do
            -- 5a. Vanilla mutual KO (fish 3/2 vs pig 3/2) & no-target faint (ant 2/2 vs ant 2/2)
            for _, matchup in ipairs({
                {{{id = "fish", attack = 3, health = 2}}, {{id = "pig", attack = 3, health = 2}}, "vanilla"},
                {{{id = "ant", attack = 2, health = 2}}, {{id = "ant", attack = 2, health = 2}}, "no_target_ant"},
            }) do
                local stage, get_node = make_stage()
                local pool = common.new_portrait_pool(stage, art)
                local b = engine.resolve(matchup[1], matchup[2], 17, catalog)
                local ctrl = ctrl_mod.new({speed = 1, pet_index = pet_index})
                assert(ctrl:load(b.events))
                local saw_lunge_trail = false
                for _ = 1, 220 do
                    ctrl:update(0.016)
                    local bvm = ctrl:view_model()
                    battle_ui.render(stage, pool, {battle = bvm, hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = true}}, pet_index, 0)
                    assert(not get_node("Stage/BattleFront/SkillGlow1").visible, matchup[3] .. ": SkillGlow1 must NEVER show on empty-stage/no-op KO")
                    assert(not get_node("Stage/BattleFront/SkillGlow2").visible, matchup[3] .. ": SkillGlow2 must NEVER show on empty-stage/no-op KO")
                    local banner = get_node("Stage/BattleFront/EventText").text or ""
                    assert(not banner:find("触发亡语效果", 1, true), matchup[3] .. ": banner must not falsely claim faint trigger: " .. banner)
                    assert(not banner:find("触发连击效果", 1, true), matchup[3] .. ": banner must not falsely claim knockout trigger: " .. banner)
                    for _, c in ipairs(bvm.sound_cues or {}) do
                        assert(c.soundKey ~= "skill", matchup[3] .. ": sound_cues must emit ZERO ghost skill cues")
                    end
                    if get_node("Stage/BattleFront/ProjTrail").visible and not get_node("Stage/BattleFront/ProjCore").visible then
                        saw_lunge_trail = true
                    end
                    if ctrl.finished then break end
                end
                assert(saw_lunge_trail, matchup[3] .. ": melee lunge must visibly render ProjTrail")
            end

            -- 5b. Ranged snipe directional rotZ on ProjCore & ProjTrail
            do
                local stage, get_node = make_stage()
                local pool = common.new_portrait_pool(stage, art)
                local b = engine.resolve({{id = "mosquito", attack = 2, health = 2}}, {{id = "fish", attack = 2, health = 5}}, 17, catalog)
                local ctrl = ctrl_mod.new({speed = 1, pet_index = pet_index})
                assert(ctrl:load(b.events))
                local saw_up_rot, saw_down_rot = false, false
                for _ = 1, 200 do
                    ctrl:update(0.016)
                    local bvm = ctrl:view_model()
                    battle_ui.render(stage, pool, {battle = bvm, hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = true}}, pet_index, 0)
                    local pc = get_node("Stage/BattleFront/ProjCore")
                    if pc.visible then
                        if pc.rz > 10 then saw_up_rot = true end
                        if pc.rz < -10 then saw_down_rot = true end
                    end
                    if ctrl.finished then break end
                end
                assert(saw_up_rot and saw_down_rot, "snipe projectile must apply ascending and descending directional rotZ to ProjCore")
            end

            -- 5c. Melon shield block/shatter VFX + complementary sound_cues + reduce_flash attenuation
            do
                local stage, get_node = make_stage()
                local pool = common.new_portrait_pool(stage, art)
                local b = engine.resolve({{id = "fish", attack = 5, health = 10}}, {{id = "pig", attack = 3, health = 10, perk = "melon"}}, 17, catalog)
                local ctrl_normal = ctrl_mod.new({speed = 1, pet_index = pet_index, screen_shake = true, reduce_flash = false})
                local ctrl_rf = ctrl_mod.new({speed = 1, pet_index = pet_index, screen_shake = true, reduce_flash = true})
                assert(ctrl_normal:load(b.events))
                assert(ctrl_rf:load(b.events))
                local saw_shield_glow, saw_shards, saw_multi_cues = false, false, false
                local norm_imp_alpha, rf_imp_alpha = 0, 0
                for _ = 1, 200 do
                    ctrl_normal:update(0.016)
                    ctrl_rf:update(0.016)
                    local vm_n, vm_r = ctrl_normal:view_model(), ctrl_rf:view_model()
                    if #(vm_n.sound_cues or {}) >= 2 then saw_multi_cues = true end
                    battle_ui.render(stage, pool, {battle = vm_n, hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = true, reduce_flash = false}}, pet_index, 0)
                    if get_node("Stage/BattleFront/SkillGlow1").visible then saw_shield_glow = true end
                    if get_node("Stage/BattleFront/Dust1").visible then saw_shards = true end
                    local imp_in = get_node("Stage/BattleFront/ImpactInner")
                    if imp_in.visible then
                        local _, _, _, a = native_color.ToRGBA(imp_in.imageColor)
                        if a > norm_imp_alpha then norm_imp_alpha = a end
                    end
                    battle_ui.render(stage, pool, {battle = vm_r, hud = {lives = 5, max_lives = 5, wins = 0}, settings = {screen_shake = true, reduce_flash = true}}, pet_index, 0)
                    if imp_in.visible then
                        local _, _, _, a = native_color.ToRGBA(imp_in.imageColor)
                        if a > rf_imp_alpha then rf_imp_alpha = a end
                    end
                    if ctrl_normal.finished then break end
                end
                assert(saw_shield_glow and saw_shards, "Melon hit must render shield glow and shatter shards in BattleFront")
                assert(saw_multi_cues, "Melon hit must expose complementary cues in vm.sound_cues")
                assert(norm_imp_alpha > 0 and rf_imp_alpha > 0 and rf_imp_alpha < norm_imp_alpha,
                    ("reduce_flash must attenuate ImpactInner alpha: normal=%d rf=%d"):format(norm_imp_alpha, rf_imp_alpha))
            end
        end
    end)
    package.path = saved_path
    _G.Color, _G.Enum = old_color, old_enum
    assert(ok, problem)
end)

test("WS2+WS3+WS4 turtle_ui wiring: final-frame battle cues, 2-voice shop batch, champion & 3x BGM stability", function()
    local env, node, _, _, audio, _, requests, _, _, _, app_ref = host("platform/turtle_ui.lua", "")
    local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    local ok, err = pcall(function()
        local audio_catalog = require("autopets.audio_catalog")
        local function press(path)
            local h = node(path)
            assert(type(h.click) == "function", "missing click binding on " .. path)
            h.click({touchId = 1})
        end
        local function bgm_tracks()
            local out = {}
            for i = 1, #requests do
                if requests[i].signal == "AP_AudioBgm" then
                    out[#out + 1] = {enabled = requests[i][1], track = requests[i][2]}
                end
            end
            return out
        end
        local function has_audio_id(from_idx, sid)
            for i = from_idx, #audio do
                if audio[i] == sid then return true end
            end
            return false
        end

        env.OnStart()
        local client = app_ref().raw
        -- Lobby starts on default BGM track 0
        local t0 = bgm_tracks()
        assert(#t0 >= 1 and t0[#t0].enabled == true and t0[#t0].track == 0, "lobby must start on BGM track 0")

        -- 1. Shop complementary 2-voice batching (merge + level_up in one refresh)
        press("Stage/LobbyFront/BtnArenaHit")
        local before_shop = #audio + 1
        client.shop_ctrl:emit_feedback({kind = "merge", soundKey = "merge", target_slot = 1})
        client.shop_ctrl:emit_feedback({kind = "level_up", soundKey = "level_up", target_slot = 1})
        env.OnDisable()
        env.OnEnable() -- A shop lifecycle resume drains the two queued feedback cues in one projection.
        assert(has_audio_id(before_shop, audio_catalog.SOUND_IDS.level_up), "shop batch must play level_up")
        assert(has_audio_id(before_shop, audio_catalog.SOUND_IDS.merge), "shop batch must coexist merge on voice 2")

        -- 2. Battle at 3x speed keeps current BGM track 0 stable (no frantic track switch to 1)
        app_ref().update_settings({default_speed = 3})
        press("Stage/OfferFront/Offer1/Hit")
        press("Stage/TeamFront/Team1/Hit")
        press("Stage/ShopFront/BtnBattleHit")
        if app_ref().team_name_picker() then
            press("Stage/Overlays/SettingsBody/ToggleSoundHit")
            press("Stage/Overlays/SettingsBody/ToggleShakeHit")
            press("Stage/Overlays/NameCommitHit")
        end
        assert(client.screen == "battle" and client.battle_ctrl.speed == 3, "must enter battle at 3x speed")
        local t3x = bgm_tracks()
        assert(t3x[#t3x].track == 0, "3x battle must keep BGM stable on track 0 instead of switching to track 1")

        -- 3. Dropping speed from 3x -> 1x switches battle BGM to track 1
        await_battle_controls(env, app_ref())
        press("Stage/BattleFront/BtnSpeedHit")
        assert(client.battle_ctrl.speed == 1, "speed button must wrap 3x -> 1x")
        local t1x = bgm_tracks()
        assert(t1x[#t1x].track == 1, "1x battle must switch BGM to battle track 1")

        -- 4. Single-tick final-frame transition (battle -> settlement) MUST NOT drop result cue
        local before_end = #audio + 1
        env.OnUpdate(12.0) -- jumps across entire battle + tail -> transitions to settlement in one tick
        assert(client.screen == "settlement", "large dt must complete battle and enter settlement")
        local outcome = client.last_settlement and client.last_settlement.outcome
        local expected_key = outcome == "win" and "victory" or (outcome == "loss" and "defeat" or "draw")
        assert(has_audio_id(before_end, audio_catalog.SOUND_IDS[expected_key]),
            "final-frame battle->settlement transition must NEVER drop result cue: " .. tostring(expected_key))

        -- 5. Champion settlement (10-win victory) plays champion stinger (50918) and switches BGM to track 2
        client.session.run.wins = 10
        client.session.run.phase = "ended"
        app_ref().replay_battle()
        assert(client.screen == "battle")
        local before_champ = #audio + 1
        env.OnUpdate(12.0)
        assert(client.screen == "settlement" and client.last_settlement.victory == true, "must enter champion settlement")
        assert(has_audio_id(before_champ, audio_catalog.SOUND_IDS.champion),
            "champion settlement transition must play champion stinger (50918)")
        local tc = bgm_tracks()
        assert(tc[#tc].track == 2, "champion settlement must switch BGM to track 2 (10152)")
        env.OnDestroy()
    end)
    _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
    assert(ok, err)
end)

test("Turtle retries a rejected Arena achievement after leaving settlement", function()
    local env, node, _, _, _, _, requests, _, _, _, app_ref = host("platform/turtle_ui.lua", "")
    local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
    _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
    local achievements = assert(package.loaded.turtle_achievements)
    local original_new, champion_attempts = achievements.new, 0
    achievements.new = function(opts)
        local emit = opts.emit
        opts.emit = function(slot, def)
            if slot == 4 then champion_attempts = champion_attempts + 1 end
            return emit(slot, def)
        end
        return original_new(opts)
    end
    local ok, err = pcall(function()
        local function press(path)
            assert(node("Stage/" .. path).click)({touchId = 1})
        end
        local function champion_signals()
            local count = 0
            for _, request in ipairs(requests) do
                if request.signal == "AP_AchievementUnlock" and request[1] == 4 then count = count + 1 end
            end
            return count
        end

        env.OnStart()
        achievements.new = original_new
        press("LobbyFront/BtnArenaHit")
        local app = assert(app_ref())
        assert(app.buy_pet(1))
        -- Seed the last win of a run and use the real battle-to-settlement UI path.
        local run = app.raw.session.run
        run.wins = 9
        run.opponent = {}
        assert(app.submit_turn())
        assert(run.battle.outcome == "win", "fixture must win the final battle")

        local server_signal = env.game.ServerSignal
        env.game.ServerSignal = nil -- send_solo_achievement explicitly returns false.
        press("BattleFront/BtnSkipHit")
        assert(app.raw.screen == "settlement" and app.raw.last_settlement.victory == true)
        assert(champion_attempts == 1 and champion_signals() == 0, "first attempt must be immediate")
        for _ = 1, 4 do env.OnEnable() end
        env.OnUpdate(0.5)
        for _ = 1, 4 do env.OnEnable() end
        assert(champion_attempts == 1, "eight refreshes and an early update must stay at one attempt, got "
            .. champion_attempts)

        press("SettlementFront/BtnToLobbyHit")
        press("Overlays/BtnConfirmHit")
        assert(app.raw.screen == "lobby")
        press("LobbyFront/BtnArenaHit")
        assert(app.raw.screen == "shop" and app.view_model().settlement == nil)
        assert(app.raw.session.run.wins == 0 and champion_signals() == 0)

        env.OnUpdate(0.5)
        assert(champion_attempts == 2 and champion_signals() == 0, "only one retry after a full second")
        env.game.ServerSignal = server_signal
        for _ = 1, 4 do env.OnEnable() end
        env.OnUpdate(0.5)
        assert(champion_attempts == 2, "recovery must respect the same retry deadline")
        env.OnUpdate(0.5)
        assert(champion_attempts == 3 and champion_signals() == 1, "the previously earned champion slot must send after recovery")
        env.OnUpdate(2)
        env.OnEnable()
        assert(champion_attempts == 3 and champion_signals() == 1, "a successful retry must not send again")
        env.OnDestroy()
    end)
    achievements.new = original_new
    _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
    assert(ok, err)
end)

test("Turtle achievement emitter exceptions do not block higher slots", function()
    local achievements = dofile("platform/turtle_achievements.lua")
    local attempts, errors = {}, {}
    local ticker = achievements.new({
        emit = function(slot)
            attempts[#attempts + 1] = slot
            if slot == 1 then error("first clash transport failure") end
            -- Returning nil remains a successful dispatch.
        end,
        on_emit_error = function(slot, err)
            errors[#errors + 1] = slot
            assert(err:find("first clash transport failure", 1, true))
        end,
    })
    local emitted = ticker.evaluate({
        screen = "shop", mode = "arena", completed_battles = 1, team = {{level = 3}},
    }, 0)
    assert(#emitted == 1 and emitted[1] == 2, "higher slot must dispatch in the same evaluation")
    assert(table.concat(attempts, ",") == "1,2" and #errors == 1 and errors[1] == 1)
    assert(not ticker.is_unlocked(1) and ticker.is_unlocked(2))
    ticker.retry_pending(0.5)
    assert(#attempts == 2, "exception uses the same cooldown as explicit false")
    ticker.retry_pending(1)
    assert(table.concat(attempts, ",") == "1,2,1" and #errors == 2, "only the failed slot should retry")
end)

for _, scenario in ipairs({"exit first", "restart first", "false", "prepare throws", "send throws before queue", "send throws after queue"}) do
    test("Turtle solo terminal exit: " .. scenario, function()
        local env, node, _, _, _, _, requests, _, _, _, app_ref = host("platform/turtle_ui.lua", "")
        local old_color, old_enum, old_game = _G.Color, _G.Enum, _G.game
        _G.Color, _G.Enum, _G.game = env.Color, env.Enum, env.game
        local ok, err = pcall(function()
            local function click(path)
                return assert(node("Stage/" .. path).click, path)
            end
            local function press(path)
                click(path)({touchId = 1})
            end
            local function exits()
                local result = {}
                for _, request in ipairs(requests) do
                    if request.signal == "AP_StageExit" then result[#result + 1] = request end
                end
                return result
            end
            env.OnStart()
            press("LobbyFront/BtnArenaHit")
            local app = app_ref()
            assert(app.buy_pet(1))
            local terminal = app.raw.session
            terminal.run.wins, terminal.run.opponent = 9, {}
            assert(app.submit_turn())
            assert(terminal.run.battle.outcome == "win")
            press("BattleFront/BtnSkipHit")
            assert(app.raw.last_settlement.ended and app.raw.last_settlement.victory)
            assert(app.exit_qualification().outcome_code == 1 and #exits() == 0,
                "terminal outcome qualifies before the user submits a stage exit")

            local restart = click("SettlementFront/BtnNextRoundHit")
            press("SettlementFront/BtnToLobbyHit")
            press("Overlays/BtnConfirmHit")
            press("LobbyFront/BtnExitHit")
            local confirm = click("Overlays/BtnConfirmHit")
            if scenario == "exit first" then
                confirm({touchId = 1})
                restart({touchId = 1})
                press("LobbyFront/BtnArenaHit")
                assert(app.raw.session == terminal, "a pending terminal stage exit must prevent a new run")
                confirm({touchId = 1})
                press("LobbyFront/BtnExitHit")
                local repeat_confirm = node("Stage/Overlays/BtnConfirmHit").click
                if repeat_confirm then repeat_confirm({touchId = 1}) end
                local sent = exits()
                assert(#sent == 1 and sent[1][1] == 1 and sent[1][2] == true and sent[1][3] == 10,
                    "the terminal exit must send the winning payload exactly once")
            elseif scenario == "restart first" then
                press("Overlays/BtnCloseHit")
                press("LobbyFront/BtnArenaHit")
                local fresh = app.raw.session
                assert(fresh ~= terminal and app.raw.screen == "shop")
                confirm({touchId = 1})
                restart({touchId = 1})
                assert(app.raw.session == fresh and app.raw.last_settlement == nil and fresh.run.wins == 0,
                    "late callbacks from the old terminal must keep the new run")
                assert(#exits() == 0, "a stale confirmation must not submit a stage exit")
            else
                local original_signal = env.game.ServerSignal
                local fault, attempts = scenario, 0
                env.game.ServerSignal = function(name)
                    local signal = original_signal(name)
                    if name ~= "AP_StageExit" then return signal end
                    if fault == "prepare throws" then error("cannot construct exit signal") end
                    local enqueue = signal.SendSignal
                    signal.SendSignal = function(self)
                        attempts = attempts + 1
                        if fault == "false" then return false end
                        if fault == "send throws before queue" then error("throw before queue") end
                        enqueue(self)
                        if fault == "send throws after queue" then error("throw after queue") end
                    end
                    return signal
                end

                confirm({touchId = 1})
                local queued = scenario == "send throws after queue" and 1 or 0
                local uncertain = scenario == "send throws before queue" or queued == 1
                local initial_attempts = scenario == "prepare throws" and 0 or 1
                assert(#exits() == queued and attempts == initial_attempts)
                env.OnUpdate(120)
                env.OnEnable()
                local exit_hit = node("Stage/LobbyFront/BtnExitHit")
                local arena_hit = node("Stage/LobbyFront/BtnArenaHit")
                assert(exit_hit.active and exit_hit.visible, "exit must stay available for manual retry")
                assert(arena_hit.active == not uncertain, "only uncertain delivery should block a new run")
                press("LobbyFront/BtnExitHit")
                local cancelled = click("Overlays/BtnConfirmHit")
                press("Overlays/BtnCloseHit")
                cancelled({touchId = 1})
                assert(attempts == initial_attempts and #exits() == queued, "cancel must not send")
                assert(app.raw.session == terminal and exit_hit.active, "cancel must preserve the exit entry")

                if uncertain then
                    press("LobbyFront/BtnArenaHit")
                    assert(app.raw.session == terminal, "uncertain delivery must prevent restart")
                    terminal.run.wins = 3 -- The retry must retain the original result, even if state changes.
                    fault = "false"
                    press("LobbyFront/BtnExitHit")
                    press("Overlays/BtnConfirmHit")
                    assert(not arena_hit.active and exit_hit.active,
                        "later explicit failure must preserve the earlier uncertain result")
                end
                fault = nil
                press("LobbyFront/BtnExitHit")
                press("Overlays/BtnConfirmHit")
                local sent = exits()
                assert(#sent == queued + 1)
                for _, request in ipairs(sent) do
                    assert(request[1] == 1 and request[2] == true and request[3] == 10 and request[4] == 1 and request[5] == 1,
                        "every dispatch must use the original terminal payload")
                end
                assert(not arena_hit.active and not exit_hit.active, "normal dispatch must block restart and repeat sends")
            end
            env.OnDestroy()
        end)
        _G.Color, _G.Enum, _G.game = old_color, old_enum, old_game
        assert(ok, err)
    end)
end

assert(not failed, "native juice runtime checks failed")
print("Native juice runtime passed")
