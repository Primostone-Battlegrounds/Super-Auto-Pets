package.path = "./src/?.lua;" .. package.path

local juice = require("autopets.juice")
local turtle = require("autopets.turtle.engine")
local legacy = require("autopets.battle")

local function eq(actual, expected)
    assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function near(actual, expected)
    assert(math.abs(actual - expected) < 1e-8, ("expected %.8f, got %.8f"):format(expected, actual))
end

local function same(actual, expected)
    if type(expected) ~= "table" then return eq(actual, expected) end
    for key, value in pairs(expected) do same(actual[key], value) end
    for key in pairs(actual) do assert(expected[key] ~= nil, tostring(key)) end
end

local function pet(id, uid, hp, perk)
    return {id = id, uid = uid, attack = 3, health = hp or 10, perk = perk}
end

local function board(hp, enemy_hp)
    return {player = {pet("ant", 1, hp)}, enemy = {pet("fish", 2, enemy_hp)}}
end

local function compile(events, opening)
    return juice.compile(events, opening or board())
end

local function damage(uid, source, loss, absorbed, snapshot)
    return {type = "damage", uid = uid, source_uid = source, health_loss = loss, absorbed = absorbed,
        board = snapshot, strike = 1}
end

local function attack(uid, target)
    return {type = "attack", uid = uid, target_uid = target, strike = 1}
end

local battle = turtle.resolve({pet("ant", 1, 2, "honey"), pet("fish", 3, 9)}, {pet("pig", 2, 8)}, 17)
local plan = compile(battle.events, battle.events[1].board)
eq(plan.endSeq, #battle.events)
local function final(frame)
    eq(frame.cursorSeq, plan.endSeq)
    same(frame.board, battle.remaining)
    eq(frame.result.outcome, battle.outcome)
end

for speed = 1, 3 do
    local player = juice.player(plan)
    player.set_speed(speed)
    eq(player.update(0.11).cursorSeq, speed == 3 and 3 or 1)
    player.toggle_pause()
    local paused = player.update(1)
    eq(paused.cursorSeq, speed == 3 and 3 or 1)
    eq(player.active_sound(), nil)
    player.toggle_pause()
    for _ = 1, math.ceil(plan.endMs / (37 * speed)) do player.update(0.037) end
    final(player.update(0))
    eq(player.restart().cursorSeq, 0)
    eq(player.update(0.11).cursorSeq, 1)
    final(player.skip_to_end())
end

local player = juice.player(plan)
for seq, event in ipairs(battle.events) do
    local frame = player.step_next()
    eq(frame.cursorSeq, seq)
    if event.board then same(frame.board, event.board) end
    eq(player.active_sound(), nil)
end
final(player.update(1))
for seq = plan.endSeq - 1, 0, -1 do eq(player.step_prev().cursorSeq, seq) end
player.toggle_pause()
for _ = 1, math.ceil(plan.endMs / 1000) do player.update(1) end
final(player.update(1))

local opening = board()
opening.enemy[2] = pet("pig", 3)
local hit = compile({attack(1, 2), attack(2, 1), damage(2, 1, 3, 0, board(10, 7)),
    damage(1, 2, 2, 0, board(8, 7))})
eq(#hit.beats, 1)
eq(hit.endMs, 320)
eq(hit.beats[1].commit[3].atMs, 180)
eq(hit.beats[1].commit[4].atMs, 180)
eq(juice.sample(hit, 179).cursorSeq, 2)
eq(juice.sample(hit, 180).cursorSeq, 4)
for _, row in ipairs({{40, -2.5, 0.75, 0.985, 1.015}, {80, -10, 3, .94, 1.06},
    {180, 20, 0, 1.10, .90}, {212, 6, 0, 1.16, .78}, {260, -4, 0, .97, 1.04},
    {320, 0, 0, 1, 1}}) do
    local frame = juice.sample(hit, row[1])
    local pose = frame.poses[1]
    near(pose.dx, row[2])
    near(pose.dy, row[3])
    near(pose.scaleX, row[4])
    near(pose.scaleY, row[5])
    near(frame.poses[2].dx, -row[2])
end
eq(juice.sample(hit, 130).poses[1].trail.w, 50)
eq(#juice.sample(hit, 180).impacts[1].layers, 2)
eq(juice.sample(hit, 212).poses[2].flashColor, "#FFFDF5")
near(juice.sample(hit, 241).poses[2].flashAlpha, .5)
near(juice.sample(hit, 270).poses[2].flashAlpha, 0)
for i, wave in ipairs({{0, 0}, {4, -2}, {-3, 2}, {2, -1}, {-2, 1}, {1, 0}, {-1, 0}, {0, 0}}) do
    local t = 180 + (i - 1) * 16
    local shaken = juice.sample(hit, t).shake
    eq(shaken.x, wave[1])
    eq(shaken.y, wave[2])
    same(juice.sample(hit, t, {reduceMotion = true}).shake, {x = 0, y = 0})
end
local flash_frame = juice.player(hit)
local long = flash_frame.update(1)
eq(long.cursorSeq, 4)
eq(long.poses[2].flashAlpha, 1)
eq(#long.impacts, 1)
eq(#flash_frame.update(0).impacts, 0)

local splash = compile({attack(1, 2), attack(2, 1), damage(2, 1, 3), damage(1, 2, 3), damage(3, 1, 2)}, opening)
eq(splash.beats[1].commit[5].atMs, 212)
eq(splash.endMs, 352)
local interrupted = compile({attack(1, 2), {type = "skill", uid = 1}, damage(2, 1, 3)})
eq(#interrupted.beats, 3)
eq(interrupted.beats[3].commit[1].atMs, 480)
local single = compile({attack(1, 2), damage(2, 1, 3)})
near(juice.sample(single, 180).poses[1].dx, 40)

local shot = compile({{type = "snipe", uid = 1, target_uid = 2, strike = 1}, damage(2, 1, 1)})
local projectile = juice.sample(shot, 110).projectiles[1]
near(projectile.y, 90)
near(projectile.x, 0)
assert(projectile.trail.x < projectile.x)
eq(juice.sample(shot, 219).cursorSeq, 1)
eq(#juice.sample(shot, 220).projectiles, 0)
eq(juice.sample(shot, 220).cursorSeq, 2)
local glow = juice.sample(compile({{type = "snipe", uid = 1}}), 56).glows[1]
near(glow.scale, 1.42)
near(glow.alpha, .68)

local guard = compile({damage(2, 1, 0, 8)})
local blocked = juice.sample(guard, 45)
near(blocked.poses[2].shieldScale, 1.20)
eq(blocked.poses[2].flashAlpha, 0)
eq(blocked.popups[1].text, "盾 8")
local partial = juice.sample(compile({damage(2, 1, 2, 5)}), 66)
eq(partial.popups[1].text, "−2")
eq(partial.popups[1].y, 137)
eq(partial.popups[2].text, "盾 5")
eq(partial.popups[2].y, 98)
near(partial.popups[1].scale, 1.08)
local volley = juice.sample(splash, 212)
eq(#volley.popups, 3)
eq(volley.popups[1].y, 137)
eq(volley.popups[2].y, 98)
local stacked = compile({attack(1, 2), damage(2, 1, 1, 1), damage(2, 1, 2, 2)})
local merged = juice.sample(stacked, 212).popups
eq(#merged, 2)
eq(merged[1].text, "−3")
eq(merged[2].text, "盾 3")

local empty, replacement = {player = {}, enemy = opening.enemy}, board()
replacement.player[1] = pet("bee", 4)
local cycle = compile({{type = "faint", uid = 1, board = empty},
    {type = "summon", side = "player", slot = 1, board = replacement}})
local faint = juice.sample(cycle, 100)
near(faint.poses[1].dy, -8)
near(faint.poses[1].alpha, 1 - 100 / 180)
eq(faint.ghosts[1].unit.id, "ant")
local summon = juice.sample(cycle, 180)
eq(summon.poses[1], nil)
eq(summon.board.player[1].uid, 4)
eq(#summon.dusts, 3)
near(summon.dusts[1].x, -63)
near(summon.dusts[2].w, 14)
near(summon.poses[4].alpha, .35)
eq(#juice.sample(cycle, 300).dusts, 0)

local transformed = board()
transformed.player[1] = pet("bee", 1)
local change = compile({{type = "transform", uid = 1, board = transformed}})
local morph = juice.sample(change, 35)
eq(morph.board.player[1].id, "bee")
eq(morph.poses[1].previousId, "ant")
near(morph.poses[1].previousAlpha, .5)
near(juice.sample(change, 110).poses[1].scaleX, 1)
local swallowed = compile({{type = "swallow", uid = 3, source_uid = 2, board = board()}}, opening)
near(juice.sample(swallowed, 50).poses[3].dx, -22 * .875)
eq(juice.sample(swallowed, 100).poses[3], nil)

local hooks = {
    buy = {50916, 0, 100, 90, 4}, sell = {50929, 0, 100, 90, 4}, reroll = {50929, 0, 130, 120, 4},
    freeze = {50937, 0, 100, 90, 4}, merge = {50917, 0, 120, 100, 5}, level_up = {50915, 0, 200, 160, 7},
    feed = {50882, 0, 120, 100, 5}, impact = {50936, 180, 100, 96, 6}, skill = {50937, 0, 120, 90, 3},
    hurt = {50936, 0, 90, 90, 6}, guard = {51044, 0, 90, 90, 7}, faint = {50931, 0, 130, 100, 2},
    summon = {50916, 0, 120, 100, 5}, victory = {50915, 0, 500, 320, 9},
    defeat = {50931, 0, 500, 320, 9}, draw = {50916, 0, 500, 240, 9},
}
for key, expected in pairs(hooks) do
    local hook = juice.SOUND_HOOKS[key]
    same({hook.staticId, hook.offsetMs, hook.minGapMs, hook.occupancyMs, hook.priority}, expected)
end
for key in pairs(juice.SOUND_HOOKS) do assert(hooks[key]) end
eq(#hit.sounds, 1)
eq(hit.sounds[1].soundKey, "impact")
local sound = juice.player(compile({attack(1, 2), damage(2, 1, 2), damage(2, 1, 1, 5),
    {type = "result", outcome = "win", battleId = "battle-a"}}))
sound.update(.180)
eq(sound.active_sound().soundKey, "impact")
sound.update(.032)
eq(sound.active_sound().soundKey, "guard")
sound.skip_to_end()
eq(sound.active_sound().soundKey, "victory")
sound.restart()
sound.skip_to_end()
eq(sound.active_sound(), nil)

local fast = juice.player(compile({{type = "skill", uid = 1}, {type = "skill", uid = 2},
    {type = "skill", uid = 1}, {type = "skill", uid = 2}}))
fast.set_speed(3)
fast.update(0)
eq(fast.active_sound().seq, 1)
fast.update(.107)
eq(fast.active_sound().seq, 1)
fast.update(.053)
eq(fast.active_sound().seq, 4)

local old = legacy.resolve({{id = "ant", attack = 4, health = 5, level = 1}},
    {{id = "fish", attack = 2, health = 4, level = 1}}, 17,
    {pet_by_id = {ant = {name = "ant", ability = {}}, fish = {name = "fish", ability = {}}}, token_by_id = {},
        rules = {team_size = 5, max_level = 3}})
for _, event in ipairs(old.events) do
    event.uid, event.target_uid, event.source_uid = nil, nil, nil
end
local old_plan = compile(old.events, old.events[1].board)
eq(old_plan.endSeq, #old.events)
eq(#old_plan.beats[2].commit, 4)
same(juice.player(old_plan).skip_to_end().board, old.events[#old.events].board)
eq(old.events[1].seq, nil)

local twice = turtle.resolve({pet("ant", 1, 2)}, {pet("fish", 2, 2)}, 17)
local mutual = juice.compile(twice.events)
local first_faint, second_faint = mutual.beats[3], mutual.beats[4]
eq(juice.sample(mutual, first_faint.startMs).ghosts[twice.events[6].uid].unit.health, 0)
eq(juice.sample(mutual, second_faint.startMs).ghosts[twice.events[7].uid].unit.health, 0)

local one_click = juice.player(compile({{type = "merge", requestId = "m"}, {type = "level_up", requestId = "m"},
    {type = "buy", requestId = "b"}}))
one_click.update(0)
eq(one_click.active_sound().soundKey, "level_up")

local repeated_perk = compile({{type = "perk", uid = 1, perk = "melon"},
    {type = "perk", uid = 1, perk = "peanut"}})
eq(#juice.sample(repeated_perk, 140).popups, 2)

local capped_board = board()
capped_board.player[2], capped_board.player[3] = pet("pig", 3), pet("ant", 4)
capped_board.enemy[2] = pet("bee", 5)
local capped = compile({attack(1, 2), attack(2, 1), damage(2, 1, 1, 1), damage(1, 2, 1, 1),
    damage(5, 1, 1, 1), damage(3, 2, 1),
    damage(4, 2, 1)}, capped_board)
local crowded = juice.sample(capped, 276).popups
eq(#crowded, 4)
for i, a in ipairs(crowded) do
    for j = 1, i-1 do
        local b = crowded[j]
        assert(math.abs(a.x-b.x) >= 104 or math.abs(a.y-b.y) >= 38)
    end
end
print("juice tests passed")
