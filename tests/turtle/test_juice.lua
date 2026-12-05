package.path = "./src/?.lua;./platform/?.lua;" .. package.path

local audio_catalog = require("autopets.audio_catalog")
local juice = require("autopets.juice")
local shop_juice = require("turtle_shop_juice")
local turtle = require("autopets.turtle.engine")
local legacy = require("autopets.battle")

local function eq(actual, expected)
    assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function near(actual, expected, eps)
    local tol = eps or 1e-6
    assert(math.abs(actual - expected) < tol, ("expected %.8f, got %.8f"):format(expected, actual))
end

local function same(actual, expected)
    if type(expected) ~= "table" then return eq(actual, expected) end
    for key, value in pairs(expected) do same(actual[key], value) end
    for key in pairs(actual) do assert(expected[key] ~= nil, tostring(key)) end
end

local function pet(id, uid, hp, perk, atk)
    return {id = id, uid = uid, attack = atk or 3, health = hp or 10, perk = perk}
end

local function board(hp, enemy_hp)
    return {player = {pet("ant", 1, hp)}, enemy = {pet("fish", 2, enemy_hp)}}
end

local function compile(events, opening)
    return juice.compile(events, opening or board())
end

local function damage(uid, source, loss, absorbed, snapshot, hp)
    return {type = "damage", uid = uid, source_uid = source, health_loss = loss, absorbed = absorbed,
        board = snapshot, health = hp, strike = 1}
end

local function attack(uid, target)
    return {type = "attack", uid = uid, target_uid = target, strike = 1}
end

-- 1. Playback controls, 1x/2x/3x determinism, step/skip/restart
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

-- 2. Attack arc: Anticipation, Lunge, 40ms Hitstop, Recoil, rotZ & Flash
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

-- Check key pose anchors including rotZ and 40ms Hitstop (180..220ms)
for _, row in ipairs({
    -- t,   dx,     dy,     scaleX, scaleY, rotZ
    {40,   -2.75,   0.875,  0.975,  1.025,  -2.0},
    {80,  -11.0,    3.5,    0.90,   1.10,   -8.0},
    {130,   4.5,    1.75,   1.02,   0.99,    1.5},
    {180,  20.0,   -1.5,    1.22,   0.74,    6.0},
    {219,  20.0,   -1.5,    1.22,   0.74,    6.0},
    {270,  -6.0,    0.0,    0.94,   1.07,   -4.0},
    {320,   0.0,    0.0,    1.0,    1.0,     0.0},
}) do
    local frame = juice.sample(hit, row[1])
    local p1, p2 = frame.poses[1], frame.poses[2]
    near(p1.dx, row[2])
    near(p1.dy, row[3])
    near(p1.scaleX, row[4])
    near(p1.scaleY, row[5])
    near(p1.rotZ, row[6])
    near(p2.dx, -row[2])
    near(p2.rotZ, -row[6])
end
eq(juice.sample(hit, 180).poses[1].hitstop, true)
eq(juice.sample(hit, 219).poses[1].hitstop, true)
eq(juice.sample(hit, 220).poses[1].hitstop, nil)
-- Lunge forward pitch reaches near +11 deg just before contact
assert(juice.sample(hit, 179).poses[1].rotZ > 10.5)
assert(juice.sample(hit, 179).poses[2].rotZ < -10.5)
eq(juice.sample(hit, 130).poses[1].trail.w, 52)
eq(#juice.sample(hit, 180).impacts[1].layers, 2)
eq(juice.sample(hit, 180).impacts[1].hitstop, true)
eq(juice.sample(hit, 220).impacts[1].hitstop, false)
eq(juice.sample(hit, 219).poses[2].flashColor, "#FFFDF5")
near(juice.sample(hit, 219).poses[2].flashAlpha, 1.0)
near(juice.sample(hit, 245).poses[2].flashAlpha, 0.5)
near(juice.sample(hit, 270).poses[2].flashAlpha, 0.0)

-- 3. Weighted Screen Shake (Light 2px / Mid 4px / Heavy or KO 6px) + screen_shake=false / reduceMotion
-- Light hit (max_loss = 3, non-lethal) -> peak 2px
for i, wave in ipairs({{0, 0}, {2, -1}, {-2, 1}, {1, -1}, {-1, 0}, {1, 0}, {0, 0}, {0, 0}}) do
    local t = 180 + (i - 1) * 16
    local shaken = juice.sample(hit, t).shake
    eq(shaken.x, wave[1])
    eq(shaken.y, wave[2])
    same(juice.sample(hit, t, {reduceMotion = true}).shake, {x = 0, y = 0})
    same(juice.sample(hit, t, {screen_shake = false}).shake, {x = 0, y = 0})
end
-- Medium hit (max_loss = 5, non-lethal) -> peak 4px
local mid_hit = compile({attack(1, 2), attack(2, 1), damage(2, 1, 5, 0, board(10, 5)), damage(1, 2, 2, 0, board(8, 5))})
eq(juice.sample(mid_hit, 196).shake.x, 4)
eq(juice.sample(mid_hit, 196).shake.y, -2)
-- Heavy hit (max_loss = 12) -> peak 6px + heavy_impact sound
local heavy_board = {player = {pet("bison", 1, 20, nil, 12)}, enemy = {pet("boar", 2, 20, nil, 10)}}
local heavy_after = {player = {pet("bison", 1, 10, nil, 12)}, enemy = {pet("boar", 2, 8, nil, 10)}}
local heavy_hit = compile({attack(1, 2), attack(2, 1), damage(2, 1, 12, 0, heavy_after, 8), damage(1, 2, 10, 0, heavy_after, 10)}, heavy_board)
eq(juice.sample(heavy_hit, 196).shake.x, 6)
eq(juice.sample(heavy_hit, 196).shake.y, -3)
same(juice.sample(heavy_hit, 196, {screen_shake = false}).shake, {x = 0, y = 0})
eq(heavy_hit.sounds[1].soundKey, "heavy_impact")
eq(heavy_hit.sounds[1].staticId, audio_catalog.SOUND_IDS.heavy_impact)
-- Lethal KO hit (loss = 2, target HP drops to 0) -> peak 6px
local ko_hit = compile({attack(1, 2), damage(2, 1, 2, 0, board(10, 0), 0)}, board(10, 2))
eq(juice.sample(ko_hit, 196).shake.x, 6)
eq(juice.sample(ko_hit, 196).shake.y, -3)

-- Flash carry across long dt frame
local flash_frame = juice.player(hit)
local long = flash_frame.update(1)
eq(long.cursorSeq, 4)
eq(long.poses[2].flashAlpha, 1)
eq(#long.impacts, 1)
eq(#flash_frame.update(0).impacts, 0)

-- Splash, interrupted, single attack travel
local splash = compile({attack(1, 2), attack(2, 1), damage(2, 1, 3), damage(1, 2, 3), damage(3, 1, 2)}, opening)
eq(splash.beats[1].commit[5].atMs, 212)
eq(splash.endMs, 352)
local interrupted = compile({attack(1, 2), {type = "skill", uid = 1}, damage(2, 1, 3)})
eq(#interrupted.beats, 3)
eq(interrupted.beats[3].commit[1].atMs, 480)
local single = compile({attack(1, 2), damage(2, 1, 3)})
near(juice.sample(single, 180).poses[1].dx, 40)

-- 4. Snipe projectile arc, tangent rotZ, trail + snipe audio
local shot = compile({{type = "snipe", uid = 1, target_uid = 2, strike = 1}, damage(2, 1, 1)})
local p_early = juice.sample(shot, 40).projectiles[1]
local p_mid = juice.sample(shot, 110).projectiles[1]
local p_late = juice.sample(shot, 180).projectiles[1]
near(p_mid.y, 94)
near(p_mid.x, 0)
near(p_mid.rotZ, 0)
assert(p_early.rotZ > 20, "ascending snipe should tilt upward")
assert(p_late.rotZ < -20, "descending snipe should tilt downward")
assert(p_mid.trail.x < p_mid.x and p_mid.tail.x < p_mid.trail.x)
eq(shot.sounds[1].soundKey, "snipe")
eq(shot.sounds[1].staticId, audio_catalog.SOUND_IDS.snipe)
eq(juice.sample(shot, 219).cursorSeq, 1)
eq(#juice.sample(shot, 220).projectiles, 0)
eq(juice.sample(shot, 220).cursorSeq, 2)
local glow = juice.sample(compile({{type = "snipe", uid = 1}}), 56).glows[1]
near(glow.scale, 1.42)
near(glow.alpha, .68)

-- 5. Buff 120ms elastic swell pulse + tilt rotZ + buff/debuff sound
local buff_plan = compile({{type = "buff", uid = 1, delta_attack = 2, delta_health = 3}})
local b_apex = juice.sample(buff_plan, 59).poses[1]
local b_land = juice.sample(buff_plan, 119).poses[1]
assert(b_apex.dy > 11 and b_apex.scaleX > 1.08 and b_apex.scaleY > 1.13 and b_apex.rotZ > 4 and b_apex.buffGlow > 0.8)
assert(b_land.scaleX > 1.03 and b_land.scaleY < 0.97 and b_land.rotZ < -2)
eq(buff_plan.sounds[1].soundKey, "buff")
eq(buff_plan.sounds[1].staticId, audio_catalog.SOUND_IDS.buff)
local debuff_plan = compile({{type = "buff", uid = 1, delta_attack = -2, delta_health = 0}})
eq(debuff_plan.sounds[1].soundKey, "debuff")
eq(debuff_plan.sounds[1].staticId, audio_catalog.SOUND_IDS.debuff)

-- 6. Guard, localized perk Chinese names, chili splash fire-arc, popup 0.80->1.12->1.00 + float rise
local guard = compile({damage(2, 1, 0, 8)})
local blocked = juice.sample(guard, 45)
near(blocked.poses[2].shieldScale, 1.20)
eq(blocked.poses[2].flashAlpha, 0)
eq(blocked.popups[1].text, "盾 8")
local partial0 = juice.sample(compile({damage(2, 1, 2, 5)}), 0)
near(partial0.popups[1].scale, 0.80)
local partial = juice.sample(compile({damage(2, 1, 2, 5)}), 66)
eq(partial.popups[1].text, "−2")
eq(partial.popups[1].y, 137)
eq(partial.popups[2].text, "盾 5")
eq(partial.popups[2].y, 98)
near(partial.popups[1].scale, 1.12)
local partial_late = juice.sample(compile({damage(2, 1, 2, 5)}), 220)
near(partial_late.popups[1].scale, 1.00)
assert(partial_late.popups[1].floatY > 13, "popup must float upward 14-18px")
local volley = juice.sample(splash, 212)
eq(#volley.popups, 3)
eq(volley.popups[1].y, 137)
eq(volley.popups[2].y, 98)
local stacked = compile({attack(1, 2), damage(2, 1, 1, 1), damage(2, 1, 2, 2)})
local merged = juice.sample(stacked, 212).popups
eq(#merged, 2)
eq(merged[1].text, "−3")
eq(merged[2].text, "盾 3")
-- Localized Chinese perk popups (no English melon/garlic leaks)
local perk_checks = {melon = "西瓜甲", garlic = "大蒜甲", coconut = "椰盾", chili = "辣椒",
    meat_bone = "肉骨", steak = "牛排", mushroom = "蘑菇", honey = "蜂蜜", cake = "蛋糕", peanut = "花生", bread = "面包"}
for pid, cn in pairs(perk_checks) do
    local pp = compile({{type = "perk", uid = 1, perk = nil, previous_perk = pid}})
    eq(juice.sample(pp, 20).popups[1].text, cn)
end
local melon_break = compile({{type = "perk", uid = 1, perk = nil, previous_perk = "melon"}})
eq(melon_break.sounds[1].soundKey, "shield_break")
eq(melon_break.sounds[1].staticId, audio_catalog.SOUND_IDS.shield_break)
-- Chili splash directional warm-red fire arc (frontline -> backline)
local chili_splash = compile({attack(1, 2), damage(2, 1, 3),
    {type = "damage", kind = "splash", uid = 3, source_uid = 1, health_loss = 5, strike = 1}}, opening)
local arc_frame = juice.sample(chili_splash, 240)
eq(#arc_frame.arcs, 1)
eq(arc_frame.arcs[1].fromX, 50)
eq(arc_frame.arcs[1].toX, 150)
eq(arc_frame.arcs[1].color, "#FF5A36")

-- 7. Faint (continuous parabolic off-screen knockback) & Summon (3 warm dusts + elastic overshoot, zero UID inheritance)
local empty, replacement = {player = {}, enemy = opening.enemy}, board()
replacement.player[1] = pet("bee", 4)
local cycle = compile({{type = "faint", uid = 1, board = empty},
    {type = "summon", side = "player", slot = 1, board = replacement}})
local f_launch = juice.sample(cycle, 25)
eq(f_launch.poses[1].alpha, 1)
assert(f_launch.poses[1].dx < -30 and f_launch.poses[1].dy > 0 and f_launch.poses[1].rotZ < -15)
local f_mid = juice.sample(cycle, 199)
assert(f_mid.poses[1].dx < -400 and f_mid.poses[1].rotZ < -200 and f_mid.poses[1].scaleX >= 0.90 and f_mid.poses[1].alpha >= 0.95)
eq(f_mid.ghosts[1].unit.id, "ant")
local summon = juice.sample(cycle, 200)
assert(summon.ghosts[1] and summon.poses[1].dx < -400, "dying uid=1 finishes off-screen flight independently")
eq(summon.board.player[1].uid, 4)
eq(#summon.dusts, 3)
near(summon.dusts[1].x, -63)
near(summon.dusts[2].w, 15)
near(summon.poses[4].dx, 0)
near(summon.poses[4].alpha, .30)
eq(juice.sample(cycle, cycle.cfg.kbSlotDur).poses[1], nil)
eq(juice.sample(cycle, cycle.cfg.kbSlotDur).ghosts[1], nil)
local s_land = juice.sample(cycle, 319)
assert(s_land.poses[4].scaleX > 1.08 and s_land.poses[4].scaleY < 0.94)
eq(#juice.sample(cycle, 320).dusts, 0)
local s_rebound = juice.sample(cycle, 379)
assert(s_rebound.poses[4].scaleY > 1.02)

-- Transform & Swallow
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

-- 8. Audio SSOT Audit (100% of SOUND_HOOKS must align with autopets.audio_catalog with zero forbidden IDs)
eq(juice.sounds, juice.SOUND_HOOKS)
local hook_count = 0
for key, cue in pairs(audio_catalog.CUES) do
    local hook = juice.SOUND_HOOKS[key]
    assert(hook ~= nil, "missing hook in juice.SOUND_HOOKS: " .. key)
    same({hook.staticId, hook.offsetMs, hook.minGapMs, hook.occupancyMs, hook.priority},
        {cue.staticId, cue.offsetMs, cue.minGapMs, cue.occupancyMs, cue.priority})
    assert(not audio_catalog.FORBIDDEN_IDS[hook.staticId],
        ("forbidden audio ID %d on hook %s"):format(hook.staticId, key))
    hook_count = hook_count + 1
end
assert(hook_count >= 48, "expected full-scene SSOT sound hooks")

-- Audio arbitration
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

-- Legacy battle adapter & mutual faint & one-click dedupe & popup cap
local old = legacy.resolve({{id = "ant", attack = 4, health = 5, level = 1}},
    {{id = "fish", attack = 2, health = 4, level = 1}}, 17,
    {pet_by_id = {ant = {name = "ant", ability = {}}, fish = {name = "fish", ability = {}}}, token_by_id = {},
        rules = {team_size = 5, max_level = 3}})
for _, event in ipairs(old.events) do event.uid, event.target_uid, event.source_uid = nil, nil, nil end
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
    damage(5, 1, 1, 1), damage(3, 2, 1), damage(4, 2, 1)}, capped_board)
local crowded = juice.sample(capped, 276).popups
eq(#crowded, 4)
for i, a in ipairs(crowded) do
    for j = 1, i - 1 do
        local b = crowded[j]
        assert(math.abs(a.x - b.x) >= 104 or math.abs(a.y - b.y) >= 38)
    end
end

-- 9. Shop Juice Engine (platform/turtle_shop_juice.lua) full event coverage
local sj = shop_juice.new()
eq(sj.is_active(), false)

-- buy: touchdown horizontal squash (1.14, 0.86) -> upward rebound stretch (0.92, 1.10) + gold popup
sj.push({kind = "buy", target_slot = 1, gold_delta = -3})
local buy_start = sj.update(0.01)
local p_buy = buy_start.slots["team:1"]
assert(p_buy and p_buy.dy > 10 and p_buy.popupText == "-3 金币" and p_buy.popupAlpha > 0)
eq(buy_start.lastSound.staticId, audio_catalog.SOUND_IDS.buy)
local p_land = sj.update(0.089).slots["team:1"] -- 99ms: touchdown squash (1.14, 0.86)
assert(p_land.scaleX > 1.13 and p_land.scaleY < 0.87 and p_land.dy < 0)
local p_rebound = sj.update(0.10).slots["team:1"] -- 199ms: rebound vertical stretch (0.92, 1.10)
assert(p_rebound.scaleX < 0.93 and p_rebound.scaleY > 1.09 and p_rebound.dy > 7)
sj.update(0.5)
eq(sj.is_active(), false)

-- feed: double chew squash-stretch
sj.push({kind = "feed", target_slot = 2, popupText = "攻+1 命+1"})
local f1 = sj.update(0.09).slots["team:2"] -- first chew peak
assert(f1.scaleX > 1.12 and f1.scaleY < 0.88 and f1.popupText == "攻+1 命+1")
local f2 = sj.update(0.18).slots["team:2"] -- second chew peak (270ms)
assert(f2.scaleX > 1.07 and f2.scaleY < 0.93)
sj.update(0.5)

-- merge + level_up: golden ring & elastic pop
sj.push({kind = "level_up", slot = 1})
local lv_pop = sj.update(0.20).slots["team:1"]
assert(lv_pop.scaleX > 1.20 and lv_pop.ringAlpha > 0.4 and lv_pop.glowColor == "#FFD24C" and lv_pop.popupText == "升级!")
eq(sj.sample().lastSound.staticId, audio_catalog.SOUND_IDS.level_up)
sj.update(0.6)

-- freeze & unfreeze
sj.push({kind = "freeze", offer_index = 2, shelf = "pet"})
local fr = sj.update(0.08).slots["pet:2"]
assert(fr.scaleX > 1.04 and fr.glowColor == "#7AD8FF" and fr.popupText == "冻结")
sj.update(0.4)
sj.push({kind = "unfreeze", offer_index = 2, shelf = "pet"})
local uf = sj.update(0.08).slots["pet:2"]
assert(uf.scaleX < 0.96 and uf.popupText == "解冻")
eq(sj.sample().lastSound.staticId, audio_catalog.SOUND_IDS.unfreeze)
sj.update(0.4)

-- sell: lift + shrink + fade + +N金币
sj.push({kind = "sell", slot = 3, gold_delta = 2})
local sl = sj.update(0.14).slots["team:3"]
assert(sl.dy > 10 and sl.alpha < 0.6 and sl.scaleX < 0.85 and sl.popupText == "+2 金币")
sj.update(0.4)

-- reroll: 35ms staggered pop wave (0.80 -> 1.06 -> 1.00) skipping frozen slot 2
sj.push({kind = "reroll", pet_slots = 5, food_slots = 2, frozen_pets = {[2] = true}})
local r0 = sj.update(0.001)
assert(r0.slots["pet:1"] and r0.slots["pet:1"].scaleX >= 0.80 and r0.slots["pet:1"].scaleX < 0.85)
eq(r0.slots["pet:2"], nil)
eq(r0.slots["pet:3"], nil) -- staggered at 35ms
local r1 = sj.update(0.108) -- 109ms: pet:1 hits 1.06 pop peak, pet:3 mid-rise, pet:2 untouched
assert(r1.slots["pet:1"].scaleX > 1.05 and r1.slots["pet:3"] and r1.slots["pet:2"] == nil)
sj.update(0.5)

-- swap, reward, faint, error
sj.push({{kind = "swap", slot = 1, target_slot = 2}, {kind = "reward", offer_index = 1},
    {kind = "faint", slot = 4}, {kind = "error", slot = 5, text = "金币不足"}})
local multi = sj.update(0.08)
assert(multi.slots["team:1"].dy > 5 and multi.slots["team:2"].dy > 5)
assert(multi.slots["reward:1"].popupText == "奖励!")
assert(multi.slots["team:4"].rotZ < -4)
assert(multi.slots["team:5"].dx ~= 0 and multi.slots["team:5"].popupText == "金币不足")
eq(multi.lastSound.staticId, audio_catalog.SOUND_IDS.error)
-- Direct integration with platform/turtle_shop_controller.lua (fallback stub if art_turtle is mid-upgrade)
local ok_ctrl, ctrl_mod = pcall(require, "turtle_shop_controller")
local shop_ctrl
if ok_ctrl and ctrl_mod then
    shop_ctrl = ctrl_mod.new()
else
    local q = {}
    shop_ctrl = {
        emit_feedback = function(_, ev) q[#q + 1] = ev end,
        drain_feedback = function() local out = q; q = {}; return out end,
        peek_feedback = function() return q end,
    }
end
shop_ctrl:emit_feedback({kind = "buy", soundKey = "buy", target_slot = 1, gold_delta = -3, text = "购入蚂蚁。"})
shop_ctrl:emit_feedback({kind = "level_up", soundKey = "level_up", slot = 1, text = "蚂蚁升至 Lv2！"})
sj.ingest(shop_ctrl)
eq(#shop_ctrl:peek_feedback(), 0)
local ingested = sj.update(0.18)
assert(ingested.slots["team:1"] and ingested.slots["team:1"].popupText == "升级!" and ingested.slots["team:1"].ringAlpha > 0)
eq(ingested.lastSound.staticId, audio_catalog.SOUND_IDS.level_up)
sj.reset()
eq(sj.is_active(), false)

-- 10. Comfortable battle pace (Turtle v4 default, Wave 2 R7 1x calibrated) + legacy zero-regression verification
local c_plan = juice.compile(battle.events, battle.events[1].board, {pace = "comfortable"})
eq(plan.pace, "legacy")
eq(plan.tailMs, 300)
eq(plan.popupDur, 300)
eq(c_plan.pace, "comfortable")
eq(c_plan.tailMs, 420)
eq(c_plan.popupDur, 620)
eq(c_plan.endSeq, plan.endSeq)
assert(c_plan.endMs > plan.endMs, "comfortable pace must give battles more breathing room than legacy")
for k, v in pairs({
    atkDur = 780, windup = 175, lungeEnd = 335, normalHitstopEnd = 405, hitstopEnd = 445,
    recoilEnd = 565, settleEnd = 680, popupDur = 620, flashDur = 165, shakeDur = 160,
    burstDur = 170, snipeDur = 460, summonDur = 480, faintDur = 440, buffDur = 400,
    skillDur = 360, skillCastDur = 210, shiftDur = 300, tailMs = 420, emptyTailMs = 180,
}) do eq(c_plan.cfg[k], v) end

-- start=520ms with fade in 380..520ms
local c_start = juice.compile({{type = "start", board = board()}}, nil, {pace = "comfortable"})
eq(c_start.endMs, 520)
near(juice.sample(c_start, 380).frontAlpha, 1.0)
near(juice.sample(c_start, 450).frontAlpha, 0.5)
near(juice.sample(c_start, 520).frontAlpha, 0.0)

-- attack=780ms: windup 0..175, lunge 175..335, normal hitstop 335..405 (70ms), heavy 335..445 (110ms), recoil ..565, settle ..680, gap 680..780
local c_hit = juice.compile({attack(1, 2), attack(2, 1), damage(2, 1, 3, 0, board(10, 7)),
    damage(1, 2, 2, 0, board(8, 7))}, board(), {pace = "comfortable"})
eq(#c_hit.beats, 1)
eq(c_hit.endMs, 780)
eq(c_hit.beats[1].commit[3].atMs, 335)
eq(c_hit.beats[1].commit[4].atMs, 335)
eq(c_hit.sounds[1].soundKey, "impact")
eq(c_hit.sounds[1].atMs, 335)
eq(juice.sample(c_hit, 334).cursorSeq, 2)
eq(juice.sample(c_hit, 335).cursorSeq, 4)

-- Normal melee (non-lethal light 3 dmg): 70ms hitstop (335..405ms), subtle squash (1.18, 0.80), light trauma^2 shake
for _, row in ipairs({
    -- t,   dx,     dy,     scaleX, scaleY, rotZ
    {87.5, -2.5,    0.875,  0.975,  1.025,  -2.0},
    {175, -10.0,    3.5,    0.90,   1.10,   -8.0},
    {335,  20.0,   -1.5,    1.18,   0.80,   10.0},
    {404,  20.0,   -1.5,    1.18,   0.80,   10.0},
    {565,  -6.0,    0.0,    0.94,   1.07,   -4.0},
    {680,   0.0,    0.0,    1.0,    1.0,     0.0},
    {730,   0.0,    0.0,    1.0,    1.0,     0.0},
    {779,   0.0,    0.0,    1.0,    1.0,     0.0},
}) do
    local f = juice.sample(c_hit, row[1])
    local p1, p2 = f.poses[1], f.poses[2]
    near(p1.dx, row[2])
    near(p1.dy, row[3])
    near(p1.scaleX, row[4])
    near(p1.scaleY, row[5])
    near(p1.rotZ, row[6])
    near(p2.dx, -row[2])
    near(p2.rotZ, -row[6])
end
-- Whip-snap lunge accelerates late: at early lunge (225ms, lu=0.31) pet stays coiled with no trail, then snaps hard at 295ms with soft trail
assert(juice.sample(c_hit, 225).poses[1].dx < 0 and juice.sample(c_hit, 225).poses[1].trail == nil,
    "whip-snap lunge must stay coiled early with no premature trail pill")
assert(juice.sample(c_hit, 295).poses[1].trail ~= nil and juice.sample(c_hit, 295).poses[1].trail.alpha <= 0.60,
    "fast snap phase must emit a soft velocity-gated trail")
eq(juice.sample(c_hit, 335).poses[1].hitstop, true)
eq(juice.sample(c_hit, 404).poses[1].hitstop, true)
eq(juice.sample(c_hit, 405).poses[1].hitstop, nil)
eq(juice.sample(c_hit, 335).impacts[1].hitstop, true)
eq(juice.sample(c_hit, 404).impacts[1].hitstop, true)
eq(juice.sample(c_hit, 405).impacts[1].hitstop, false)
eq(#juice.sample(c_hit, 504).impacts, 1)
eq(#juice.sample(c_hit, 505).impacts, 0)
near(juice.sample(c_hit, 404).poses[2].flashAlpha, 1.0)
near(juice.sample(c_hit, 452.5).poses[2].flashAlpha, 0.5)
near(juice.sample(c_hit, 500).poses[2].flashAlpha, 0.0)
local c_hit_sh0 = juice.sample(c_hit, 335).shake
assert(math.abs(c_hit_sh0.x) > 0.5 and math.abs(c_hit_sh0.x) <= 3.0, "light hit trauma^2 shake must be subtle")
eq(juice.sample(c_hit, 495).shake.x, 0)
eq(juice.sample(c_hit, 495).shake.y, 0)

-- Heavy impact: 110ms hitstop (335..445ms), flush Frame-0 contact, stronger squash (1.36, 0.62), stronger trauma^2 shake, heavy_impact sound
local c_heavy = juice.compile({attack(1, 2), attack(2, 1), damage(2, 1, 12, 0, heavy_after, 8),
    damage(1, 2, 10, 0, heavy_after, 10)}, heavy_board, {pace = "comfortable"})
eq(c_heavy.sounds[1].soundKey, "heavy_impact")
eq(c_heavy.sounds[1].staticId, audio_catalog.SOUND_IDS.heavy_impact)
eq(c_heavy.sounds[1].atMs, 335)
eq(juice.sample(c_heavy, 335).poses[1].hitstop, true)
near(juice.sample(c_heavy, 335).poses[1].dx, 20.0)
eq(juice.sample(c_heavy, 444).poses[1].hitstop, true)
eq(juice.sample(c_heavy, 445).poses[1].hitstop, nil)
near(juice.sample(c_heavy, 335).poses[1].scaleX, 1.36)
near(juice.sample(c_heavy, 335).poses[1].scaleY, 0.62)
assert(juice.sample(c_heavy, 295).poses[1].trail ~= nil and juice.sample(c_heavy, 295).poses[1].trail.w > 48)
local c_heavy_sh0 = juice.sample(c_heavy, 335).shake
assert(math.abs(c_heavy_sh0.x) > math.abs(c_hit_sh0.x) * 3, "heavy hit trauma^2 shake must dwarf light hit")
eq(juice.sample(c_heavy, 615).shake.x, 0)

-- Popup 620ms: 0..110 pop-in (stratified peak 1.24 for medium 4-dmg hit), 110..380 solid hold, 380..620 fade
local c_pop = juice.compile({damage(2, 1, 4, 0, board(10, 6))}, board(), {pace = "comfortable"})
eq(c_pop.endMs, 260)
near(juice.sample(c_pop, 0).popups[1].scale, 0.78)
near(juice.sample(c_pop, 110).popups[1].scale, 1.24)
near(juice.sample(c_pop, 320).popups[1].alpha, 1.0)
near(juice.sample(c_pop, 320).popups[1].scale, 1.0)
near(juice.sample(c_pop, 380).popups[1].alpha, 1.0)
near(juice.sample(c_pop, 500).popups[1].alpha, 0.5)
assert(juice.sample(c_pop, 619).popups[1].alpha > 0 and juice.sample(c_pop, 619).popups[1].alpha < 0.01)
eq(#juice.sample(c_pop, 620).popups, 0)
-- Attack popup emitted at 335ms remains visible after beat.endMs=780ms until 335+620=955ms
near(juice.sample(c_hit, 335 + 320).popups[1].alpha, 1.0)
eq(#juice.sample(c_hit, 335 + 619).popups, 2)
eq(#juice.sample(c_hit, 335 + 620).popups, 0)

-- All standalone comfortable beat durations + result 440ms + tailMs 420ms = 860ms
for _, pair in ipairs({
    {{type = "damage", uid = 2, source_uid = 1, health_loss = 2}, 260},
    {{type = "snipe", uid = 1, target_uid = 2}, 460},
    {{type = "skill", uid = 1}, 360},
    {{type = "knock_out", uid = 1}, 360},
    {{type = "buff", uid = 1, delta_attack = 1, delta_health = 1}, 400},
    {{type = "perk", uid = 1, perk = "melon"}, 340},
    {{type = "shield", uid = 1, amount = 5}, 340},
    {{type = "summon", side = "player", slot = 1, board = replacement}, 480},
    {{type = "faint", uid = 1, board = empty}, 440},
    {{type = "swallow", uid = 3, source_uid = 2, board = board()}, 340},
    {{type = "transform", uid = 1, board = transformed}, 340},
    {{type = "result", outcome = "win"}, 440},
}) do
    local p_one = juice.compile({pair[1]}, opening, {pace = "comfortable"})
    eq(p_one.endMs, pair[2])
end
local c_res = juice.compile({{type = "result", outcome = "win"}}, board(), {pace = "comfortable"})
eq(c_res.endMs + c_res.tailMs, 860)

-- 1x / 2x / 3x determinism & exact linear speed ratio (single dt * speed, zero speed^2) + pause/resume + empty-board draw
local ratio_clocks = {}
for speed = 1, 3 do
    local cp = juice.player(c_plan)
    cp.set_speed(speed)
    cp.update(0.100)
    ratio_clocks[speed] = cp.clock_ms()
    near(ratio_clocks[speed], 100 * speed, 1e-4)
    cp.toggle_pause()
    cp.update(0.250)
    near(cp.clock_ms(), 100 * speed, 1e-4)
    cp.toggle_pause()
    cp.update(0.050)
    near(cp.clock_ms(), 150 * speed, 1e-4)
    local seen_seq, prev_seq = {}, 0
    for _ = 1, math.ceil((c_plan.endMs + c_plan.tailMs) / (37 * speed)) + 2 do
        local f = cp.update(0.037)
        assert(f.cursorSeq >= prev_seq, "cursorSeq must be monotonic")
        if f.cursorSeq > prev_seq then seen_seq[#seen_seq + 1] = f.cursorSeq; prev_seq = f.cursorSeq end
    end
    final(cp.update(0))
    assert(#seen_seq > 0 and seen_seq[#seen_seq] == c_plan.endSeq)
    final(cp.skip_to_end())
end
near(ratio_clocks[2] / ratio_clocks[1], 2.0, 1e-6)
near(ratio_clocks[3] / ratio_clocks[1], 3.0, 1e-6)

-- Empty-board draw preserves emptyTailMs=180
do
    local draw_b = turtle.resolve({pet("fish", 1, 2, nil, 3)}, {pet("pig", 2, 2, nil, 3)}, 17)
    local dp = juice.compile(draw_b.events, nil, {pace = "comfortable"})
    eq(dp.tailMs, 180)
    eq(juice.player(dp).skip_to_end().result.outcome, "draw")
end

-- Battle controller defaults to comfortable pace and consumes plan.tailMs
local battle_ctrl_mod = require("turtle_battle_controller")
local bctrl = battle_ctrl_mod.new({speed = 1})
assert(bctrl:load(battle.events))
eq(bctrl.plan.pace, "comfortable")
eq(bctrl.plan.tailMs, 420)
eq(bctrl.total_ms, bctrl.plan.endMs + 420)

-- 11. A7 Regression Suite: Lethal Off-Screen Knockback, UID Lifecycle, Simultaneous Deaths, Summon Isolation & Playback Parity
local STAGE_HALF_W = 640
local PORTRAIT_HALF_EXTENT = 77 -- 108px slot container rotated diagonal/2 ≈ 76.4px
local BATTLE_PLAYER_X = {-80, -198, -316, -434, -552}
local BATTLE_ENEMY_X = {80, 198, 316, 434, 552}

-- 11a. Mutual lethal clash: player flies monotonically LEFT past -640 - 77, enemy flies monotonically RIGHT past +640 + 77
do
    local mutual_b = turtle.resolve({pet("ant", 1, 2, nil, 3)}, {pet("fish", 2, 2, nil, 3)}, 17)
    local mp = juice.compile(mutual_b.events, nil, {pace = "comfortable"})
    local atk_beat = mp.beats[2]
    local hitstop_end = atk_beat.startMs + (atk_beat.cues[1].hitstopEnd or mp.cfg.hitstopEnd)
    local fly_dur = mp.cfg.kbAtkDur
    -- Check continuous handoff from hitstop contact pose (zero backward snap)
    local at_hs_end = juice.sample(mp, hitstop_end - 1)
    local at_launch = juice.sample(mp, hitstop_end)
    near(at_launch.poses[1].dx, at_hs_end.poses[1].dx, 1e-4)
    near(at_launch.poses[2].dx, at_hs_end.poses[2].dx, 1e-4)

    local prev_p_dx, prev_e_dx = at_launch.poses[1].dx, at_launch.poses[2].dx
    local max_p_dy, max_e_dy = -math.huge, -math.huge
    local last_p_sx, last_e_sx = 0, 0
    for step = 10, fly_dur - 1, 10 do
        local f = juice.sample(mp, hitstop_end + step)
        local p1, p2 = assert(f.poses[1], "player must remain active until off-screen"), assert(f.poses[2], "enemy must remain active until off-screen")
        assert(p1.dx < prev_p_dx, ("player dx must move monotonically left: %f vs %f"):format(p1.dx, prev_p_dx))
        assert(p2.dx > prev_e_dx, ("enemy dx must move monotonically right: %f vs %f"):format(p2.dx, prev_e_dx))
        prev_p_dx, prev_e_dx = p1.dx, p2.dx
        if p1.dy > max_p_dy then max_p_dy = p1.dy end
        if p2.dy > max_e_dy then max_e_dy = p2.dy end
        local p_sx = BATTLE_PLAYER_X[1] + p1.dx * 1.25
        local e_sx = BATTLE_ENEMY_X[1] + p2.dx * 1.25
        if math.abs(p_sx) <= STAGE_HALF_W then
            assert(p1.alpha >= 0.9, "player alpha must stay >= 0.9 while inside visible stage")
            assert(p1.scaleX >= 0.90 and p1.scaleY >= 0.70, "player must not shrink to dot while visible")
        end
        if math.abs(e_sx) <= STAGE_HALF_W then
            assert(p2.alpha >= 0.9, "enemy alpha must stay >= 0.9 while inside visible stage")
        end
        last_p_sx, last_e_sx = p_sx, e_sx
    end
    assert(max_p_dy > 50 and max_e_dy > 50, "knockback must have upward parabolic arc")
    assert(last_p_sx + PORTRAIT_HALF_EXTENT < -STAGE_HALF_W, ("player full bbox must clear left edge: %f"):format(last_p_sx))
    assert(last_e_sx - PORTRAIT_HALF_EXTENT > STAGE_HALF_W, ("enemy full bbox must clear right edge: %f"):format(last_e_sx))
    -- Clean retirement immediately after exit
    local retired = juice.sample(mp, hitstop_end + fly_dur)
    eq(retired.poses[1], nil); eq(retired.ghosts[1], nil)
    eq(retired.poses[2], nil); eq(retired.ghosts[2], nil)
end

-- 11b. One-sided lethal clash: dying unit flies off-screen while surviving attacker retains crisp recoil bounce to slot
do
    local one_b = turtle.resolve({pet("cricket", 1, 2, nil, 1)}, {pet("fish", 2, 5, nil, 3)}, 17)
    local op = juice.compile(one_b.events, nil, {pace = "comfortable"})
    local atk = op.beats[2]
    local hs_end = atk.startMs + op.cfg.hitstopEnd
    -- Cricket (uid=1, lethal) flies left; Fish (uid=2, non-lethal) recoils back to slot and settles to dx=0
    local mid = juice.sample(op, atk.startMs + op.cfg.recoilEnd)
    assert(mid.poses[1].knockback and mid.poses[1].dx < -80, "dying cricket must fly off-screen")
    near(mid.poses[2].dx, 10.0, 0.1) -- enemy d=-1 -> medium recoil overshoot -10*d = +10
    local settled = juice.sample(op, atk.startMs + op.cfg.settleEnd)
    near(settled.poses[2].dx, 0.0, 1e-4)
    near(settled.poses[2].rotZ, 0.0, 1e-4)
    eq(settled.poses[2].knockback, nil)
end

-- 11c. Faint + same-slot summon (Cricket -> Zombie Cricket): zero inherited knockback/rotation/alpha/scale
local catalog = require("autopets.turtle.catalog")
do
    local cric_b = turtle.resolve({pet("cricket", 1, 2, nil, 1)}, {pet("fish", 2, 5, nil, 3)}, 17, catalog)
    local cp = juice.compile(cric_b.events, nil, {pace = "comfortable"})
    local summon_c
    for _, c in ipairs(cp.commits) do
        if c.event.type == "summon" and c.event.id == "zombie_cricket" then summon_c = c; break end
    end
    assert(summon_c, "expected zombie_cricket summon commit")
    local z_uid = summon_c.event.uid
    assert(z_uid ~= 1, "summon must have distinct uid from fainted cricket")
    for dt_off = 0, cp.cfg.summonDur, 20 do
        local f = juice.sample(cp, summon_c.atMs + dt_off)
        local zp = assert(f.poses[z_uid], "summoned zombie_cricket must have live pose")
        near(zp.dx, 0, 1e-6)
        assert(math.abs(zp.rotZ) <= 7, ("summoned uid must not inherit knockback spin, got %f"):format(zp.rotZ))
        eq(zp.knockback, nil)
    end
    -- Even when summon immediately overlaps ongoing knockback in the same slot (synthetic zero-gap)
    local overlap_b = {player = {pet("zombie_cricket", 99, 1, nil, 1)}, enemy = {pet("fish", 2, 5, nil, 3)}}
    local overlap = juice.compile({
        {type = "faint", uid = 1, side = "player", slot = 1, board = {player = {}, enemy = overlap_b.enemy}},
        {type = "summon", uid = 99, side = "player", slot = 1, board = overlap_b},
    }, {player = {pet("cricket", 1, 2, nil, 1)}, enemy = overlap_b.enemy}, {pace = "comfortable"})
    local ov = juice.sample(overlap, overlap.cfg.faintDur + 10)
    assert(ov.ghosts[1] and ov.poses[1].knockback and ov.poses[1].dx < -400, "old uid=1 still finishes off-screen flight")
    assert(ov.poses[99] and ov.poses[99].knockback == nil, "new uid=99 must never inherit knockback")
    near(ov.poses[99].dx, 0, 1e-6)
    assert(math.abs(ov.poses[99].rotZ) <= 7, "new uid=99 must never inherit tumble spin")
end

-- 11d. Simultaneous multi-death (Hedgehog AoE killing 3+ units at once): zero disappearance-then-reappearance, all slots clear stage
do
    local aoe_b = turtle.resolve(
        {pet("hedgehog", 1, 2, nil, 3), pet("ant", 2, 2, nil, 2)},
        {pet("fish", 3, 2, nil, 3), pet("pig", 4, 2, nil, 2), pet("duck", 5, 2, nil, 2)},
        17, catalog
    )
    local ap = juice.compile(aoe_b.events, nil, {pace = "comfortable"})
    assert(#ap.knockbacks == 5, ("expected all 5 units to have knockbacks, got %d"):format(#ap.knockbacks))
    -- Verify zero disappearance-then-reappearance for every dying uid across the entire battle
    local state = {} -- uid -> "alive" | "flying" | "gone"
    for t = 0, ap.endMs + ap.tailMs, 10 do
        local f = juice.sample(ap, t)
        local alive_set = {}
        for _, side in ipairs({"player", "enemy"}) do
            for _, u in ipairs(f.board[side] or {}) do alive_set[u.uid] = true end
        end
        for _, kb in ipairs(ap.knockbacks) do
            local uid = kb.uid
            local p = f.poses[uid]
            local cur = (p and p.knockback and not p.offscreen) and "flying"
                or (alive_set[uid] and p and not p.offscreen) and "alive"
                or "gone"
            local prev = state[uid]
            if prev == "gone" then
                assert(cur == "gone", ("uid %d reappeared at t=%dms after disappearing!"):format(uid, t))
            elseif prev == "flying" then
                assert(cur == "flying" or cur == "gone", ("uid %d snapped back to alive at t=%dms!"):format(uid, t))
            end
            state[uid] = cur
        end
    end
    -- Verify the 3 AoE victims (uids 2, 4, 5) all fly simultaneously in ghosts with zero eviction
    local aoe_faint_ms
    for _, kb in ipairs(ap.knockbacks) do
        if kb.uid == 2 then aoe_faint_ms = kb.launchMs end
    end
    local sim = juice.sample(ap, aoe_faint_ms + 120)
    assert(sim.ghosts[2] and sim.ghosts[4] and sim.ghosts[5], "all 3 simultaneous AoE deaths must coexist in ghosts")
    assert(sim.poses[2].dx < -100, "player AoE victim flies left")
    assert(sim.poses[4].dx > 100 and sim.poses[5].dx > 100, "enemy AoE victims fly right")
    -- Verify all 5 slots (including backline slot 5) clear full bbox past stage edge
    local back5_b = {player = {pet("ant",1,2), pet("ant",2,2), pet("ant",3,2), pet("ant",4,2), pet("ant",5,2)},
        enemy = {pet("fish",6,2), pet("fish",7,2), pet("fish",8,2), pet("fish",9,2), pet("fish",10,2)}}
    local wipe = juice.compile({{type = "faint", uid = 5, side = "player", slot = 5, board = {player = {}, enemy = {}}}}, back5_b, {pace = "comfortable"})
    local end_f = juice.sample(wipe, wipe.cfg.kbSlotDur - 1)
    for s = 1, 5 do
        local p_sx = BATTLE_PLAYER_X[s] + end_f.poses[s].dx * 1.25
        local e_sx = BATTLE_ENEMY_X[s] + end_f.poses[s + 5].dx * 1.25
        assert(p_sx + PORTRAIT_HALF_EXTENT < -STAGE_HALF_W, ("player slot %d did not clear left edge: %f"):format(s, p_sx))
        assert(e_sx - PORTRAIT_HALF_EXTENT > STAGE_HALF_W, ("enemy slot %d did not clear right edge: %f"):format(s, e_sx))
    end
end

-- 11e. Playback modes parity: 1x/2x/3x, Long Frame (400ms), Pause/Resume, Step, Skip, Replay
do
    local mutual_b = turtle.resolve({pet("ant", 1, 2, nil, 3)}, {pet("fish", 2, 2, nil, 3)}, 17)
    -- 1x, 2x, 3x all visibly launch & carry player left off-screen and finish identically
    for speed = 1, 3 do
        local c = battle_ctrl_mod.new({speed = speed})
        assert(c:load(mutual_b.events))
        local saw_kb, max_left = false, 0
        for _ = 1, 400 do
            local f = c:update(0.016)
            eq(c.clock_ms, c.player.clock_ms())
            if f.poses[1] and f.poses[1].knockback then
                saw_kb = true
                if f.poses[1].dx < max_left then max_left = f.poses[1].dx end
            end
            if c.finished then break end
        end
        assert(saw_kb and max_left < -450, ("speed %dx must visibly fly unit off-screen, got %f"):format(speed, max_left))
        assert(c.finished)
        eq(next(c.frame.ghosts), nil)
    end

    -- Long-frame parity (dt = 400ms at 1x and 3x must NOT skip knockback!)
    for _, speed in ipairs({1, 3}) do
        local c = battle_ctrl_mod.new({speed = speed})
        assert(c:load(mutual_b.events))
        local launch_ms = c.plan.knockbacks[1].launchMs
        -- Advance just before launch
        local pre_dt = math.max(0, (launch_ms - 40) / (1000 * speed))
        c:update(pre_dt)
        -- Deliver a 400ms long frame that crosses launch (and at 3x jumps 1200ms past finishMs!)
        local lf = c:update(0.400)
        assert(lf.poses[1] and lf.poses[1].knockback and lf.poses[1].alpha >= 0.9,
            ("long frame 400ms at %dx must visibly launch knockback instead of skipping"):format(speed))
        local prev_dx = lf.poses[1].dx
        local reached_edge = false
        for _ = 1, 60 do
            local f = c:update(0.033)
            if f.poses[1] and f.poses[1].knockback then
                assert(f.poses[1].dx < prev_dx, "anchored knockback must continue moving left")
                prev_dx = f.poses[1].dx
                if BATTLE_PLAYER_X[1] + prev_dx * 1.25 + PORTRAIT_HALF_EXTENT < -STAGE_HALF_W then
                    reached_edge = true
                end
            else
                break
            end
        end
        assert(reached_edge, ("anchored knockback at %dx must clear left stage edge"):format(speed))
    end

    -- Pause / Resume, Step, Skip, and Replay consistency + zero clock drift
    local c = battle_ctrl_mod.new({speed = 1})
    assert(c:load(mutual_b.events))
    local launch_ms = c.plan.knockbacks[1].launchMs
    c:update((launch_ms + 120) / 1000)
    local mid_dx, mid_rot, mid_clock = c.frame.poses[1].dx, c.frame.poses[1].rotZ, c.clock_ms
    eq(mid_clock, c.player.clock_ms())
    assert(c:toggle_pause() == true)
    c:update(0.500) -- paused: zero drift, frozen pose
    eq(c.clock_ms, mid_clock)
    eq(c.player.clock_ms(), mid_clock)
    near(c.frame.poses[1].dx, mid_dx)
    near(c.frame.poses[1].rotZ, mid_rot)
    assert(c:toggle_pause() == false)
    c:update(0.050)
    assert(c.frame.poses[1].dx < mid_dx, "resumed knockback must continue flying left")
    -- Step forward & backward with zero clock drift
    c:step_next()
    eq(c.clock_ms, c.player.clock_ms())
    assert(c.paused == true)
    c:step_prev()
    eq(c.clock_ms, c.player.clock_ms())
    -- Skip cleanly reaches final settled state with zero stuck ghosts
    local skipped = c:skip_to_end()
    assert(c.finished == true and c.paused == true)
    eq(c.clock_ms, c.total_ms)
    eq(c.player.clock_ms(), c.total_ms)
    eq(skipped.cursorSeq, c.plan.endSeq)
    eq(next(skipped.ghosts), nil)
    -- Replay replays the exact same knockback trajectory cleanly
    c:restart(1)
    assert(c.finished == false and c.paused == false and c.clock_ms == 0)
    c:update((launch_ms + 120) / 1000)
    near(c.frame.poses[1].dx, mid_dx, 1e-4)
    near(c.frame.poses[1].rotZ, mid_rot, 1e-4)
end

-- 11f. Regression: surviving attacker taking >= 50% HP damage (e.g., 5 HP taking 3 -> 2 HP) is NOT falsely marked lethal,
-- retains recoil bounce on clash #1, and launches cleanly from clash #2 hitstop when it later dies!
do
    -- Case 1: survives battle completely (5 HP takes 3 damage -> ends alive at 2 HP)
    local surv_b = turtle.resolve({pet("fish", 1, 5, nil, 4)}, {pet("ant", 2, 3, nil, 3)}, 17, catalog)
    local sp = juice.compile(surv_b.events, nil, {pace = "comfortable"})
    for _, kb in ipairs(sp.knockbacks) do
        assert(kb.uid ~= 1, "surviving player fish (5->2 HP) must never receive a knockback")
    end
    local atk1 = sp.beats[2]
    local recoil1 = juice.sample(sp, atk1.startMs + sp.cfg.recoilEnd)
    eq(recoil1.poses[1].knockback, nil)
    eq(recoil1.poses[1].offscreen, nil)
    near(recoil1.poses[1].dx, -10.0, 0.1) -- crisp medium recoil overshoot
    local settled1 = juice.sample(sp, atk1.startMs + sp.cfg.settleEnd)
    near(settled1.poses[1].dx, 0.0, 1e-4)
    eq(settled1.poses[1].alpha, 1)

    -- Case 2: survives clash #1 (>= 50% damage: 5 -> 2 HP), then dies in clash #2 (2 -> 0 HP)
    local two_b = turtle.resolve({pet("fish", 1, 5, nil, 2)}, {pet("pig", 2, 8, nil, 3)}, 17, catalog)
    local tp = juice.compile(two_b.events, nil, {pace = "comfortable"})
    local atk_beats = {}
    for _, beat in ipairs(tp.beats) do
        if beat.commit[1] and beat.commit[1].event.type == "attack" then atk_beats[#atk_beats + 1] = beat end
    end
    assert(#atk_beats == 2, ("expected 2 attack beats, got %d"):format(#atk_beats))
    -- After clash #1: fish is alive at 2 HP with crisp recoil, NOT knocked back or hidden!
    local after1 = juice.sample(tp, atk_beats[1].startMs + tp.cfg.recoilEnd)
    eq(after1.poses[1].knockback, nil)
    eq(after1.poses[1].offscreen, nil)
    near(after1.poses[1].dx, -6.0, 0.1)
    -- Clash #2: fish launches cleanly from clash #2 hitstop!
    local kb_fish
    for _, kb in ipairs(tp.knockbacks) do
        if kb.uid == 1 then kb_fish = kb end
    end
    assert(kb_fish and kb_fish.fromAttack, "fish must launch from clash #2 hitstop")
    eq(kb_fish.launchMs, atk_beats[2].startMs + (atk_beats[2].cues[1].hitstopEnd or tp.cfg.hitstopEnd))
end

-- 11g. Regression: Whale swallow (Deer + Whale vs strong Fish) swallows Deer without knockback,
-- while Whale itself STILL gets off-screen knockback when Whale later faints!
do
    local whale_b = turtle.resolve(
        {pet("deer", 1, 2, nil, 2), pet("whale", 2, 6, nil, 3)},
        {pet("fish", 3, 20, nil, 10)},
        17, catalog
    )
    local wp = juice.compile(whale_b.events, nil, {pace = "comfortable"})
    local swallowed_deer_kb, whale_kb = nil, nil
    for _, kb in ipairs(wp.knockbacks) do
        if kb.uid == 1 then swallowed_deer_kb = kb end
        if kb.uid == 2 then whale_kb = kb end
    end
    eq(swallowed_deer_kb, nil)
    assert(whale_kb ~= nil, "Whale must NOT be marked swallowed and must knockback off-screen when it dies")
    assert(whale_kb.fromAttack, "Whale fatal melee death must launch from hitstop")
    local w_mid = juice.sample(wp, whale_kb.launchMs + 180)
    assert(w_mid.poses[whale_kb.uid] and w_mid.poses[whale_kb.uid].knockback and w_mid.poses[whale_kb.uid].dx < -150,
        "dying Whale must fly off-screen to the left")
end

-- 11h. Regression: classic src/autopets/battle.lua staggered mutual faint launches BOTH units with fromAttack=true from hitstop
do
    local classic = legacy.resolve(
        {{id = "ant", attack = 4, health = 4, level = 1}},
        {{id = "fish", attack = 4, health = 4, level = 1}},
        17,
        {pet_by_id = {ant = {name = "ant", ability = {}}, fish = {name = "fish", ability = {}}},
            token_by_id = {}, rules = {team_size = 5, max_level = 3}}
    )
    local cp = juice.compile(classic.events, classic.events[1].board, {pace = "comfortable"})
    eq(#cp.knockbacks, 2)
    local kb1, kb2 = cp.knockbacks[1], cp.knockbacks[2]
    assert(kb1.fromAttack and kb2.fromAttack, "both mutual-kill units in classic battle.lua must launch from hitstop")
    eq(kb1.launchMs, kb2.launchMs)
    assert(kb1.removeMs ~= kb2.removeMs, "classic battle.lua removes mutual faints in staggered beats")
end

-- 11i. Defensive: player max_clock covers max(kb.finishMs) even with tiny tailMs so has_active_knockbacks() never pins true
do
    local lone = juice.compile(
        {{type = "faint", uid = 1, side = "player", slot = 1, board = {player = {}, enemy = board().enemy}}},
        board(),
        {pace = "comfortable"}
    )
    lone.tailMs = 10 -- artificially shorter than kbSlotDur (440) - faintDur (360) = 80ms
    local pl = juice.player(lone)
    for _ = 1, 60 do pl.update(0.033) end
    eq(pl.has_active_knockbacks(), false)
end

-- 12. O1 Frame-Level Regression Suite: A5.1 Ghost-VFX Elimination, A5.2 Game Feel & ReduceFlash, WS3 due_sounds() Queue
local function collect_due_stream(plan, dt_sec)
    local pl = juice.player(plan)
    local all = {}
    local step = dt_sec or 0.016
    local steps = math.ceil((plan.endMs + plan.tailMs) / (step * 1000)) + 10
    for _ = 1, steps do
        pl.update(step)
        local cues = pl.due_sounds()
        for i = 1, #cues do all[#all + 1] = cues[i] end
    end
    return all
end

-- 12a. Vanilla mutual KO (fish 3/2 vs pig 3/2): ZERO empty-stage glows, ZERO ghost "skill" cues, ZERO empty-stage wait after knockback exit
do
    local b = turtle.resolve({pet("fish", 1, 2, nil, 3)}, {pet("pig", 2, 2, nil, 3)}, 17, catalog)
    local p = juice.compile(b.events, nil, {pace = "comfortable"})
    eq(p.endSeq, #b.events)
    local max_kb_finish = 0
    for _, kb in ipairs(p.knockbacks) do
        if kb.finishMs > max_kb_finish then max_kb_finish = kb.finishMs end
    end
    local result_commit = p.commits[#p.commits]
    eq(result_commit.event.type, "result")
    eq(result_commit.atMs, max_kb_finish) -- transitions immediately when knockbacks clear stage!
    assert(p.tailMs <= 200, ("empty-board tailMs must be trimmed, got %d"):format(p.tailMs))
    for t = 0, p.endMs + p.tailMs, 10 do
        local f = juice.sample(p, t)
        eq(#f.glows, 0)
        for _, g in ipairs(f.glows) do assert(g.color ~= "#FFE08A") end
    end
    local stream = collect_due_stream(p)
    local saw_start, saw_impact, saw_faint, saw_draw = false, false, false, false
    for _, s in ipairs(stream) do
        assert(s.soundKey ~= "skill", "vanilla mutual KO must emit ZERO ghost skill cues")
        if s.soundKey == "start_clash" then saw_start = true end
        if s.soundKey == "impact" then saw_impact = true end
        if s.soundKey == "faint" then saw_faint = true end
        if s.soundKey == "draw" then saw_draw = true end
    end
    assert(saw_start and saw_impact and not saw_faint and saw_draw,
        "vanilla melee mutual KO must emit start_clash, crisp impact, and draw without redundant melee faint stacking")
    -- Step prev/next/skip/replay remain 100% accurate and monotonic
    local pl = juice.player(p)
    for seq = 1, #b.events do eq(pl.step_next().cursorSeq, seq) end
    for seq = #b.events - 1, 0, -1 do eq(pl.step_prev().cursorSeq, seq) end
    eq(pl.skip_to_end().cursorSeq, p.endSeq)
    eq(pl.restart().cursorSeq, 0)
end

-- 12b. No-target faint mutual KO (ant 2/2 vs ant 2/2, plus flamingo/hedgehog/badger/mammoth solo mutual KO): ZERO glows & ZERO ghost "skill" cues
for _, species in ipairs({"ant", "flamingo", "hedgehog", "badger", "mammoth"}) do
    local b = turtle.resolve({pet(species, 1, 2, nil, 3)}, {pet(species, 2, 2, nil, 3)}, 17, catalog)
    local p = juice.compile(b.events, nil, {pace = "comfortable"})
    eq(p.endSeq, #b.events)
    for t = 0, p.endMs + p.tailMs, 10 do
        local f = juice.sample(p, t)
        eq(#f.glows, 0)
    end
    for _, s in ipairs(p.sounds) do
        assert(s.soundKey ~= "skill", ("no-target %s faint must emit ZERO skill SFX"):format(species))
    end
    for _, s in ipairs(collect_due_stream(p)) do
        assert(s.soundKey ~= "skill", ("no-target %s faint due_sounds() must emit ZERO skill cues"):format(species))
    end
end

-- 12c. Tiger copy + nested faint (Tiger + Sheep AND Tiger + Ant + live ally): real skills & Tiger-anchored glows & nested summons/buffs intact!
do
    -- Tiger + Sheep -> 4 Rams summoned (2 from Sheep, 2 from Tiger copy anchored on live Tiger)
    local ts = turtle.resolve({pet("sheep", 1, 2, nil, 1), pet("tiger", 2, 5, nil, 2)}, {pet("fish", 3, 2, nil, 3)}, 17, catalog)
    local tsp = juice.compile(ts.events, nil, {pace = "comfortable"})
    eq(tsp.endSeq, #ts.events)
    local saw_tiger_glow, ram_summons = false, 0
    for _, c in ipairs(tsp.commits) do
        if c.event.type == "summon" and c.event.id == "ram" then ram_summons = ram_summons + 1 end
    end
    assert(ram_summons >= 3, ("expected Tiger+Sheep to summon >= 3 rams, got %d"):format(ram_summons))
    for t = 0, tsp.endMs, 10 do
        local f = juice.sample(tsp, t)
        for _, g in ipairs(f.glows) do
            assert(g.color ~= "#FFE08A", "catch-all pale gold #FFE08A must never be emitted")
            if g.uid == 2 and g.kind == "summon" then saw_tiger_glow = true end
        end
    end
    assert(saw_tiger_glow, "Tiger-copied faint skill must anchor its summon glow on live Tiger uid=2")

    -- Tiger + Ant + live allies -> Ant buffs live ally (zero dead-Ant ghost glow), Tiger copies Ant buff anchored on live Tiger
    local ta = turtle.resolve(
        {pet("ant", 1, 2, nil, 1), pet("tiger", 2, 8, nil, 1), pet("fish", 3, 8, nil, 2)},
        {pet("pig", 4, 2, nil, 3)},
        17, catalog
    )
    local tap = juice.compile(ta.events, nil, {pace = "comfortable"})
    local saw_buff_glow, saw_tiger_buff_glow, saw_dead_ant_glow, saw_buff_sfx = false, false, false, false
    for t = 0, tap.endMs, 10 do
        local f = juice.sample(tap, t)
        for _, g in ipairs(f.glows) do
            if g.uid == 1 then saw_dead_ant_glow = true end
            if g.kind == "buff" and g.color == "#5CE676" then
                saw_buff_glow = true
                if g.uid == 2 then saw_tiger_buff_glow = true end
            end
        end
    end
    for _, s in ipairs(collect_due_stream(tap)) do
        if s.soundKey == "buff" then saw_buff_sfx = true end
    end
    assert(not saw_dead_ant_glow, "dead Ant must never emit an empty-stage ghost glow on its departed tile")
    assert(saw_buff_glow and saw_tiger_buff_glow and saw_buff_sfx, "Ant+Tiger faint buff must emit emerald glow on live target/Tiger and buff SFX")

    -- Flamingo faint buffs 2 allies behind -> guaranteed cross-slot directional emerald buff transfer arc!
    local fl = turtle.resolve(
        {pet("flamingo", 1, 2, nil, 1), pet("fish", 2, 8, nil, 2), pet("pig", 3, 8, nil, 2)},
        {pet("ant", 4, 2, nil, 3)},
        17, catalog
    )
    local flp = juice.compile(fl.events, nil, {pace = "comfortable"})
    local saw_buff_arc = false
    for t = 0, flp.endMs, 10 do
        local f = juice.sample(flp, t)
        for _, a in ipairs(f.arcs) do
            if a.kind == "buff" and a.color == "#5CE676" and a.fromX ~= a.toX then saw_buff_arc = true end
        end
    end
    assert(saw_buff_arc, "Flamingo faint buff to backline ally must emit directional emerald buff transfer arc")
end

-- 12d. Real Hippo & Rhino knock_out triggers stay intact, while Rhino's final empty-enemy knock_out emits ZERO ghost glow
do
    local hippo_b = turtle.resolve({pet("hippo", 1, 8, nil, 4)}, {pet("fish", 2, 2, nil, 2)}, 17, catalog)
    local hp = juice.compile(hippo_b.events, nil, {pace = "comfortable"})
    local saw_hippo_skill, saw_hippo_buff = false, false
    for _, s in ipairs(collect_due_stream(hp)) do
        if s.soundKey == "skill" then saw_hippo_skill = true end
        if s.soundKey == "buff" then saw_hippo_buff = true end
    end
    assert(saw_hippo_skill and saw_hippo_buff, "real Hippo knock_out trigger must emit skill and buff SFX")

    local rhino_b = turtle.resolve({pet("rhino", 1, 10, nil, 6)}, {pet("fish", 2, 2, nil, 2), pet("pig", 3, 2, nil, 2)}, 17, catalog)
    local rp = juice.compile(rhino_b.events, nil, {pace = "comfortable"})
    local saw_proj, saw_snipe_launch = false, false
    for t = 0, rp.endMs, 10 do
        local f = juice.sample(rp, t)
        if #f.projectiles > 0 then saw_proj = true end
    end
    for _, s in ipairs(collect_due_stream(rp)) do
        if s.soundKey == "snipe_launch" then saw_snipe_launch = true end
    end
    assert(saw_proj and saw_snipe_launch, "real Rhino knock_out snipe must render projectile and emit snipe_launch")
    -- After the final enemy (pig) is dead, no ghost skill glow should appear on empty board before result
    local last_res = rp.commits[#rp.commits]
    local pre_res = juice.sample(rp, math.max(0, last_res.atMs - 20))
    eq(#pre_res.glows, 0)
end

-- 12e. Post-wipe legal summon: Honey bee AND Mushroom revive (empty-ally Ant with Mushroom emits ZERO ghost skill glow, clean revive!)
do
    local hb = turtle.resolve({pet("fish", 1, 2, "honey", 3)}, {pet("pig", 2, 2, nil, 3)}, 17, catalog)
    local hp = juice.compile(hb.events, nil, {pace = "comfortable"})
    eq(hp.endSeq, #hb.events)
    local saw_summon_sfx, saw_bee_alive = false, false
    for _, s in ipairs(collect_due_stream(hp)) do
        assert(s.soundKey ~= "skill", "Honey bee summon must not emit ghost skill SFX")
        if s.soundKey == "summon" then saw_summon_sfx = true end
    end
    local end_f = juice.player(hp).skip_to_end()
    eq(end_f.result.outcome, "win")
    if end_f.board.player[1] and end_f.board.player[1].id == "bee" then saw_bee_alive = true end
    assert(saw_summon_sfx and saw_bee_alive, "Honey bee must summon cleanly after wipe and win")

    local mb = turtle.resolve({pet("ant", 1, 2, "mushroom", 3)}, {pet("pig", 2, 2, nil, 3)}, 17, catalog)
    local mp = juice.compile(mb.events, nil, {pace = "comfortable"})
    eq(mp.endSeq, #mb.events)
    local saw_revive_sfx = false
    for _, s in ipairs(collect_due_stream(mp)) do
        assert(s.soundKey ~= "skill", "solo Ant with Mushroom must NOT emit ghost skill SFX for empty buff")
        if s.soundKey == "summon" then saw_revive_sfx = true end
    end
    local mend = juice.player(mp).skip_to_end()
    eq(mend.result.outcome, "win")
    eq(mend.board.player[1].id, "ant")
    eq(mend.board.player[1].health, 1)
    assert(saw_revive_sfx, "Mushroom revive must emit summon SFX")
end

-- 12f. Shield block vs Shield break differentiation + WS3 due_sounds() & battle_controller vm.sound_cues contract
do
    -- Melon absorbs 20 and shatters on attack -> impact + shield_break + shield_block ALL due in same tick without 1-voice swallow!
    local sb = turtle.resolve({pet("fish", 1, 10, nil, 5)}, {pet("pig", 2, 10, "melon", 3)}, 17, catalog)
    local sp = juice.compile(sb.events, nil, {pace = "comfortable"})
    local saw_block_glow, saw_break_glow, saw_shards = false, false, false
    for t = 0, sp.endMs, 10 do
        local f = juice.sample(sp, t)
        for _, g in ipairs(f.glows) do
            if g.kind == "shield_block" and g.color == "#5AC8FF" then saw_block_glow = true end
            if g.kind == "shield_break" and g.color == "#8CE6FF" then saw_break_glow = true end
        end
        for _, d in ipairs(f.dusts) do
            if d.color == "#8CE6FF" or d.color == "#E6FAFF" then saw_shards = true end
        end
    end
    assert(saw_block_glow and saw_break_glow and saw_shards, "Melon hit must render both shield_block shimmer and shield_break shatter + shards")

    -- Verify due_sounds() and battle_controller vm.sound_cues expose complementary cues on the exact impact tick
    local bc = battle_ctrl_mod.new({speed = 1})
    assert(bc:load(sb.events))
    local multi_tick_found, saw_impact_c, saw_break_c, saw_block_c = false, false, false, false
    for _ = 1, 200 do
        bc:update(0.016)
        local vm = bc:view_model()
        assert(type(vm.sound_cues) == "table", "vm.sound_cues must be an array")
        eq(vm.sound_cue, vm.sound_cues[1])
        if #vm.sound_cues >= 2 then multi_tick_found = true end
        for _, c in ipairs(vm.sound_cues) do
            if c.soundKey == "impact" or c.soundKey == "heavy_impact" then saw_impact_c = true end
            if c.soundKey == "shield_break" then saw_break_c = true end
            if c.soundKey == "shield_block" then saw_block_c = true end
        end
        if bc.finished then break end
    end
    assert(multi_tick_found, "due_sounds()/vm.sound_cues must deliver multiple complementary cues without 1-voice occupancy lock")
    assert(saw_impact_c and saw_break_c and saw_block_c, "impact + shield_break + shield_block must all be emitted on Melon hit")
end

-- 12g. Accessibility: reduceFlash explicit & derived from reduceMotion attenuates white flashes, starbursts, and glows
do
    local heavy_f = juice.sample(c_heavy, 335)
    local rf_explicit = juice.sample(c_heavy, 335, {reduceFlash = true})
    local rf_derived = juice.sample(c_heavy, 335, {reduceMotion = true})
    local rf_disabled = juice.sample(c_heavy, 335, {reduceMotion = true, reduceFlash = false})
    eq(heavy_f.poses[2].flashColor, "#FFF4C2")
    eq(juice.sample(c_hit, 335).poses[2].flashColor, "#FFFDF5")
    near(heavy_f.poses[2].flashAlpha, 1.0)
    eq(rf_explicit.poses[2].flashColor, "#FFD89B")
    assert(rf_explicit.poses[2].flashAlpha <= 0.36, "reduceFlash must attenuate hit flash to soft tint")
    assert(rf_explicit.impacts[1].reducedFlash == true and rf_explicit.impacts[1].layers[1].alpha < heavy_f.impacts[1].layers[1].alpha * 0.55)
    -- Derived when reduceMotion=true and reduceFlash=nil
    eq(rf_derived.poses[2].flashColor, "#FFD89B")
    assert(rf_derived.poses[2].flashAlpha <= 0.36 and rf_derived.shake.x == 0 and rf_derived.shake.y == 0)
    -- Explicit reduceFlash=false overrides derivation even with reduceMotion=true
    eq(rf_disabled.poses[2].flashColor, "#FFF4C2")
    near(rf_disabled.poses[2].flashAlpha, 1.0)
    eq(rf_disabled.shake.x, 0)
end

-- 12h. Debuff (Skunk) + Full-board 5v5 multi-kill + 1x/2x/3x + 400ms long-frame parity
do
    local full_b = turtle.resolve(
        {pet("hedgehog", 1, 2, nil, 3), pet("sheep", 2, 3, nil, 2), pet("skunk", 3, 5, nil, 3), pet("tiger", 4, 4, nil, 4), pet("fly", 5, 4, nil, 4)},
        {pet("mosquito", 6, 3, "garlic", 3), pet("fish", 7, 6, "melon", 3), pet("dolphin", 8, 4, nil, 4), pet("ant", 9, 2, "honey", 2), pet("pig", 10, 4, nil, 3)},
        42, catalog
    )
    local fp = juice.compile(full_b.events, nil, {pace = "comfortable"})
    eq(fp.endSeq, #full_b.events)
    local saw_debuff_sfx, saw_debuff_glow, saw_snipe_rot = false, false, false
    for t = 0, fp.endMs, 15 do
        local f = juice.sample(fp, t)
        for _, g in ipairs(f.glows) do
            assert(g.color ~= "#FFE08A", "catch-all pale gold #FFE08A must never appear in 5v5 battles")
            if g.kind == "debuff" and g.color == "#E84A6F" then saw_debuff_glow = true end
        end
        for _, pr in ipairs(f.projectiles) do
            if pr.rotZ and math.abs(pr.rotZ) > 5 then saw_snipe_rot = true end
        end
    end
    for _, s in ipairs(collect_due_stream(fp)) do
        if s.soundKey == "debuff" then saw_debuff_sfx = true end
    end
    assert(saw_debuff_sfx and saw_debuff_glow and saw_snipe_rot, "5v5 battle must render Skunk debuff glow/SFX and rotated Mosquito/Dolphin projectiles")
    for _, speed in ipairs({1, 2, 3}) do
        local bc = battle_ctrl_mod.new({speed = speed})
        assert(bc:load(full_b.events))
        for _ = 1, 800 do
            bc:update(0.033)
            if bc.finished then break end
        end
        assert(bc.finished, ("5v5 battle at %dx must finish cleanly"):format(speed))
        eq(bc.frame.cursorSeq, fp.endSeq)
        eq(bc.frame.result.outcome, full_b.outcome)
    end
    -- 400ms long-frame parity on 5v5 battle
    local lf_bc = battle_ctrl_mod.new({speed = 2})
    assert(lf_bc:load(full_b.events))
    for _ = 1, 100 do
        lf_bc:update(0.400)
        if lf_bc.finished then break end
    end
    assert(lf_bc.finished and lf_bc.frame.cursorSeq == fp.endSeq and lf_bc.frame.result.outcome == full_b.outcome)
end

-- 13. Wave 1B (TASK-57): Force Gradient, Low-HP/Melon Heavy Detection, Snipe/Splash Starbursts, Symmetric Dust & Audio Tail-Reclaim
do
    -- 13a. High-attack Rhino (14/12) vs Melon-shielded Turtle (3/4) + low-HP Cricket (2/2):
    -- True attacker force triggers heavy_impact & weight=3 even when damage is clamped by Melon or low HP!
    local heavy_b = turtle.resolve(
        {pet("rhino", 1, 12, nil, 14), pet("turtle", 2, 4, nil, 3)},
        {pet("turtle", 3, 4, "melon", 3), pet("cricket", 4, 2, nil, 2)},
        202, catalog
    )
    local hp = juice.compile(heavy_b.events, nil, {pace = "comfortable"})
    local saw_heavy_sfx, saw_shield_break, saw_snipe_sfx, saw_non_melee_faint = false, false, false, false
    local melee_kb_ms, non_melee_kb_ms = {}, nil
    for _, kb in ipairs(hp.knockbacks) do
        if kb.fromAttack then melee_kb_ms[#melee_kb_ms + 1] = kb.launchMs
        elseif not non_melee_kb_ms then non_melee_kb_ms = kb.launchMs end
    end
    for _, s in ipairs(hp.sounds) do
        if s.soundKey == "heavy_impact" then saw_heavy_sfx = true end
        if s.soundKey == "shield_break" then saw_shield_break = true end
        if s.soundKey == "snipe" or s.soundKey == "snipe_launch" then saw_snipe_sfx = true end
        if s.soundKey == "faint" then
            for _, mms in ipairs(melee_kb_ms) do
                assert(math.abs(s.atMs - mms) > 2, "melee knockback must not stack redundant faint behind heavy_impact")
            end
            if non_melee_kb_ms and math.abs(s.atMs - non_melee_kb_ms) <= 2 then saw_non_melee_faint = true end
        end
    end
    assert(saw_heavy_sfx and saw_shield_break and saw_snipe_sfx and saw_non_melee_faint,
        "14-Atk Rhino vs Melon Turtle must trigger heavy_impact, shield_break, snipe, and non-melee knockback-synced faint")

    -- Verify weak defender (3-Atk Turtle) does NOT inherit Rhino's 14-Atk crimson lunge trail
    local atk1 = hp.beats[2]
    local snap_f = juice.sample(hp, atk1.startMs + 295)
    assert(snap_f.poses[1].trail and snap_f.poses[1].trail.color == "#FF6E40", "14-Atk Rhino must emit heavy trail")
    assert(snap_f.poses[3].trail and snap_f.poses[3].trail.color ~= "#FF6E40", "3-Atk Turtle must emit light trail, not Rhino heavy trail")

    -- Verify Melon break peak shake >> light 2/2 clash peak shake, and screen_shake=false stays strictly (0,0)
    local peak_heavy_x = 0
    for t = 0, hp.endMs, 16 do
        local f = juice.sample(hp, t)
        if math.abs(f.shake.x) > peak_heavy_x then peak_heavy_x = math.abs(f.shake.x) end
        local fn = juice.sample(hp, t, {screen_shake = false})
        eq(fn.shake.x, 0); eq(fn.shake.y, 0)
        local fr = juice.sample(hp, t, {reduceFlash = true})
        for _, imp in ipairs(fr.impacts) do
            assert(imp.layers[1].alpha <= 0.39, "reduceFlash must cap starburst alpha <= 0.38")
        end
    end
    assert(peak_heavy_x >= 9.0 and peak_heavy_x <= 12.6, ("expected heavy peak shake in [9.0, 12.6], got %.2f"):format(peak_heavy_x))

    -- 13b. Non-melee ranged snipe & Chili splash emit starbursts, and comfortable summon dust is symmetric 2-puff
    local snipe_b = turtle.resolve({pet("beaver", 1, 2, nil, 2)}, {pet("mosquito", 2, 2, nil, 2)}, 101, catalog)
    local sp = juice.compile(snipe_b.events, nil, {pace = "comfortable"})
    local saw_snipe_burst = false
    for t = 0, sp.endMs, 16 do
        for _, imp in ipairs(juice.sample(sp, t).impacts) do
            if imp.kind == "ability" or imp.kind == "snipe" or imp.kind == "skill_hit" then saw_snipe_burst = true end
        end
    end
    assert(saw_snipe_burst, "ranged snipe damage must emit a visible starburst in comfortable pace")

    local sum_p = juice.compile({{type = "summon", side = "player", slot = 1, board = replacement}}, opening, {pace = "comfortable"})
    local sdust = juice.sample(sum_p, 40).dusts
    eq(#sdust, 2)
    assert(sdust[1].x < -50 and sdust[2].x > -50, "comfortable summon dust must symmetrically flank the summoned pet")
end

-- Standalone damage keeps the legacy pose for default, explicit and unknown pace.
do
    local events = {damage(1, 2, 1, 0, board(9, 10), 9)}
    events[1].kind = "ability"
    for _, opts in ipairs({{}, {pace = "legacy"}, {pace = "unavailable"}}) do
        local p = juice.compile(events, board(), opts)
        local pose = juice.sample(p, 0).poses[1]
        eq(p.pace, "legacy")
        near(pose.scaleX, 1.06)
        near(pose.scaleY, 0.94)
        eq(pose.rotZ, 6)
    end
end

-- Lethal Chili splash: one rear starburst and one faint on the launch frame.
do
    local b = turtle.resolve({pet("fish", 1, 12, "chili", 6)},
        {pet("beaver", 2, 20, nil, 2), pet("pig", 3, 1, nil, 1)}, 17)
    local p = juice.compile(b.events, nil, {pace = "comfortable"})
    local beat = p.beats[2]
    local splash, rear
    for _, c in ipairs(beat.cues) do
        if c.dmgKind == "splash" and c.uid == 3 then splash = c end
    end
    for _, kb in ipairs(p.knockbacks) do
        if kb.uid == 3 then rear = kb end
    end
    assert(splash and splash.lethal and rear and not rear.fromAttack, "Chili must knock out the rear pet")
    local stars = {}
    for _, impact in ipairs(juice.sample(p, splash.atMs).impacts) do
        if impact.kind == "splash" then stars[#stars + 1] = impact.x end
    end
    same(stars, {rear.x})

    local scheduled = {}
    for _, sound in ipairs(p.sounds) do
        if sound.soundKey == "faint" and sound.atMs >= beat.startMs and sound.atMs < beat.endMs then
            scheduled[#scheduled + 1] = sound.atMs
        end
    end
    same(scheduled, {rear.launchMs})

    local player = juice.player(p)
    local launch_frame, faint_frames = nil, {}
    for ms = 1, beat.endMs - 1 do
        local frame = player.update(0.001)
        if frame.poses[3] and frame.poses[3].knockback then launch_frame = launch_frame or ms end
        for _, sound in ipairs(player.due_sounds()) do
            if sound.soundKey == "faint" then faint_frames[#faint_frames + 1] = ms end
        end
    end
    eq(launch_frame, rear.launchMs)
    same(faint_frames, {launch_frame})
end

-- Two Chili splashes crossing one long frame must both become visible within the two-star limit.
do
    local b = turtle.resolve({pet("fish", 1, 20, "chili", 6), pet("pig", 2, 1)},
        {pet("beaver", 3, 20, "chili", 6), pet("pig", 4, 1)}, 17)
    local p = juice.compile(b.events, nil, {pace = "comfortable"})
    local splashes = {}
    for _, c in ipairs(p.beats[2].cues) do
        if c.dmgKind == "splash" then splashes[#splashes + 1] = {c.atMs, c.x} end
    end
    same(splashes, {{919, 150}, {1047, -150}})

    local player = juice.player(p)
    local previous, appearances = {}, {}
    local function record(frame)
        assert(#frame.impacts <= 2, "a frame can display at most two starbursts")
        local visible = {}
        for _, impact in ipairs(frame.impacts) do
            if impact.kind == "splash" then
                local x = impact.x
                assert(not visible[x], "duplicate Chili starburst in one frame")
                visible[x] = true
                if not previous[x] then appearances[#appearances + 1] = x end
            end
        end
        previous = visible
    end

    record(player.update(0.75))
    eq(#appearances, 0)
    record(player.update(0.45))
    same(appearances, {150})
    for _ = 1, math.ceil((p.endMs + p.tailMs - player.clock_ms()) / 16) do
        record(player.update(0.016))
    end
    assert(appearances[2] == -150, "second Chili starburst must appear after the long frame")
    eq(#appearances, 2)
end

print("juice tests passed")
