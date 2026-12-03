local M = {SOUND_HOOKS = {}}
for key, row in pairs({
    buy = {50916, 0, 100, 90, 4}, sell = {50929, 0, 100, 90, 4}, reroll = {50929, 0, 130, 120, 4},
    freeze = {50937, 0, 100, 90, 4}, merge = {50917, 0, 120, 100, 5}, level_up = {50915, 0, 200, 160, 7},
    feed = {50882, 0, 120, 100, 5}, impact = {50936, 180, 100, 96, 6}, skill = {50937, 0, 120, 90, 3},
    hurt = {50936, 0, 90, 90, 6}, guard = {51044, 0, 90, 90, 7}, faint = {50931, 0, 130, 100, 2},
    summon = {50916, 0, 120, 100, 5}, victory = {50915, 0, 500, 320, 9}, defeat = {50931, 0, 500, 320, 9},
    draw = {50916, 0, 500, 240, 9}, heavy_impact = {51049, 180, 120, 110, 7}, melee_hit = {40113, 180, 100, 96, 6},
    snipe = {40203, 0, 100, 96, 5}, buff = {50935, 0, 120, 96, 4}, boost = {50940, 0, 90, 80, 4},
    debuff = {50941, 0, 120, 96, 4}, shield_block = {40322, 0, 100, 96, 7}, shield_break = {40201, 0, 140, 120, 7},
    unfreeze = {50864, 0, 100, 80, 4}, select = {50942, 0, 70, 60, 2}, swap = {51054, 0, 90, 80, 3},
    error = {50934, 0, 140, 100, 6}, discard = {50930, 0, 100, 90, 4}, ui_click = {50888, 0, 70, 60, 2},
}) do M.SOUND_HOOKS[key] = {staticId = row[1], offsetMs = row[2], minGapMs = row[3], occupancyMs = row[4], priority = row[5]} end
M.sounds = M.SOUND_HOOKS
local function make_pace(a)
    return {lengths = {start = a[1], attack = a[2], damage = a[3], buff = a[4], perk = a[5], shield = a[5], summon = a[6],
        faint = a[7], skill = a[8], knock_out = a[8], snipe = a[9], swallow = a[10], transform = a[10], result = a[11]},
        startFadeAt = a[12], atkDur = a[2], windup = a[13], lungeEnd = a[14], hitstopEnd = a[15], recoilEnd = a[16], settleEnd = a[17],
        dmgCueDur = a[18], flashDur = a[19], burstDur = a[20], shakeDur = a[21], shakeStep = a[22], splashStep = a[23], splashTail = a[24],
        arcProg = a[25], arcFade = a[26], buffDur = a[4], buff1 = a[27], buff2 = a[28], skillDur = a[8], skillUp = a[29],
        snipeDur = a[9], snipeLag = a[30], summonDur = a[6], sum1 = a[31], sum2 = a[32], faintDur = a[7], faintPause = a[33],
        swalDur = a[34], transDur = a[35], transFade = a[36], shiftDur = a[37],
        popupDur = a[38], popIn = a[39], popSettle = a[40], popFadeAt = a[41], resDur = a[11], tailMs = a[42],
        kbAtkDur = a[43], kbSlotDur = a[44]}
end
M.KNOCKBACK_EXIT_X = 660
local PACES = {
    legacy = make_pace({300, 320, 120, 180, 140, 240, 200, 160, 220, 180, 320, 220, 80, 180, 220, 270, 320, 112, 90, 96, 112, 16, 32, 140, 84, 48, 60, 120, 56, 24, 120, 180, 44, 100, 110, 70, 160, 300, 66, 74, 135, 300, 360, 280}),
    comfortable = make_pace({520, 600, 260, 340, 280, 420, 360, 320, 400, 340, 440, 380, 140, 270, 345, 430, 500, 165, 165, 170, 160, 20, 64, 260, 124, 70, 110, 225, 110, 40, 200, 310, 80, 190, 210, 130, 260, 620, 110, 110, 380, 560, 520, 440}),
}
local direct = {buy = true, sell = true, reroll = true, freeze = true, unfreeze = true, merge = true, level_up = true, feed = true, faint = true, summon = true, swap = true, error = true}
local results = {win = {"victory", "胜利", "#25623A"}, loss = {"defeat", "落败", "#9C2D49"}, draw = {"draw", "平局", "#6F4B2A"}}
local sides, RAD2DEG = {"player", "enemy"}, 180 / math.pi
local function fraction(t, d) return math.max(0, math.min(1, t / d)) end; local function lerp(a, b, u) return a + (b - a) * u end
local function ease(u) return 1 - (1 - u) ^ 3 end; local function ease_io(u) return u < .5 and 4 * u * u * u or 1 - (2 - 2 * u) ^ 3 / 2 end
local function smooth(u) return u * u * (3 - 2 * u) end; local function sign(x) return x > 0 and 1 or x < 0 and -1 or 0 end
local function append(list, entry) list[#list + 1] = entry; return entry end; local function x_at(side, slot) return (side == "player" and -1 or 1) * (50 + 100 * (slot - 1)) end
local function index(board)
    local entries = {}
    for _, side in ipairs(sides) do for slot, unit in ipairs(board[side] or {}) do
        if unit.uid then entries[unit.uid] = {unit = unit, side = side, slot = slot, x = x_at(side, slot)} end
    end end; return entries
end
local function locate(board, side, slot) return ((board[side] or {})[slot] or {}).uid end; local function delta(old, key, new) return old and old.unit[key] and new and new - old.unit[key] end
local function shake_weight(loss, lethal) return (lethal or (loss or 0) >= 8) and 3 or (loss or 0) >= 4 and 2 or 1 end
local function uid_lt(a, b)
    local na, nb = tonumber(a), tonumber(b)
    if na and nb and na ~= nb then return na < nb end
    return tostring(a) < tostring(b)
end
local function normalize(events, opening)
    local records, history, board, before = {}, {}, opening, index(opening)
    for i, e in ipairs(events) do
        local next_board, after = e.board or board, e.board and index(e.board) or before
        local entry = e.type == "summon" or e.type == "transform"
        local uid = e.uid
        if uid == nil then
            if e.type == "summon" then uid = e.board and locate(next_board, e.side, e.slot) or nil
            else uid = locate(entry and next_board or board, e.side, e.slot) end
        end
        local target = e.target_uid or locate(board, e.target_side, e.target_slot)
        local source = e.source_uid or locate(board, e.source_side, e.source_slot)
        local old, new = before[uid] or history[uid], after[uid]
        local health = delta(before[uid], "health", e.board and new and new.unit.health or e.health)
        local loss = e.type == "damage" and (e.amount or e.health_loss or (health and math.max(0, -health)))
        local after_hp = e.health ~= nil and e.health or (new and new.unit.health)
        local lethal = e.type == "damage" and (loss or 0) > 0
            and ((after_hp ~= nil and after_hp <= 0)
                or (after_hp == nil and before[uid] and before[uid].unit.health and loss >= before[uid].unit.health))
        local r = append(records, {event = e, kind = e.type, seq = e.seq or (records[i - 1] and records[i - 1].seq + 1 or 1),
            uid = uid, target = target, source = source, actor = entry and new or old or new,
            aim = before[target] or history[target], origin = before[source] or history[source], old = old,
            board = next_board, moves = {}, removed = {}, loss = loss, lethal = lethal or false,
            atk = e.delta_attack or e.attack_amount or delta(before[uid], "attack", new and new.unit.attack),
            hp = e.delta_health or e.health_amount or (e.type == "buff" and e.amount) or health})
        if e.board then
            for id, a in pairs(before) do
                history[id] = a
                if not after[id] then r.repositioned = true; append(r.removed, a) end
            end
            table.sort(r.removed, function(a, b) return uid_lt(a.unit.uid, b.unit.uid) end)
            for id, b in pairs(after) do
                local a = before[id]
                if a and a.x ~= b.x then append(r.moves, {from = a, to = b}) end
                if not a or a.x ~= b.x or a.unit.id ~= b.unit.id then r.repositioned = true end
            end
            table.sort(r.moves, function(a, b) return a.to.x < b.to.x end)
        end
        board, before = next_board, after
    end
    return records
end
local function reciprocal(a, b)
    return b and a.kind == "attack" and b.kind == "attack" and not (a.repositioned or b.repositioned or a.event.extra or b.event.extra)
        and a.event.strike ~= nil and a.event.strike == b.event.strike
        and a.uid and a.target and a.uid ~= a.target and a.uid == b.target and a.target == b.uid
end
local function follows(a, d)
    return d and d.kind == "damage" and not d.repositioned and a.uid and a.target and d.uid
        and d.event.strike == a.event.strike and a.uid == d.source
        and (a.target == d.uid or (d.actor and a.aim and d.actor.side == a.aim.side))
end
local function add_cue(beat, r, at, kind, duration, key)
    local actor, target = r.actor, r.aim or r.origin
    return append(beat.cues, {kind = kind, atMs = at, durMs = duration, seq = r.seq, uid = r.uid,
        targetUid = r.target or r.source, side = actor and actor.side or r.event.side,
        fromSlot = actor and actor.slot or r.event.slot, toSlot = target and target.slot or actor and actor.slot,
        x = actor and actor.x, targetX = target and target.x, soundKey = key})
end
local colors, priorities = {loss = "#B62644", shield = "#215B9A", gain = "#236435", debuff = "#793B77", state = "#482D0B"}, {loss = 4, shield = 3, gain = 2, debuff = 2, state = 1}
local prompts = {attack = "出击", damage = "受击", skill = "技能", knock_out = "击倒", snipe = "狙击"}
local perk_cn = {melon = "西瓜甲", garlic = "大蒜甲", coconut = "椰盾", chili = "辣椒", meat_bone = "肉骨", steak = "牛排", mushroom = "蘑菇", honey = "蜂蜜", cake = "蛋糕", peanut = "花生", bread = "面包"}
local function popup_text(c)
    if c.label == "loss" then return "−" .. c.value elseif c.label == "shield" then return "盾 " .. c.value end
    if c.label == "gain" or c.label == "debuff" then
        local atk, hp = c.atk ~= 0 and ("攻%+d"):format(c.atk) or nil, c.hp ~= 0 and ("命%+d"):format(c.hp) or nil
        return atk and hp and atk .. " " .. hp or atk or hp or "属性变化"
    end; return c.text
end
local function popup(plan, beat, r, at, label, value, caption, atk, hp)
    local c = add_cue(beat, r, at, "popup", plan.popupDur)
    c.label, c.value, c.text, c.atk, c.hp = label, value, caption, atk, hp
    c.color, c.priority, c.text = colors[label], priorities[label], popup_text(c)
end
local function emit(plan, beat, r, at, paired, impact)
    local e, k, cfg = r.event, r.kind, plan.cfg
    local result, absorbed = k == "result" and results[e.outcome], e.blocked or e.absorbed or 0
    local has_arc = k == "snipe" and r.actor and r.aim and r.actor.x and r.aim.x
    local buff_key = k == "buff" and (((r.atk or 0) < 0 or ((r.hp or 0) < 0 and (r.atk or 0) == 0)) and "debuff"
        or ((r.atk or 0) ~= 0 or (r.hp or 0) ~= 0) and "buff") or nil
    local perk_break = k == "perk" and e.perk == nil and (e.previous_perk == "melon" or e.previous_perk == "coconut")
    local key = result and result[1] or (has_arc and "snipe")
        or ((k == "skill" or k == "knock_out" or k == "snipe") and "skill")
        or (perk_break and "shield_break") or buff_key
        or (k == "damage" and (absorbed > 0 and "guard" or (r.loss or 0) > 0 and (not impact or at > impact.atMs) and "hurt"))
        or (direct[k] and k) or nil
    append(plan.commits, append(beat.commit, {atMs = at, seq = r.seq, board = r.board, event = e}))
    local c = add_cue(beat, r, at, k, k == "damage" and cfg.dmgCueDur or cfg.lengths[k] or 0, key)
    c.paired, c.value, c.absorbed, c.old, c.lethal = paired, r.loss, absorbed, r.old, r.lethal
    c.atk, c.hp, c.weight = r.atk or 0, r.hp or 0, k == "damage" and shake_weight(r.loss, r.lethal) or nil
    c.splashFromX = k == "damage" and e.kind == "splash" and (c.side == "player" and -50 or 50) or nil
    c.text = e.text or e.reason or e.ability or e.trigger or prompts[k]
    if k == "snipe" and not (c.x and c.targetX) then c.kind, c.durMs = "skill", cfg.skillDur end
    if key then append(plan.sounds, {atMs = at, seq = r.seq, soundKey = key, staticId = M.SOUND_HOOKS[key].staticId,
            battleId = e.battleId or e.battle_id or plan.battleId, result = result and true or nil,
            requestId = e.requestId, impactSeq = key == "hurt" and impact and impact.seq or nil}) end
    if k == "damage" then
        if (r.loss or 0) > 0 then popup(plan, beat, r, at, "loss", r.loss) end
        if absorbed > 0 then popup(plan, beat, r, at, "shield", absorbed) end
        if (r.loss or 0) <= 0 and absorbed == 0 then popup(plan, beat, r, at, "state", nil, c.text) end
    elseif k == "buff" then
        local atk, hp = r.atk or 0, r.hp or 0
        local label = (atk < 0 or hp < 0 and atk == 0) and "debuff" or "gain"
        if #tostring(math.abs(atk)) + #tostring(math.abs(hp)) > 3 and atk ~= 0 and hp ~= 0 then
            popup(plan, beat, r, at, label, nil, nil, atk, 0); popup(plan, beat, r, at, hp < 0 and "debuff" or "gain", nil, nil, 0, hp)
        else popup(plan, beat, r, at, label, nil, nil, atk, hp) end
    elseif k == "perk" then local pk = e.perk or e.previous_perk; popup(plan, beat, r, at, "state", e.perk, e.perk_name or perk_cn[pk] or pk or "装备变化")
    elseif k == "shield" and e.amount then popup(plan, beat, r, at, "shield", e.amount) end
    for _, uid in pairs({r.uid, r.target, r.source}) do local mv = plan.shifts[uid]; if mv then mv.durMs = math.min(mv.durMs, at - mv.atMs) end end
    for _, move in ipairs(r.moves) do
        local from, to = move.from, move.to
        plan.shifts[to.unit.uid] = append(beat.cues, {kind = "shift", atMs = at, durMs = cfg.shiftDur, seq = r.seq,
            uid = to.unit.uid, side = to.side, fromSlot = from.slot, toSlot = to.slot, value = from.x - to.x})
    end
    return c
end
function M.compile(events, openingBoard, opts)
    local first, pace = events[1], opts and opts.pace
    local cfg = PACES[pace] or PACES.legacy
    local opening = openingBoard or (first and first.type == "start" and first.board) or {}
    local plan = {openingBoard = opening, beats = {}, sounds = {}, commits = {}, shifts = {}, knockbacks = {}, endMs = 0, endSeq = 0,
        pace = PACES[pace] and pace or "legacy", cfg = cfg, popupDur = cfg.popupDur, tailMs = cfg.tailMs}
    local records, i = normalize(events, opening), 1
    local first_removed, removed_order, swallowed, attack_lethal, last_attack_beat = {}, {}, {}, {}, {}
    local function note_removals(r, at)
        if r.kind == "swallow" then
            if r.target ~= nil then swallowed[r.target] = true end
            for _, old in ipairs(r.removed) do
                if old.unit.uid ~= nil then swallowed[old.unit.uid] = true end
            end
            if r.target == nil and #r.removed == 0 and r.uid ~= nil then swallowed[r.uid] = true end
            return
        end
        for _, old in ipairs(r.removed) do
            local id = old.unit.uid
            if id ~= nil and not first_removed[id] and not swallowed[id] then
                first_removed[id] = {uid = id, atMs = at, seq = r.seq, old = old}
                append(removed_order, id)
            end
        end
        if r.kind == "faint" and r.uid ~= nil and r.old and not first_removed[r.uid] and not swallowed[r.uid] then
            first_removed[r.uid] = {uid = r.uid, atMs = at, seq = r.seq, old = r.old}
            append(removed_order, r.uid)
        end
    end
    for _, e in ipairs(events) do plan.battleId = e.battleId or e.battle_id or plan.battleId end
    while i <= #records do
        local a, b, at = records[i], records[i + 1], plan.endMs
        local paired = reciprocal(a, b)
        local duration = a.kind == "snipe" and not (a.actor and a.aim) and cfg.skillDur or cfg.lengths[a.kind] or 0
        local beat = append(plan.beats, {startMs = at, endMs = at + duration, commit = {}, cues = {}})
        local a_cue = emit(plan, beat, a, at, paired); note_removals(a, at); i = i + 1
        local b_cue
        if paired then b_cue = emit(plan, beat, b, at, true); note_removals(b, at); i = i + 1 end
        if a.kind == "attack" and a.actor and a.aim then
            local atk_cues = {}
            if a.uid ~= nil then atk_cues[a.uid], last_attack_beat[a.uid] = a_cue, beat end
            if paired and b.uid ~= nil then atk_cues[b.uid], last_attack_beat[b.uid] = b_cue, beat end
            local impact = add_cue(beat, a, at + cfg.lungeEnd, "impact", math.max(cfg.burstDur, cfg.shakeDur), "impact")
            impact.paired, impact.weight = paired, 1
            local snd = append(plan.sounds, {atMs = impact.atMs, seq = a.seq, soundKey = "impact", staticId = M.SOUND_HOOKS.impact.staticId})
            local n, hit, first_d, max_loss, lethal = 0, impact.atMs, nil, 0, false
            while follows(a, records[i]) or (paired and follows(b, records[i]))
                or (records[i] and records[i].kind == "perk" and not records[i].repositioned
                    and records[i].event.perk == nil and records[i].event.strike == a.event.strike) do
                local d = records[i]
                if d.kind == "perk" then emit(plan, beat, d, hit, nil, impact); note_removals(d, hit); i = i + 1
                else
                    local mutual = n == 1 and paired and first_d.source == d.uid and first_d.uid == d.source
                    if n > 0 and not mutual then hit = hit + cfg.splashStep end
                    if (d.loss or 0) > max_loss then max_loss = d.loss end
                    if d.lethal then
                        lethal = true
                        if d.uid ~= nil then
                            attack_lethal[d.uid] = {uid = d.uid, beat = beat, hitstopEnd = at + cfg.hitstopEnd,
                                dmgAt = hit, seq = d.seq, old = d.old or d.actor, attackCue = atk_cues[d.uid]}
                        end
                    end
                    emit(plan, beat, d, hit, nil, impact); note_removals(d, hit); first_d, n, i = first_d or d, n + 1, i + 1
                    beat.endMs = math.max(beat.endMs, hit + cfg.splashTail)
                end
            end
            impact.value, impact.lethal, impact.weight = max_loss, lethal, shake_weight(max_loss, lethal)
            if max_loss >= 10 then impact.soundKey, snd.soundKey, snd.staticId = "heavy_impact", "heavy_impact", M.SOUND_HOOKS.heavy_impact.staticId end
        end
        plan.endMs, plan.endSeq = beat.endMs, beat.commit[#beat.commit].seq
    end
    local hs = cfg.hitstopEnd - cfg.lungeEnd
    for _, id in ipairs(removed_order) do
        if not swallowed[id] then
            local rem, al = first_removed[id], attack_lethal[id]
            local from_atk = al ~= nil and rem.atMs >= al.beat.endMs
                and (last_attack_beat[id] == nil or last_attack_beat[id] == al.beat)
            local launchMs, flyDur, attackCue
            if from_atk and al.attackCue then
                launchMs, flyDur, attackCue = al.hitstopEnd, cfg.kbAtkDur, al.attackCue
                attackCue.lethalLaunchAt = launchMs
            elseif from_atk then
                launchMs, flyDur = al.dmgAt + hs, cfg.kbSlotDur
            else
                launchMs, flyDur = rem.atMs, cfg.kbSlotDur
            end
            append(plan.knockbacks, {uid = id, side = rem.old.side, slot = rem.old.slot, x = rem.old.x, old = rem.old,
                seq = rem.seq, launchMs = launchMs, removeMs = rem.atMs, flyDur = flyDur, finishMs = launchMs + flyDur,
                fromAttack = attackCue ~= nil, attackCue = attackCue})
            attack_lethal[id] = nil
        end
    end
    local final_board = plan.commits[#plan.commits] and plan.commits[#plan.commits].board or opening
    local final_present = index(final_board)
    local leftover = {}
    for id in pairs(attack_lethal) do append(leftover, id) end
    table.sort(leftover, uid_lt)
    for _, id in ipairs(leftover) do
        local al = attack_lethal[id]
        local still_alive = final_present[id] and (final_present[id].unit.health or 0) > 0
        if al and al.old and not swallowed[id] and not still_alive then
            local launchMs = al.attackCue and al.hitstopEnd or (al.dmgAt + hs)
            local flyDur = al.attackCue and cfg.kbAtkDur or cfg.kbSlotDur
            if al.attackCue then al.attackCue.lethalLaunchAt = launchMs end
            append(plan.knockbacks, {uid = id, side = al.old.side, slot = al.old.slot, x = al.old.x, old = al.old,
                seq = al.seq, launchMs = launchMs, removeMs = math.huge, flyDur = flyDur, finishMs = launchMs + flyDur,
                fromAttack = al.attackCue ~= nil, attackCue = al.attackCue})
        end
    end
    table.sort(plan.knockbacks, function(a, b)
        if a.launchMs ~= b.launchMs then return a.launchMs < b.launchMs end
        if a.seq ~= b.seq then return a.seq < b.seq end
        return uid_lt(a.uid, b.uid)
    end)
    plan.shifts = nil; return plan
end
local function pose() return {dx = 0, dy = 0, scaleX = 1, scaleY = 1, rotZ = 0, alpha = 1, flashAlpha = 0} end
local function contact(c, width)
    local d, gap = sign(c.targetX - c.x), math.abs(c.targetX - c.x)
    return d, math.max(0, c.paired and gap / 2 - (width / 2 - 3) or gap - (width - 6)) * d
end
local function attack_pose(p, c, t, width, cfg)
    local d, dx = contact(c, width)
    if t < cfg.windup then local u = (t / cfg.windup) ^ 2; p.dx, p.dy, p.scaleX, p.scaleY, p.rotZ = -11 * d * u, 3.5 * u, 1 - .10 * u, 1 + .10 * u, -8 * d * u
    elseif t < cfg.lungeEnd then
        local u = ease_io((t - cfg.windup) / (cfg.lungeEnd - cfg.windup))
        p.dx, p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(-11 * d, dx, u), 3.5 * (1 - u), lerp(.90, 1.14, u), lerp(1.10, .88, u), lerp(-8 * d, 11 * d, u)
        p.trail = {x = c.x + p.dx - 26 * d, y = 44 + p.dy, w = 52, h = 9, alpha = .68, color = "#FFD76B", shape = 106025}
    elseif t < cfg.hitstopEnd then p.dx, p.dy, p.scaleX, p.scaleY, p.rotZ, p.hitstop = dx, -1.5, 1.22, .74, 6 * d, true
    elseif c.lethalLaunchAt then return
    elseif t < cfg.recoilEnd then local u = ease((t - cfg.hitstopEnd) / (cfg.recoilEnd - cfg.hitstopEnd)); p.dx, p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(dx, -6 * d, u), lerp(-1.5, 2, math.sin(u * math.pi)), lerp(1.22, .94, u), lerp(.74, 1.07, u), lerp(6 * d, -4 * d, u)
    elseif t < cfg.settleEnd then local u = 1 - smooth((t - cfg.recoilEnd) / (cfg.settleEnd - cfg.recoilEnd)); p.dx, p.dy, p.scaleX, p.scaleY, p.rotZ = -6 * d * u, 0, 1 - .06 * u, 1 + .07 * u, -4 * d * u end
end
local function knockback_pose(p, kb, age, width)
    local u = fraction(age, kb.flyDur)
    local out_dir = kb.side == "player" and -1 or 1
    local start_dx, start_dy, start_rot, start_sx, start_sy = 0, 0, 0, 1, 1
    if kb.fromAttack and kb.attackCue then
        local d, cdx = contact(kb.attackCue, width)
        start_dx, start_dy, start_rot, start_sx, start_sy = cdx, -1.5, 6 * d, 1.22, 0.74
    end
    local end_dx = out_dir * M.KNOCKBACK_EXIT_X - kb.x
    local hx = u * (1.25 - 0.25 * u)
    local dist_ratio = math.min(1, math.abs(end_dx - start_dx) / 600)
    local v_up, grav = 280 + 80 * dist_ratio, 320 + 95 * dist_ratio
    local spin = 280 + 180 * dist_ratio
    local rot_blend = ease(math.min(1, u * 4))
    p.dx = lerp(start_dx, end_dx, hx)
    p.dy = start_dy * (1 - u) + v_up * u - grav * u * u
    p.rotZ = start_rot * (1 - rot_blend) + out_dir * spin * u
    if kb.fromAttack then
        local su = ease(math.min(1, u / 0.16))
        p.scaleX, p.scaleY = lerp(start_sx, 0.98, su), lerp(start_sy, 0.98, su)
    elseif u < 0.10 then
        local su = ease(u / 0.10)
        p.scaleX, p.scaleY = lerp(1, 1.08, su), lerp(1, 0.92, su)
    else
        local su = ease(math.min(1, (u - 0.10) / 0.18))
        p.scaleX, p.scaleY = lerp(1.08, 0.98, su), lerp(0.92, 0.98, su)
    end
    p.alpha, p.knockback, p.launchMs, p.offscreen = 1, true, kb.launchMs, false
end
local waves = {{{0, 0}, {2, -1}, {-2, 1}, {1, -1}, {-1, 0}, {1, 0}, {0, 0}, {0, 0}},
    {{0, 0}, {4, -2}, {-3, 2}, {2, -1}, {-2, 1}, {1, 0}, {-1, 0}, {0, 0}},
    {{0, 0}, {6, -3}, {-5, 3}, {4, -2}, {-3, 1}, {2, -1}, {-1, 0}, {0, 0}}}
local function projectile(x0, x1, u) return lerp(x0, x1, u), 44 + 200 * u * (1 - u), math.atan(200 * (1 - 2 * u), x1 - x0) * RAD2DEG end
local function effect(f, c, t, width, present, carry, active_atk, active_kb, cfg)
    local k, x, uid, hs = c.kind, c.x, c.uid, cfg.hitstopEnd - cfg.lungeEnd
    if k == "start" then f.frontAlpha = 1 - fraction(t - cfg.startFadeAt, cfg.lengths.start - cfg.startFadeAt); return end
    if not x and k ~= "shift" then return end
    local p, departing = f.poses[uid], k == "swallow" and t < cfg.swalDur
    if not p and c.old and (departing or carry and k == "damage" and (c.value or 0) > 0 and not present[uid]) then
        p = pose(); f.poses[uid], f.ghosts[uid] = p, c.old
    end
    if k == "attack" and p and c.targetX then active_atk[uid] = t < cfg.settleEnd; attack_pose(p, c, t, width, cfg)
    elseif k == "damage" and t < cfg.dmgCueDur then
        local fd = cfg.flashDur
        if c.splashFromX and c.splashFromX ~= x and #f.arcs < 2 then append(f.arcs, {fromX = c.splashFromX, toX = x, y = 44, progress = ease(fraction(t, cfg.arcProg)), alpha = 1 - fraction(t - cfg.arcFade, cfg.dmgCueDur - cfg.arcFade), color = "#FF5A36", core = "#FFD166"}) end
        if t < fd and p and (c.value or 0) > 0 then
            p.flashColor, p.flashAlpha = "#FFFDF5", math.max(p.flashAlpha, t < hs and 1 or 1 - fraction(t - hs, fd - hs))
            if not active_atk[uid] and not active_kb[uid] then local j, kd = 1 - t / fd, c.side == "player" and -1 or 1; p.dx, p.rotZ, p.scaleX, p.scaleY = p.dx + 4.5 * kd * math.sin(t * .16) * j, p.rotZ - 6 * kd * j, p.scaleX + .06 * j, p.scaleY - .06 * j end
        end
        if t < fd and p and c.absorbed > 0 then local h = fd / 2; p.shieldColor, p.shieldScale = "#BCEBFF", 1 + .20 * (1 - math.abs(t - h) / h) end
    elseif k == "impact" and t < cfg.burstDur and #f.impacts < 2 then
        local d, dx = contact(c, width)
        local u, center, boost = ease(t / cfg.burstDur), x + dx + d * (width / 2 - 3), c.weight == 3 and 1.20 or 1
        local alpha = t < hs and .58 or .50 * (1 - (t - hs) / (cfg.burstDur - hs))
        append(f.impacts, {x = center, y = 44, weight = c.weight or 1, hitstop = t < hs, layer = "back", layers = {
            {shape = 106025, w = lerp(22, 52 * boost, u), h = lerp(22, 38 * boost, u), color = "#FFD76B", alpha = alpha},
            {shape = 106025, w = lerp(18, 38 * boost, u), h = lerp(18, 28 * boost, u), color = "#FFFDF5", alpha = alpha * .88}}})
    elseif k == "buff" and p and not active_kb[uid] then
        local sd = c.side == "enemy" and -1 or 1
        if (c.atk or 0) < 0 or ((c.hp or 0) < 0 and (c.atk or 0) == 0) then local u = fraction(t, cfg.buffDur); p.dy, p.rotZ = p.dy - 5 * math.sin(u * math.pi), p.rotZ - 5 * sd * (1 - u)
        elseif t < cfg.buff1 then local u = ease(t / cfg.buff1); p.dy, p.scaleX, p.scaleY, p.rotZ, p.buffGlow = p.dy + 13 * u, lerp(1, 1.10, u), lerp(1, 1.15, u), p.rotZ + 5 * sd * u, u
        elseif t < cfg.buff2 then local u = smooth((t - cfg.buff1) / (cfg.buff2 - cfg.buff1)); p.dy, p.scaleX, p.scaleY, p.rotZ, p.buffGlow = p.dy + lerp(13, -2, u), lerp(1.10, 1.05, u), lerp(1.15, .95, u), p.rotZ + lerp(5, -3, u) * sd, 1 - u
        else local u = smooth((t - cfg.buff2) / (cfg.buffDur - cfg.buff2)); p.dy, p.scaleX, p.scaleY, p.rotZ = p.dy + lerp(-2, 0, u), lerp(1.05, 1, u), lerp(.95, 1, u), p.rotZ + lerp(-3, 0, u) * sd end
    elseif (k == "skill" or k == "knock_out") and #f.glows < 2 then
        local up, u = t < cfg.skillUp, t < cfg.skillUp and t / cfg.skillUp or (t - cfg.skillUp) / (cfg.skillDur - cfg.skillUp)
        append(f.glows, {uid = uid, x = x, y = 44, shape = 107012, color = "#FFE08A",
            scale = up and lerp(1, 1.42, u) or lerp(1.42, 1.10, u), alpha = up and lerp(.20, .68, u) or lerp(.68, 0, u)})
    elseif k == "snipe" and #f.projectiles < 2 then
        local px, py, rot = projectile(x, c.targetX, t / cfg.snipeDur)
        local tx, ty, trot = projectile(x, c.targetX, fraction(t - cfg.snipeLag, cfg.snipeDur))
        local tx2, ty2 = projectile(x, c.targetX, fraction(t - 2 * cfg.snipeLag, cfg.snipeDur))
        append(f.projectiles, {x = px, y = py, w = 13, h = 13, rotZ = rot, color = "#FFAA48",
            trail = {x = tx, y = ty, w = 22, h = 7, rotZ = trot}, tail = {x = tx2, y = ty2, alpha = .38}})
    elseif k == "summon" then
        local sd, up = c.side == "enemy" and -1 or 1, t < cfg.sum1
        local u = up and t / cfg.sum1 or (t < cfg.sum2 and (t - cfg.sum1) / (cfg.sum2 - cfg.sum1) or (t - cfg.sum2) / (cfg.summonDur - cfg.sum2))
        if p and up then local eu = ease(u); p.alpha, p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(.30, 1, u), lerp(18, -3, eu), lerp(.76, 1.12, eu), lerp(.68, .90, eu), lerp(-6, 4, eu) * sd
        elseif p and t < cfg.sum2 then local su = smooth(u); p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(-3, 4, su), lerp(1.12, .96, su), lerp(.90, 1.06, su), lerp(4, -2, su) * sd
        elseif p and t < cfg.summonDur then local su = smooth(u); p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(4, 0, su), lerp(.96, 1, su), lerp(1.06, 1, su), lerp(-2, 0, su) * sd end
        if (up or carry) and #f.dusts <= 3 then
            local du = carry and 0 or u; local eu = ease(du); local size = 1 + .85 * eu
            for i = -1, 1 do append(f.dusts, {x = x + (13 + 11 * eu) * i, y = 44 - (i == 0 and 9 or 6) + 5 * eu,
                w = (i == 0 and 15 or 11) * size, h = (i == 0 and 11 or 8) * size, alpha = 1 - du, shape = 106025, color = i == 0 and "#FFF3D1" or "#F5D8A3"}) end
        end
    elseif k == "shift" and p and not active_kb[uid] then p.dx = p.dx + c.value * (1 - smooth(t / cfg.shiftDur))
    elseif departing and p and c.old then
        local u, distance = t / cfg.swalDur, (c.targetX or x) - x
        p.dx, p.alpha, p.scaleX, p.rotZ = sign(distance) * math.min(22, math.abs(distance)) * ease(u), 1 - u, 1 - .40 * u, sign(distance) * 14 * u; p.scaleY = p.scaleX
        if present[uid] then p.dx = p.dx + x - present[uid].x end
    elseif k == "transform" and p then
        p.scaleX = lerp(.80, 1, ease(fraction(t, cfg.transDur))); p.scaleY, p.previousId, p.previousAlpha = p.scaleX, c.old and c.old.unit.id, 1 - fraction(t, cfg.transFade)
    end
end
local function popups(f, pending, cfg)
    table.sort(pending, function(a, b) return a.priority > b.priority or a.priority == b.priority and a.order < b.order end)
    local rise, fade = cfg.popupDur - cfg.popIn, cfg.popupDur - cfg.popFadeAt
    for _, c in ipairs(pending) do
        if #f.popups == 4 then break end
        local lanes = {[98] = true, [137] = true}
        for _, placed in ipairs(f.popups) do if math.abs(placed.x - c.x) < 104 then placed.lane = placed.lane or 137; placed.y, lanes[placed.lane] = placed.lane, false end end
        if lanes[98] or lanes[137] then
            local t = c.age; c.lane = not lanes[137] and 98 or not lanes[98] and 137 or nil
            c.floatY = 16 * ease(fraction(t - cfg.popIn, rise))
            c.y = c.lane or (t < cfg.popIn and lerp(90, 112, ease(t / cfg.popIn)) or lerp(112, 130, ease((t - cfg.popIn) / rise)))
            c.scale = t < cfg.popIn and lerp(.80, 1.12, ease(t / cfg.popIn)) or lerp(1.12, 1, smooth(fraction(t - cfg.popIn, cfg.popSettle)))
            c.alpha, c.w, c.h, c.fontSize, c.text = 1 - fraction(t - cfg.popFadeAt, fade), 96, 38, 18, popup_text(c)
            c.plateColor, c.plateAlpha, c.icon = "#FFF5DA", .96, c.label == "state" and c.value or 107015
            append(f.popups, c)
        end
    end
end
local function sample(plan, t, opts, limit, previous, anchors)
    local cfg = plan.cfg or PACES.legacy
    local f = {cursorSeq = 0, board = plan.openingBoard, poses = {}, shake = {x = 0, y = 0}, frontAlpha = 0,
        ghosts = {}, glows = {}, projectiles = {}, impacts = {}, arcs = {}, dusts = {}, popups = {}}
    local pending, merged, active_atk, active_kb = {}, {}, {}, {}
    local width, no_shake = (opts and opts.portraitWidth) or 66, opts and (opts.reduceMotion or opts.screen_shake == false)
    for _, c in ipairs(plan.commits) do
        if c.atMs > t or (limit and c.seq > limit) then break end
        f.cursorSeq, f.board, f.event = c.seq, c.board, c.event
        local outcome, result = c.event.outcome, results[c.event.outcome]
        if result and c.event.type == "result" then
            local age = limit and cfg.resDur or t - c.atMs
            f.result = {outcome = outcome, dy = -8 * (1 - ease(fraction(age, 200))),
                scale = outcome == "win" and 1 + .04 * (1 - math.abs(2 * fraction(age, 120) - 1)) or 1,
                edgeAlpha = outcome == "loss" and lerp(.25, 1, fraction(age, 160)) or nil, text = result[2], color = result[3]}
        end
    end
    local present = index(f.board)
    for uid in pairs(present) do f.poses[uid] = pose() end
    if limit then return f end
    for _, kb in ipairs(plan.knockbacks or {}) do
        local anchored = anchors and anchors[kb.uid]
        local age = anchored and ((anchors._vclock or t) - anchored) or (t - kb.launchMs)
        if age >= 0 and age < kb.flyDur then
            active_kb[kb.uid] = true
            local p = f.poses[kb.uid]
            if not p then
                p = pose()
                f.poses[kb.uid], f.ghosts[kb.uid] = p, kb.old
            end
            knockback_pose(p, kb, age, width)
            if present[kb.uid] and present[kb.uid].x ~= kb.x then p.dx = p.dx + kb.x - present[kb.uid].x end
        elseif age >= kb.flyDur and present[kb.uid] then
            active_kb[kb.uid] = true
            local p = f.poses[kb.uid]
            local out_dir = kb.side == "player" and -1 or 1
            p.dx, p.alpha, p.knockback, p.offscreen = out_dir * M.KNOCKBACK_EXIT_X - present[kb.uid].x, 0, true, true
        end
    end
    local pop_win = plan.popupDur or cfg.popupDur
    for _, beat in ipairs(plan.beats) do
        if beat.startMs > t then break end
        if beat.endMs + pop_win > t or (previous and beat.endMs > previous) then
            for _, c in ipairs(beat.cues) do
                local age = t - c.atMs
                local flash = c.kind == "damage" and cfg.flashDur or c.kind == "impact" and cfg.burstDur or c.kind == "summon" and cfg.sum1
                local carry = flash and previous and previous < c.atMs and age >= flash
                if c.kind == "popup" and c.x and not f.result and age >= 0 and age < c.durMs then
                    local key = c.x .. c.label .. (c.text and c.value == nil and c.text or "")
                    local last = merged[key]
                    if type(c.value) == "number" and last and c.atMs - last.atMs <= 100 then
                        last.value, last.age, last.atMs = last.value + c.value, age, c.atMs
                    else
                        local p = {}; for field, v in pairs(c) do p[field] = v end
                        p.age, p.order, merged[key] = age, #pending + 1, p; append(pending, p)
                    end
                elseif age >= 0 and (age < c.durMs or carry) then
                    local at = carry and c.kind ~= "summon" and 0 or age
                    effect(f, c, at, width, present, carry, active_atk, active_kb, cfg)
                    if age < cfg.shakeDur and not no_shake and (c.kind == "impact" or (c.kind == "damage" and (c.value or 0) > 0)) then
                        local w = (waves[c.weight or 2] or waves[2])[math.floor(age / cfg.shakeStep) + 1]
                        local direction = c.targetX and (c.kind == "impact" and sign(c.targetX - c.x) or sign((c.x or 0) - c.targetX))
                            or (c.side == "player" and -1 or 1)
                        if math.abs(w[1]) > math.abs(f.shake.x) then f.shake.x, f.shake.y = w[1] * direction, w[2] end
                    end
                end
            end
        end
    end
    popups(f, pending, cfg); return f
end
function M.sample(plan, timeMs, opts) return sample(plan, math.max(0, timeMs), opts) end
function M.player(plan, opts)
    local p, clock, vclock, real, speed, paused, position, next_sound = {}, 0, 0, 0, 1, false, 0, 1
    local active, occupied, last, settled, requests, heard_impact, anchors = nil, 0, {}, {}, {}, nil, {}
    local max_clock = (plan.endMs or 0) + (plan.tailMs or 300)
    for _, kb in ipairs(plan.knockbacks or {}) do
        if kb.finishMs and kb.finishMs > max_clock then max_clock = kb.finishMs end
    end
    local frame = sample(plan, 0, opts, 0)
    local function render(limit, previous)
        anchors._vclock = vclock
        frame = sample(plan, clock, opts, limit, previous, anchors)
        while plan.commits[position + 1] and plan.commits[position + 1].seq <= frame.cursorSeq do position = position + 1 end
        return frame
    end
    local function play(skip)
        local best, confirmed = nil, {}
        while plan.sounds[next_sound] and plan.sounds[next_sound].atMs <= clock do
            local s = plan.sounds[next_sound]; next_sound = next_sound + 1
            local h, battle = M.SOUND_HOOKS[s.soundKey], s.battleId or plan
            if (not skip or s.result) and not (s.result and settled[battle]) and not requests[s.requestId]
                and not (s.impactSeq and s.impactSeq == heard_impact) and real - (last[s.soundKey] or -math.huge) >= h.minGapMs
                and (not active or real >= occupied or h.priority > M.SOUND_HOOKS[active.soundKey].priority)
                and (not best or h.priority > M.SOUND_HOOKS[best.soundKey].priority) then best = s end
            if s.requestId then confirmed[s.requestId] = true end
        end
        for id in pairs(confirmed) do requests[id] = true end
        if best then
            active, last[best.soundKey], occupied = best, real, real + M.SOUND_HOOKS[best.soundKey].occupancyMs
            if best.result then settled[best.battleId or plan] = true end
            if best.soundKey == "impact" or best.soundKey == "heavy_impact" then heard_impact = best.seq end
        end
    end
    function p.active_sound() return active end
    function p.clock_ms() return clock end
    function p.is_paused() return paused end
    function p.get_speed() return speed end
    function p.has_active_knockbacks()
        for _, kb in ipairs(plan.knockbacks or {}) do
            local anchored = anchors[kb.uid]
            local age = anchored and (vclock - anchored) or (clock - kb.launchMs)
            if age >= 0 and age < kb.flyDur then return true end
        end
        return false
    end
    function p.set_speed(a, b) local n = b or a; assert(n == 1 or n == 2 or n == 3); speed = n end
    function p.toggle_pause() paused, active = not paused, nil; return paused end
    local function step(offset)
        paused, active, heard_impact, anchors = true, nil, nil, {}
        position = math.max(0, math.min(#plan.commits, position + offset))
        local c = plan.commits[position]; clock, vclock, next_sound = c and c.atMs or 0, c and c.atMs or 0, 1
        while c and plan.sounds[next_sound] and plan.sounds[next_sound].atMs <= clock do next_sound = next_sound + 1 end
        return render(c and c.seq or 0)
    end
    p.step_next, p.step_prev = function() return step(1) end, function() return step(-1) end
    function p.skip_to_end() active, clock, vclock, paused, anchors = nil, max_clock, max_clock, true, {}; play(true); return render(plan.endSeq) end
    function p.restart() clock, vclock, speed, paused, position, next_sound, active, heard_impact, settled, anchors = 0, 0, 1, false, 0, 1, nil, nil, {}, {}; return render(0) end
    function p.update(a, b)
        local dt = math.max(0, b or a) * 1000; real = real + dt
        if paused then return frame end
        local previous = position == 0 and -1 or clock
        local step_ms = dt * speed
        clock = math.min(max_clock, clock + step_ms)
        vclock = vclock + step_ms
        if dt >= 2000 then
            anchors = {}
        elseif dt > 0 then
            for _, kb in ipairs(plan.knockbacks or {}) do
                if previous < kb.launchMs and clock >= kb.launchMs then
                    local overshoot = clock - kb.launchMs
                    if overshoot > kb.flyDur * 0.25 then
                        anchors[kb.uid] = vclock - kb.flyDur * 0.12
                    end
                elseif anchors[kb.uid] and (vclock - anchors[kb.uid]) >= kb.flyDur then
                    anchors[kb.uid] = nil
                end
            end
        end
        play(false); return render(nil, previous)
    end
    return p
end
return M
