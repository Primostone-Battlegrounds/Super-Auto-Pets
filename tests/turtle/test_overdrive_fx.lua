package.path = "./src/?.lua;./platform/?.lua;" .. package.path

local controller = require("turtle_battle_controller")
local engine = require("autopets.turtle.engine")
local juice = require("autopets.juice")

-- Real event boundaries share timestamps with the next cast, summon and result.
local battle = engine.resolve(
    {{uid = 1, id = "mosquito", attack = 2, health = 7}},
    {{uid = 2, id = "cricket", attack = 3, health = 2}}, 17, require("autopets.turtle.catalog"))
local function manual(speed, dt)
    local ctrl = controller.new({speed = speed})
    assert(ctrl:load(battle.events))
    ctrl:set_paused(true)
    ctrl:set_auto_play(false)
    local heard = {}
    for i, event in ipairs(ctrl.plan.event_boundaries) do
        assert(not ctrl:toggle_pause())
        for _ = 1, 500 do
            ctrl:update(dt)
            for _, sound in ipairs(ctrl.pending_sounds) do
                assert(sound.seq >= event.startSeq and sound.seq <= event.endSeq,
                    ("event %s played %s at seq %d"):format(event.kind, sound.soundKey, sound.seq))
                heard[sound.soundKey] = (heard[sound.soundKey] or 0) + 1
            end
            if ctrl.paused then break end
        end
        local vm = ctrl:view_model()
        assert(vm.paused and vm.elapsed_ms == event.endMs and vm.event_index == i)
        assert(vm.cursor_seq == event.endSeq and vm.commit_index == event.commitIndex)
        assert(vm.frame.board == ctrl.plan.commits[event.commitIndex].board)
        assert((vm.frame.result ~= nil) == (event.kind == "result"))
        assert(not ctrl.player.has_active_knockbacks())
    end
    assert(heard.skill == 1 and heard.summon == 1 and heard.victory == 1)
end

for _, speed in ipairs({1, 2, 3}) do
    manual(speed, 1 / 60)
    manual(speed, 0.4)
end

-- Seeking to the start boundary defers the first skill sound until resume.
local ctrl = controller.new()
assert(ctrl:load(battle.events))
ctrl:update(1)
assert(ctrl:view_model().ability_card)
ctrl:rewind_event()
assert(ctrl.frame.cursorSeq == 1 and not ctrl:view_model().ability_card)
ctrl:set_paused(false)
ctrl:update(0.016)
assert(ctrl.pending_sound and ctrl.pending_sound.soundKey == "skill")
assert(ctrl:view_model().ability_card)
ctrl:skip_to_end()
assert(ctrl.frame.result and not ctrl:view_model().ability_card)

-- A fresh KO exactly at the next event start must not animate while held.
local pet = {uid = 1, id = "fish", attack = 1, health = 1}
local board = {player = {pet}, enemy = {}}
local pl = juice.player(juice.compile({
    {type = "start", board = board},
    {type = "faint", uid = 1, board = {player = {}, enemy = {}}},
}, nil, {pace = "comfortable"}))
pl.set_stop_at_current_event_end()
local still = pl.update(0.94)
assert(pl.is_paused() and not pl.has_active_knockbacks())
assert(still.board == board and not still.poses[1].knockback)
pl.step_event_play()
assert(pl.update(0.016).poses[1].knockback and pl.has_active_knockbacks())

-- Measure timeline reads rather than machine-dependent elapsed CPU time.
local long = {{type = "start", board = board}}
for i = 1, 256 do long[#long + 1] = {type = "buff", uid = 1, delta_attack = 1} end
local plan = juice.compile(long, nil, {pace = "comfortable"})
local reads = {}
for _, key in ipairs({"beats", "commits", "event_boundaries"}) do
    local rows = plan[key]
    reads[key] = 0
    plan[key] = setmetatable({}, {
        __len = function() return #rows end,
        __index = function(_, i)
            reads[key] = reads[key] + 1
            return rows[i]
        end,
    })
end
local player = juice.player(plan)
player.update((plan.endMs - 100) / 1000)
for k in pairs(reads) do reads[k] = 0 end
assert(player.update(0.016).cursorSeq == #long)
assert(player.current_event_index() == #long - 1)
print(("Battle sample, %d events: %d commit, %d beat, %d boundary reads")
    :format(#long, reads.commits, reads.beats, reads.event_boundaries))
for k, n in pairs(reads) do assert(n <= 24, "timeline scan " .. k .. ": " .. n) end
print("battle step, sound and sample regressions passed")
