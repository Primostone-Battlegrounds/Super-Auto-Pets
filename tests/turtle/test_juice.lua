package.path = "./src/?.lua;./platform/?.lua;" .. package.path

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
-- Heavy hit (max_loss = 12) -> peak 6px + heavy_impact sound (51049)
local heavy_board = {player = {pet("bison", 1, 20, nil, 12)}, enemy = {pet("boar", 2, 20, nil, 10)}}
local heavy_after = {player = {pet("bison", 1, 10, nil, 12)}, enemy = {pet("boar", 2, 8, nil, 10)}}
local heavy_hit = compile({attack(1, 2), attack(2, 1), damage(2, 1, 12, 0, heavy_after, 8), damage(1, 2, 10, 0, heavy_after, 10)}, heavy_board)
eq(juice.sample(heavy_hit, 196).shake.x, 6)
eq(juice.sample(heavy_hit, 196).shake.y, -3)
same(juice.sample(heavy_hit, 196, {screen_shake = false}).shake, {x = 0, y = 0})
eq(heavy_hit.sounds[1].soundKey, "heavy_impact")
eq(heavy_hit.sounds[1].staticId, 51049)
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

-- 4. Snipe projectile arc, tangent rotZ, trail + snipe audio (40203)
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
eq(shot.sounds[1].staticId, 40203)
eq(juice.sample(shot, 219).cursorSeq, 1)
eq(#juice.sample(shot, 220).projectiles, 0)
eq(juice.sample(shot, 220).cursorSeq, 2)
local glow = juice.sample(compile({{type = "snipe", uid = 1}}), 56).glows[1]
near(glow.scale, 1.42)
near(glow.alpha, .68)

-- 5. Buff 120ms elastic swell pulse + tilt rotZ + buff/debuff sound (50935 / 50941)
local buff_plan = compile({{type = "buff", uid = 1, delta_attack = 2, delta_health = 3}})
local b_apex = juice.sample(buff_plan, 59).poses[1]
local b_land = juice.sample(buff_plan, 119).poses[1]
assert(b_apex.dy > 11 and b_apex.scaleX > 1.08 and b_apex.scaleY > 1.13 and b_apex.rotZ > 4 and b_apex.buffGlow > 0.8)
assert(b_land.scaleX > 1.03 and b_land.scaleY < 0.97 and b_land.rotZ < -2)
eq(buff_plan.sounds[1].soundKey, "buff")
eq(buff_plan.sounds[1].staticId, 50935)
local debuff_plan = compile({{type = "buff", uid = 1, delta_attack = -2, delta_health = 0}})
eq(debuff_plan.sounds[1].soundKey, "debuff")
eq(debuff_plan.sounds[1].staticId, 50941)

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
eq(melon_break.sounds[1].staticId, 40201)
-- Chili splash directional warm-red fire arc (frontline -> backline)
local chili_splash = compile({attack(1, 2), damage(2, 1, 3),
    {type = "damage", kind = "splash", uid = 3, source_uid = 1, health_loss = 5, strike = 1}}, opening)
local arc_frame = juice.sample(chili_splash, 240)
eq(#arc_frame.arcs, 1)
eq(arc_frame.arcs[1].fromX, 50)
eq(arc_frame.arcs[1].toX, 150)
eq(arc_frame.arcs[1].color, "#FF5A36")

-- 7. Faint (pause -> spin-shrink -18 deg * dir) & Summon (3 warm dusts + elastic overshoot)
local empty, replacement = {player = {}, enemy = opening.enemy}, board()
replacement.player[1] = pet("bee", 4)
local cycle = compile({{type = "faint", uid = 1, board = empty},
    {type = "summon", side = "player", slot = 1, board = replacement}})
local f_pause = juice.sample(cycle, 25)
eq(f_pause.poses[1].alpha, 1)
assert(f_pause.poses[1].dy > 0 and f_pause.poses[1].rotZ < 0)
local f_spin = juice.sample(cycle, 199)
assert(f_spin.poses[1].rotZ < -17 and f_spin.poses[1].scaleX < 0.70 and f_spin.poses[1].alpha < 0.05)
eq(f_spin.ghosts[1].unit.id, "ant")
local summon = juice.sample(cycle, 200)
eq(summon.poses[1], nil)
eq(summon.board.player[1].uid, 4)
eq(#summon.dusts, 3)
near(summon.dusts[1].x, -63)
near(summon.dusts[2].w, 15)
near(summon.poses[4].alpha, .30)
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

-- 8. Audio Whitelist Audit (100% of SOUND_HOOKS must belong to the 23 verified IDs in ledger §6)
local verified_whitelist = {
    [50916] = true, [50929] = true, [50937] = true, [50917] = true, [50915] = true,
    [50882] = true, [50936] = true, [51044] = true, [50931] = true, [50888] = true,
    [50935] = true, [50940] = true, [50941] = true, [50930] = true, [50942] = true,
    [50864] = true, [50934] = true, [40113] = true, [51049] = true, [40322] = true,
    [40201] = true, [40203] = true, [51054] = true,
}
eq(juice.sounds, juice.SOUND_HOOKS)
local legacy_hooks = {
    buy = {50916, 0, 100, 90, 4}, sell = {50929, 0, 100, 90, 4}, reroll = {50929, 0, 130, 120, 4},
    freeze = {50937, 0, 100, 90, 4}, merge = {50917, 0, 120, 100, 5}, level_up = {50915, 0, 200, 160, 7},
    feed = {50882, 0, 120, 100, 5}, impact = {50936, 180, 100, 96, 6}, skill = {50937, 0, 120, 90, 3},
    hurt = {50936, 0, 90, 90, 6}, guard = {51044, 0, 90, 90, 7}, faint = {50931, 0, 130, 100, 2},
    summon = {50916, 0, 120, 100, 5}, victory = {50915, 0, 500, 320, 9},
    defeat = {50931, 0, 500, 320, 9}, draw = {50916, 0, 500, 240, 9},
}
for key, expected in pairs(legacy_hooks) do
    local hook = juice.SOUND_HOOKS[key]
    same({hook.staticId, hook.offsetMs, hook.minGapMs, hook.occupancyMs, hook.priority}, expected)
end
local used_ids, hook_count = {}, 0
for key, hook in pairs(juice.SOUND_HOOKS) do
    hook_count = hook_count + 1
    assert(verified_whitelist[hook.staticId], ("unverified audio ID %s for hook %s"):format(tostring(hook.staticId), key))
    used_ids[hook.staticId] = true
end
assert(hook_count >= 28, "expected legacy + v4 sound hooks")
for id in pairs(verified_whitelist) do
    assert(used_ids[id], ("verified ledger audio ID %d missing from SOUND_HOOKS"):format(id))
end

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
assert(p_buy and p_buy.dy > 10 and p_buy.popupText == "-3金币" and p_buy.popupAlpha > 0)
eq(buy_start.lastSound.staticId, 50916)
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
eq(sj.sample().lastSound.staticId, 50915)
sj.update(0.6)

-- freeze & unfreeze
sj.push({kind = "freeze", offer_index = 2, shelf = "pet"})
local fr = sj.update(0.08).slots["pet:2"]
assert(fr.scaleX > 1.04 and fr.glowColor == "#7AD8FF" and fr.popupText == "冻结")
sj.update(0.4)
sj.push({kind = "unfreeze", offer_index = 2, shelf = "pet"})
local uf = sj.update(0.08).slots["pet:2"]
assert(uf.scaleX < 0.96 and uf.popupText == "解冻")
eq(sj.sample().lastSound.staticId, 50864)
sj.update(0.4)

-- sell: lift + shrink + fade + +N金币
sj.push({kind = "sell", slot = 3, gold_delta = 2})
local sl = sj.update(0.14).slots["team:3"]
assert(sl.dy > 10 and sl.alpha < 0.6 and sl.scaleX < 0.85 and sl.popupText == "+2金币")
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
eq(multi.lastSound.staticId, 50934)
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
eq(ingested.lastSound.staticId, 50915)
sj.reset()
eq(sj.is_active(), false)

-- 10. Comfortable battle pace (Turtle v4 default) + legacy zero-regression verification
local c_plan = juice.compile(battle.events, battle.events[1].board, {pace = "comfortable"})
eq(plan.pace, "legacy")
eq(plan.tailMs, 300)
eq(plan.popupDur, 300)
eq(c_plan.pace, "comfortable")
eq(c_plan.tailMs, 560)
eq(c_plan.popupDur, 620)
eq(c_plan.endSeq, plan.endSeq)
assert(c_plan.endMs > plan.endMs, "comfortable pace must give battles more breathing room than legacy")
for k, v in pairs({
    atkDur = 600, windup = 140, lungeEnd = 270, hitstopEnd = 345, recoilEnd = 430, settleEnd = 500,
    popupDur = 620, flashDur = 165, shakeDur = 160, burstDur = 170, snipeDur = 400, summonDur = 420,
    faintDur = 360, buffDur = 340, shiftDur = 260, tailMs = 560,
}) do eq(c_plan.cfg[k], v) end

-- start=520ms with fade in 380..520ms
local c_start = juice.compile({{type = "start", board = board()}}, nil, {pace = "comfortable"})
eq(c_start.endMs, 520)
near(juice.sample(c_start, 380).frontAlpha, 1.0)
near(juice.sample(c_start, 450).frontAlpha, 0.5)
near(juice.sample(c_start, 520).frontAlpha, 0.0)

-- attack=600ms: windup 0..140, lunge 140..270, hitstop 270..345 (75ms), recoil 345..430, settle 430..500, gap 500..600
local c_hit = juice.compile({attack(1, 2), attack(2, 1), damage(2, 1, 3, 0, board(10, 7)),
    damage(1, 2, 2, 0, board(8, 7))}, board(), {pace = "comfortable"})
eq(#c_hit.beats, 1)
eq(c_hit.endMs, 600)
eq(c_hit.beats[1].commit[3].atMs, 270)
eq(c_hit.beats[1].commit[4].atMs, 270)
eq(c_hit.sounds[1].soundKey, "impact")
eq(c_hit.sounds[1].atMs, 270)
eq(juice.sample(c_hit, 269).cursorSeq, 2)
eq(juice.sample(c_hit, 270).cursorSeq, 4)

for _, row in ipairs({
    -- t,   dx,     dy,     scaleX, scaleY, rotZ
    {70,   -2.75,   0.875,  0.975,  1.025,  -2.0},
    {140, -11.0,    3.5,    0.90,   1.10,   -8.0},
    {205,   4.5,    1.75,   1.02,   0.99,    1.5},
    {270,  20.0,   -1.5,    1.22,   0.74,    6.0},
    {344,  20.0,   -1.5,    1.22,   0.74,    6.0},
    {430,  -6.0,    0.0,    0.94,   1.07,   -4.0},
    {500,   0.0,    0.0,    1.0,    1.0,     0.0},
    {550,   0.0,    0.0,    1.0,    1.0,     0.0},
    {599,   0.0,    0.0,    1.0,    1.0,     0.0},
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
eq(juice.sample(c_hit, 270).poses[1].hitstop, true)
eq(juice.sample(c_hit, 344).poses[1].hitstop, true)
eq(juice.sample(c_hit, 345).poses[1].hitstop, nil)
eq(juice.sample(c_hit, 205).poses[1].trail.w, 52)
eq(juice.sample(c_hit, 270).impacts[1].hitstop, true)
eq(juice.sample(c_hit, 344).impacts[1].hitstop, true)
eq(juice.sample(c_hit, 345).impacts[1].hitstop, false)
eq(#juice.sample(c_hit, 439).impacts, 1)
eq(#juice.sample(c_hit, 440).impacts, 0)
near(juice.sample(c_hit, 344).poses[2].flashAlpha, 1.0)
near(juice.sample(c_hit, 390).poses[2].flashAlpha, 0.5)
near(juice.sample(c_hit, 435).poses[2].flashAlpha, 0.0)
eq(juice.sample(c_hit, 290).shake.x, 2)
eq(juice.sample(c_hit, 290).shake.y, -1)
eq(juice.sample(c_hit, 430).shake.x, 0)

-- Heavy impact sound also lands precisely at 270ms
local c_heavy = juice.compile({attack(1, 2), attack(2, 1), damage(2, 1, 12, 0, heavy_after, 8),
    damage(1, 2, 10, 0, heavy_after, 10)}, heavy_board, {pace = "comfortable"})
eq(c_heavy.sounds[1].soundKey, "heavy_impact")
eq(c_heavy.sounds[1].staticId, 51049)
eq(c_heavy.sounds[1].atMs, 270)

-- Popup 620ms: 0..110 pop-in, 110..380 solid hold (320ms still opaque), 380..620 fade, lookback beyond beat.endMs
local c_pop = juice.compile({damage(2, 1, 4, 0, board(10, 6))}, board(), {pace = "comfortable"})
eq(c_pop.endMs, 260)
near(juice.sample(c_pop, 0).popups[1].scale, 0.80)
near(juice.sample(c_pop, 110).popups[1].scale, 1.12)
near(juice.sample(c_pop, 320).popups[1].alpha, 1.0)
near(juice.sample(c_pop, 320).popups[1].scale, 1.0)
near(juice.sample(c_pop, 380).popups[1].alpha, 1.0)
near(juice.sample(c_pop, 500).popups[1].alpha, 0.5)
assert(juice.sample(c_pop, 619).popups[1].alpha > 0 and juice.sample(c_pop, 619).popups[1].alpha < 0.01)
eq(#juice.sample(c_pop, 620).popups, 0)
-- Attack popup emitted at 270ms remains visible after beat.endMs=600ms until 270+620=890ms
near(juice.sample(c_hit, 270 + 320).popups[1].alpha, 1.0)
eq(#juice.sample(c_hit, 270 + 619).popups, 2)
eq(#juice.sample(c_hit, 270 + 620).popups, 0)

-- All standalone comfortable beat durations + result 440ms + tailMs 560ms = 1000ms
for _, pair in ipairs({
    {{type = "damage", uid = 2, source_uid = 1, health_loss = 2}, 260},
    {{type = "snipe", uid = 1, target_uid = 2}, 400},
    {{type = "skill", uid = 1}, 320},
    {{type = "knock_out", uid = 1}, 320},
    {{type = "buff", uid = 1, delta_attack = 1, delta_health = 1}, 340},
    {{type = "perk", uid = 1, perk = "melon"}, 280},
    {{type = "shield", uid = 1, amount = 5}, 280},
    {{type = "summon", side = "player", slot = 1, board = replacement}, 420},
    {{type = "faint", uid = 1, board = empty}, 360},
    {{type = "swallow", uid = 3, source_uid = 2, board = board()}, 340},
    {{type = "transform", uid = 1, board = transformed}, 340},
    {{type = "result", outcome = "win"}, 440},
}) do
    local p_one = juice.compile({pair[1]}, opening, {pace = "comfortable"})
    eq(p_one.endMs, pair[2])
end
local c_res = juice.compile({{type = "result", outcome = "win"}}, board(), {pace = "comfortable"})
eq(c_res.endMs + c_res.tailMs, 1000)

-- 1x / 2x / 3x determinism in comfortable pace: identical final state and event sequence order
for speed = 1, 3 do
    local cp = juice.player(c_plan)
    cp.set_speed(speed)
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

-- Battle controller defaults to comfortable pace and consumes plan.tailMs
local battle_ctrl_mod = require("turtle_battle_controller")
local bctrl = battle_ctrl_mod.new({speed = 1})
assert(bctrl:load(battle.events))
eq(bctrl.plan.pace, "comfortable")
eq(bctrl.plan.tailMs, 560)
eq(bctrl.total_ms, bctrl.plan.endMs + 560)

print("juice tests passed")
