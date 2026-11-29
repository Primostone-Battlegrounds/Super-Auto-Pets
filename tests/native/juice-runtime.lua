package.path = "src/?.lua;" .. package.path
package.preload["autopets.shop_input"] = function() return dofile("platform/shop-input.lua") end

local data = require("autopets.data")
local battle = require("autopets.battle")
local juice = require("autopets.juice")
local run = require("autopets.run")
local function near(actual, expected)
    assert(math.abs(actual - expected) < 1e-6, ("expected %.6f, got %.6f"):format(expected, actual))
end

local function host(file, prefix)
    local ui, handlers, audio, requests = {}, {}, {}, {}
    local active, register_counts = nil, {}
    local function node(path)
        if not ui[path] then
            ui[path] = {
                alive = true, x = 0, y = 27, w = 100, h = 100, active = true, children = {},
                FindChild = function(_, name) return node(path .. "/" .. name) end,
                GetChild = function(_, name) return node(path .. "/" .. name) end,
                GetChildren = function(self) return self.children end,
                SetActive = function(self, value) self.active = value end,
                SetVisible = function() end,
                GetAnchoredPosition = function(self) return self.x, self.y end,
                GetSizeDelta = function(self) return self.w, self.h end,
                SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
                SetSizeDelta = function(self, w, h) self.w, self.h = w, h end,
                GetSiblingIndex = function(self) return self.sibling or 1 end,
                SetSiblingIndex = function(self, idx) self.sibling = idx end,
                SetAsLastSibling = function(self) self.sibling = 99 end,
                SetImage = function() end,
                AddCursorEventListener = function(self, event, click) self[event] = click end,
                RemoveCursorEventListener = function(self, event) self[event] = nil end,
                AddKeyEventListener = function() end,
                RemoveKeyEventListener = function() end,
            }
        end
        return ui[path]
    end
    local env = setmetatable({
        native_catalog = data, portrait_layers = 16, formal_room_ui = true,
        set_visual_plates = function() end, Color = function(...) return {...} end,
        Enum = {CursorEventType = {CursorClick = "click", CursorDown = "down", CursorBeginDrag = "begin",
            CursorDrag = "drag", CursorEndDrag = "finish"}, KeyEventType = {},
            ImageSource = {StaticReference = 1}, ImageType = {Stretch = 1, Basic = 2}},
        standings = {bind = function() return function() end end},
        pets = data.pets, foods = data.foods,
        bind_online_badges = function() end,
        script = {
            object = {FindChild = function(_, path) return node(path) end, GetChild = function(_, path) return node(path) end},
            EnableUpdate = function() end, GetParam = function() return 7 end,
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
                assert(not active, "PlayAudio2D must stop the previous instance first")
                audio[#audio + 1] = id
                active = #audio
                return active
            end,
            StopAudio = function(handle)
                assert(active == handle, "StopAudio must address the active instance")
                active = nil
            end,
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
    env.require = function(name)
        if name == "autopets.native_portrait" then return assert(loadfile("platform/native_portrait.lua", "t", env))() end
        if name == "autopets.shop_input" then return assert(loadfile("platform/shop-input.lua", "t", env))() end
        return require(name)
    end
    assert(loadfile(file, "t", env))()
    return env, function(path) return node(prefix .. path) end, function(path)
        local hit, event = node(prefix .. path .. "/Hit"), {touchId = 1}
        if hit.down then hit.down(event) end
        hit.click(event)
    end,
        function(name, values) assert(handlers[name], "missing handler: " .. name)(name, values) end,
        audio, function() return active end, requests, handlers, register_counts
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

local function room(left_id, right_id, seat)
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
    env.OnStart(nil, {view = function() end, replay = function() end})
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
        local pose = juice.sample(plan, at).poses[actor.uid]
        near(picture.x - origin, side == "player" and pose.dx or -pose.dx)
        near(picture.y - origin_y, pose.dy)
        t = at
    end
end

local failed = false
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
    assert(audio[#audio] == 50931, "a left-side win is defeat for the right seat")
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
    assert(active() and audio[#audio] == 50937, "expected the opening skill transient")
    env.OnUpdate(0.002)
    assert(active() and audio[#audio] == 51044, "guard must win the update's arbitration")
    env.OnUpdate((result.atMs - guard.atMs) / 1000)
    assert(active() and audio[#audio] == 50915, "victory must replace the guard instance")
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
    assert(t > 0 and audio[#audio] == 50936 and active(), "standalone damage must play hurt")
    for _, cue in ipairs(plan.sounds) do
        if cue.soundKey == "impact" then env.OnUpdate((cue.atMs + 1 - t) / 1000); break end
    end
    assert(#audio == 2 and audio[#audio] == 50936 and active(), "impact must supply the paired hurt transient once")
    env.OnDestroy()
    assert(not active(), "room teardown must stop replay audio")
end)

test("room plays reroll once after authority confirms it", function()
    local env, _, click, receive, audio, active, requests = host("platform/m3_room_ui.lua", "Match/")
    env.OnStart()
    local stock = {1, 1, 10, 0, 0, 2, 1, 2, 3, 1, 2}
    for i = #stock + 1, 41 do stock[i] = 0 end
    local function view(revision, sequence, ack)
        receive("AP_RoomView", {revision, 2, 1, 1, sequence, 2, 0, false, {5,5,5,5,5,5,5,5},
            {0,0,0,0,0,0,0,0}, {2,1,4,3,6,5,8,7}, {0,0,0,0,0,0,0,0}, stock, ack, 10})
    end
    view(1, 1, 0)
    click("Shop/Reroll")
    assert(requests[#requests][1] == 10 and not active(), "requests are silent before confirmation")
    view(2, 2, requests[#requests][7])
    assert(audio[1] == 50929 and active(), "confirmed reroll must play its native hook")
    view(2, 2, requests[#requests][7])
    assert(#audio == 1)
    env.OnDisable()
    assert(not active(), "room OnDisable must stop audio")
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

assert(not failed, "native juice runtime checks failed")
print("Native juice runtime passed")
