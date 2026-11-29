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
    local active
    local function node(path)
        if not ui[path] then
            ui[path] = {
                alive = true, x = 0, y = 27, active = true, children = {},
                FindChild = function(_, name) return node(path .. "/" .. name) end,
                GetChild = function(_, name) return node(path .. "/" .. name) end,
                GetChildren = function(self) return self.children end,
                SetActive = function(self, value) self.active = value end,
                SetVisible = function() end,
                GetAnchoredPosition = function(self) return self.x, self.y end,
                GetSizeDelta = function() return 100, 100 end,
                SetAnchoredPosition = function(self, x, y) self.x, self.y = x, y end,
                SetSizeDelta = function() end,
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
            ImageSource = {StaticReference = 1}, ImageType = {Stretch = 1}},
        standings = {bind = function() return function() end end},
        pets = data.pets, foods = data.foods,
        bind_online_badges = function() end,
        script = {
            object = {FindChild = function(_, path) return node(path) end, GetChild = function(_, path) return node(path) end},
            EnableUpdate = function() end, GetParam = function() return 7 end,
            RegisterServerSignalHandler = function(_, key, callback) handlers[key] = callback end,
            UnregisterServerSignalHandler = function(_, key) handlers[key] = nil end,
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
            ServerSignal = function()
                local values = {}
                return {AddInt = function(_, v) values[#values + 1] = v end,
                    SendSignal = function() requests[#requests + 1] = values end}
            end,
        },
        print = function() end,
    }, {__index = _G})
    env.require = function(name)
        if name == "autopets.native_portrait" then return assert(loadfile("platform/native_portrait.lua", "t", env))() end
        return require(name)
    end
    assert(loadfile(file, "t", env))()
    return env, function(path) return node(prefix .. path) end, function(path)
        local hit, event = node(prefix .. path .. "/Hit"), {touchId = 1}
        if hit.down then hit.down(event) end
        hit.click(event)
    end,
        function(name, values) handlers[name](name, values) end, audio, function() return active end, requests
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

assert(not failed, "native juice runtime checks failed")
print("Native juice runtime passed")
