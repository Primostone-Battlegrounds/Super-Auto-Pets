local M = {SOUND_HOOKS = {}}
for key, row in pairs({
    buy = {50916, 0, 100, 90, 4}, sell = {50929, 0, 100, 90, 4}, reroll = {50929, 0, 130, 120, 4},
    freeze = {50937, 0, 100, 90, 4}, merge = {50917, 0, 120, 100, 5}, level_up = {50915, 0, 200, 160, 7},
    feed = {50882, 0, 120, 100, 5}, impact = {50936, 180, 100, 96, 6}, skill = {50937, 0, 120, 90, 3},
    hurt = {50936, 0, 90, 90, 6}, guard = {51044, 0, 90, 90, 7}, faint = {50931, 0, 130, 100, 2},
    summon = {50916, 0, 120, 100, 5}, victory = {50915, 0, 500, 320, 9},
    defeat = {50931, 0, 500, 320, 9}, draw = {50916, 0, 500, 240, 9},
}) do
    M.SOUND_HOOKS[key] = {staticId = row[1], offsetMs = row[2], minGapMs = row[3], occupancyMs = row[4], priority = row[5]}
end
local lengths = {start = 300, attack = 320, damage = 120, buff = 140, perk = 140, shield = 140, summon = 220,
    faint = 180, skill = 160, knock_out = 160, snipe = 220, swallow = 180, transform = 180, result = 320}
local direct = {buy = true, sell = true, reroll = true, freeze = true, merge = true, level_up = true,
    feed = true, faint = true, summon = true}
local results = {win = {"victory", "胜利", "#25623A"}, loss = {"defeat", "落败", "#9C2D49"}, draw = {"draw", "平局", "#6F4B2A"}}
local sides = {"player", "enemy"}
local function fraction(t, d) return math.max(0, math.min(1, t / d)) end
local function lerp(a, b, u) return a + (b - a) * u end; local function ease(u) return 1 - (1 - u)^3 end
local function smooth(u) return u*u*(3 - 2*u) end; local function sign(x) return x > 0 and 1 or x < 0 and -1 or 0 end
local function append(list, entry) list[#list + 1] = entry; return entry end; local function x_at(side, slot) return (side == "player" and -1 or 1) * (50 + 100*(slot - 1)) end
local function index(board)
    local entries = {}
    for _, side in ipairs(sides) do for slot, unit in ipairs(board[side] or {}) do
        if unit.uid then entries[unit.uid] = {unit = unit, side = side, slot = slot, x = x_at(side, slot)} end
    end end
    return entries
end
local function locate(board, side, slot) return ((board[side] or {})[slot] or {}).uid end
local function delta(old, key, new) return old and old.unit[key] and new and new-old.unit[key] end
local function normalize(events, opening)
    local records, history, board, before = {}, {}, opening, index(opening)
    for i, e in ipairs(events) do
        local next_board = e.board or board
        local after = e.board and index(e.board) or before
        local entry = e.type == "summon" or e.type == "transform"
        local uid = e.uid or locate(entry and next_board or board, e.side, e.slot)
        local target = e.target_uid or locate(board, e.target_side, e.target_slot)
        local source = e.source_uid or locate(board, e.source_side, e.source_slot)
        local old, new = before[uid] or history[uid], after[uid]
        local health = delta(before[uid], "health", e.board and new and new.unit.health or e.health)
        local r = append(records, {event = e, kind = e.type, seq = e.seq or (records[i-1] and records[i-1].seq + 1 or 1),
            uid = uid, target = target, source = source, actor = entry and new or old or new,
            aim = before[target] or history[target], origin = before[source] or history[source], old = old, board = next_board, moves = {},
            loss = e.health_loss or (e.type == "damage" and health and math.max(0, -health)),
            atk = e.attack_amount or delta(before[uid], "attack", new and new.unit.attack),
            hp = e.health_amount or (e.type == "buff" and e.amount) or health})
        if e.board then
            for id, a in pairs(before) do
                history[id] = a
                if not after[id] then r.repositioned = true end
            end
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
local colors = {loss = "#B62644", shield = "#215B9A", gain = "#236435", debuff = "#793B77", state = "#482D0B"}
local priorities = {loss = 4, shield = 3, gain = 2, debuff = 2, state = 1}
local prompts = {attack = "出击", damage = "受击", skill = "技能", knock_out = "击倒", snipe = "狙击"}
local function popup_text(c)
    if c.label == "loss" then return "−" .. c.value end
    if c.label == "shield" then return "盾 " .. c.value end
    if c.label == "gain" or c.label == "debuff" then
        local atk = c.atk ~= 0 and ("攻%+d"):format(c.atk) or nil
        local hp = c.hp ~= 0 and ("命%+d"):format(c.hp) or nil
        return atk and hp and atk .. " " .. hp or atk or hp or "属性变化"
    end
    return c.text
end
local function popup(beat, r, at, label, value, caption, atk, hp)
    local c = add_cue(beat, r, at, "popup", 300)
    c.label, c.value, c.text, c.atk, c.hp = label, value, caption, atk, hp
    c.color, c.priority, c.text = colors[label], priorities[label], popup_text(c)
end
local function emit(plan, beat, r, at, paired, impact)
    local e, k = r.event, r.kind
    local result = k == "result" and results[e.outcome]
    local absorbed = e.absorbed or 0
    local key = result and result[1] or ((k == "skill" or k == "knock_out" or k == "snipe") and "skill")
        or (k == "damage" and (absorbed > 0 and "guard" or (r.loss or 0) > 0 and (not impact or at > impact.atMs) and "hurt"))
        or (direct[k] and k) or nil
    append(plan.commits, append(beat.commit, {atMs = at, seq = r.seq, board = r.board, event = e}))
    local c = add_cue(beat, r, at, k, k == "damage" and 112 or lengths[k] or 0, key)
    c.paired, c.value, c.absorbed, c.old = paired, r.loss, absorbed, r.old
    c.text = e.text or e.reason or e.ability or e.trigger or prompts[k]
    if k == "snipe" and not (c.x and c.targetX) then c.kind, c.durMs = "skill", 160 end
    if key then append(plan.sounds, {atMs = at, seq = r.seq, soundKey = key, staticId = M.SOUND_HOOKS[key].staticId,
            battleId = e.battleId or e.battle_id or plan.battleId, result = result and true or nil,
            requestId = e.requestId, impactSeq = key == "hurt" and impact and impact.seq or nil}) end
    if k == "damage" then
        if (r.loss or 0) > 0 then popup(beat, r, at, "loss", r.loss) end
        if absorbed > 0 then popup(beat, r, at, "shield", absorbed) end
        if (r.loss or 0) <= 0 and absorbed == 0 then popup(beat, r, at, "state", nil, e.reason or (r.loss == 0 and "格挡" or c.text)) end
    elseif k == "buff" then
        local atk, hp = r.atk or 0, r.hp or 0
        local label = (atk < 0 or hp < 0 and atk == 0) and "debuff" or "gain"
        if #tostring(math.abs(atk)) + #tostring(math.abs(hp)) > 3 and atk ~= 0 and hp ~= 0 then
            popup(beat, r, at, label, nil, nil, atk, 0)
            popup(beat, r, at, hp < 0 and "debuff" or "gain", nil, nil, 0, hp)
        else
            popup(beat, r, at, label, nil, nil, atk, hp)
        end
    elseif k == "perk" then
        popup(beat, r, at, "state", e.perk, e.perk_name or e.perk or e.previous_perk or "装备变化")
    elseif k == "shield" and e.amount then popup(beat, r, at, "shield", e.amount) end
    for _, uid in pairs({r.uid, r.target, r.source}) do
        local move = plan.shifts[uid]
        if move then move.durMs = math.min(move.durMs, at-move.atMs) end
    end
    for _, move in ipairs(r.moves) do
        local from, to = move.from, move.to
        plan.shifts[to.unit.uid] = append(beat.cues, {kind = "shift", atMs = at, durMs = 160, seq = r.seq, uid = to.unit.uid,
            side = to.side, fromSlot = from.slot, toSlot = to.slot, value = from.x-to.x})
    end
end
function M.compile(events, openingBoard)
    local first = events[1]
    local opening = openingBoard or (first and first.type == "start" and first.board) or {}
    local plan = {openingBoard = opening, beats = {}, sounds = {}, commits = {}, shifts = {}, endMs = 0, endSeq = 0}
    local records = normalize(events, opening)
    for _, e in ipairs(events) do plan.battleId = e.battleId or e.battle_id or plan.battleId end
    local i = 1
    while i <= #records do
        local a, b, at = records[i], records[i+1], plan.endMs
        local paired = reciprocal(a, b)
        local duration = a.kind == "snipe" and not (a.actor and a.aim) and 160 or lengths[a.kind] or 0
        local beat = append(plan.beats, {startMs = at, endMs = at + duration, commit = {}, cues = {}})
        emit(plan, beat, a, at, paired)
        i = i + 1
        if paired then emit(plan, beat, b, at, true); i = i + 1 end
        if a.kind == "attack" and a.actor and a.aim then
            local impact = add_cue(beat, a, at + M.SOUND_HOOKS.impact.offsetMs, "impact", 112, "impact")
            impact.paired = paired
            append(plan.sounds, {atMs = impact.atMs, seq = a.seq, soundKey = "impact", staticId = M.SOUND_HOOKS.impact.staticId})
            local n, hit, first = 0, impact.atMs
            while follows(a, records[i]) or (paired and follows(b, records[i]))
                or (records[i] and records[i].kind == "perk" and records[i].event.perk == nil and records[i].event.strike == a.event.strike
                    and (records[i].uid == a.uid or records[i].uid == a.target)) do
                local d = records[i]
                if d.kind == "perk" then
                    emit(plan, beat, d, impact.atMs, nil, impact); i = i + 1
                else
                    local mutual = n == 1 and paired and first.source == d.uid and first.uid == d.source
                    if n > 0 and not mutual then hit = hit + 32 end
                    emit(plan, beat, d, hit, nil, impact)
                    first, n, i = first or d, n + 1, i + 1
                    beat.endMs = math.max(beat.endMs, hit + 140)
                end
            end
        end
        plan.endMs, plan.endSeq = beat.endMs, beat.commit[#beat.commit].seq
    end
    plan.shifts = nil
    return plan
end
local function pose() return {dx = 0, dy = 0, scaleX = 1, scaleY = 1, alpha = 1, flashAlpha = 0} end
local function contact(c, width)
    local d, gap = sign(c.targetX-c.x), math.abs(c.targetX-c.x)
    local travel = c.paired and gap/2 - (width/2 - 3) or gap - (width - 6)
    return d, math.max(0, travel)*d
end
local function attack_pose(p, c, t, width)
    local d, dx = contact(c, width)
    if t < 80 then
        local u = (t/80)^2
        p.dx, p.dy, p.scaleX, p.scaleY = -10*d*u, 3*u, 1-.06*u, 1+.06*u
    elseif t < 180 then
        local u = ease((t-80)/100)
        p.dx, p.dy, p.scaleX, p.scaleY = lerp(-10*d, dx, u), 3*(1-u), lerp(.94, 1.10, u), lerp(1.06, .90, u)
        p.trail = {x = c.x+p.dx-25*d, y = 44+p.dy, w = 50, h = 8, alpha = .62, color = "#FFD76B", shape = 106025}
    elseif t < 212 then
        local u = ease((t-180)/32)
        p.dx, p.scaleX, p.scaleY = dx-14*d*u, lerp(1.10, 1.16, u), lerp(.90, .78, u)
    elseif t < 260 then
        local u = smooth((t-212)/48)
        p.dx, p.scaleX, p.scaleY = lerp(dx-14*d, -4*d, u), lerp(1.16, .97, u), lerp(.78, 1.04, u)
    else
        local u = 1 - smooth((t-260)/60)
        p.dx, p.scaleX, p.scaleY = -4*d*u, 1-.03*u, 1+.04*u
    end
end
local wave = {{0,0}, {4,-2}, {-3,2}, {2,-1}, {-2,1}, {1,0}, {-1,0}, {0,0}}
local function projectile(x0, x1, u) return lerp(x0, x1, u), 44 + 184*u*(1-u) end
local function effect(f, c, t, width, present, carry)
    local k, x, uid = c.kind, c.x, c.uid
    if k == "start" then f.frontAlpha = 1 - fraction(t-220, 80); return end
    if not x and k ~= "shift" then return end
    local p, departing = f.poses[uid], k == "faint" or k == "swallow" and t < 100
    if not p and c.old and (departing or carry and k == "damage" and (c.value or 0) > 0
        and not locate(f.board, c.side, c.fromSlot)) then
        for id, old in pairs(f.ghosts) do
            if old.x == x then f.poses[id], f.ghosts[id] = nil, nil end
        end
        p = pose()
        f.poses[uid], f.ghosts[uid] = p, c.old
    end
    if k == "attack" and p and c.targetX then attack_pose(p, c, t, width)
    elseif k == "damage" and t < 90 then
        if p and (c.value or 0) > 0 then p.flashColor, p.flashAlpha = "#FFFDF5", math.max(p.flashAlpha, 1-fraction(t-32, 58)) end
        if p and c.absorbed > 0 then p.shieldColor, p.shieldScale = "#BCEBFF", 1+.20*(1-math.abs(t-45)/45) end
    elseif k == "impact" and t < 80 and #f.impacts < 2 then
        local d, dx = contact(c, width)
        local u, center = ease(t/80), x+dx+d*(width/2-3)
        append(f.impacts, {x = center, y = 44, layers = {
            {shape = 106025, w = lerp(20, 48, u), h = lerp(20, 34, u), color = "#FFD76B", alpha = .75*(1-t/80)},
            {shape = 106025, w = lerp(20, 36, u), h = lerp(20, 26, u), color = "#FFFDF5", alpha = .75*(1-t/80)}}})
    elseif (k == "skill" or k == "knock_out") and #f.glows < 2 then
        local up, u = t < 56, t < 56 and t/56 or (t-56)/104
        append(f.glows, {uid = uid, x = x, y = 44, shape = 107012, color = "#FFE08A",
            scale = up and lerp(1, 1.42, u) or lerp(1.42, 1.10, u), alpha = up and lerp(.20, .68, u) or lerp(.68, 0, u)})
    elseif k == "snipe" and #f.projectiles < 2 then
        local px, py = projectile(x, c.targetX, t/220)
        local tx, ty = projectile(x, c.targetX, fraction(t-24, 220))
        append(f.projectiles, {x = px, y = py, w = 12, h = 12, color = "#FFAA48", trail = {x = tx, y = ty, w = 20, h = 6}})
    elseif k == "summon" then
        local up, u = t < 120, t < 120 and t/120 or (t-120)/100
        if p and up then p.alpha, p.scaleX, p.scaleY = lerp(.35, 1, u), lerp(.82, 1.04, u), lerp(.72, 1.08, u)
        elseif p and t < 220 then p.scaleX, p.scaleY = lerp(1.04, 1, u), lerp(1.08, 1, u) end
        if (up or carry) and #f.dusts <= 3 then
            u = carry and 0 or u
            local size = 1+.8*ease(u)
            for i = -1, 1 do
                append(f.dusts, {x = x+13*i, y = 44-(i == 0 and 9 or 6), w = (i == 0 and 14 or 10)*size,
                    h = (i == 0 and 10 or 8)*size, alpha = 1-u, shape = 106025, color = i == 0 and "#FFF3D1" or "#F5D8A3"})
            end
        end
    elseif k == "shift" and p then p.dx = p.dx + c.value*(1-smooth(t/160))
    elseif departing and p and c.old then
        local u = t/(k == "faint" and 180 or 100)
        if k == "faint" then
            p.alpha, p.scaleX, p.scaleY = 1-u, 1-.14*u, 1-.28*u
            p.dy = t < 100 and -8*ease(t/100) or lerp(-8, -2, ease((t-100)/80))
        else
            local distance = (c.targetX or x)-x
            p.dx, p.alpha, p.scaleX = sign(distance)*math.min(22, math.abs(distance))*ease(u), 1-u, 1-.40*u
            p.scaleY = p.scaleX
        end
        if present[uid] then p.dx = p.dx + x-present[uid].x end
    elseif k == "transform" and p then
        p.scaleX = lerp(.80, 1, ease(fraction(t, 110)))
        p.scaleY, p.previousId, p.previousAlpha = p.scaleX, c.old and c.old.unit.id, 1-fraction(t, 70)
    end
end
local function popups(f, pending)
    table.sort(pending, function(a, b) return a.priority > b.priority or a.priority == b.priority and a.order < b.order end)
    for _, c in ipairs(pending) do
        if #f.popups == 4 then break end
        local lanes = {[98] = true, [137] = true}
        for _, placed in ipairs(f.popups) do
            if math.abs(placed.x-c.x) < 104 then
                placed.lane = placed.lane or 137
                placed.y, lanes[placed.lane] = placed.lane, false
            end
        end
        if lanes[98] or lanes[137] then
            local t = c.age
            c.lane = not lanes[137] and 98 or not lanes[98] and 137 or nil
            c.y = c.lane or (t < 66 and lerp(92, 113, ease(t/66)) or t < 135 and lerp(113, 108, (t-66)/69)
                or lerp(108, 134, ease((t-135)/165)))
            c.scale = t < 66 and lerp(.86, 1.08, t/66) or lerp(1.08, 1, fraction(t-66, 69))
            c.alpha, c.w, c.h, c.fontSize, c.text = 1-fraction(t-135, 165), 96, 38, 18, popup_text(c)
            c.plateColor, c.plateAlpha, c.icon = "#FFF5DA", .96, c.label == "state" and c.value or 107015
            append(f.popups, c)
        end
    end
end
local function sample(plan, t, opts, limit, previous)
    local f = {cursorSeq = 0, board = plan.openingBoard, poses = {}, shake = {x = 0, y = 0}, frontAlpha = 0,
        ghosts = {}, glows = {}, projectiles = {}, impacts = {}, dusts = {}, popups = {}}
    local pending, merged, width = {}, {}, (opts and opts.portraitWidth) or 66
    for _, c in ipairs(plan.commits) do
        if c.atMs > t or (limit and c.seq > limit) then break end
        f.cursorSeq, f.board, f.event = c.seq, c.board, c.event
        local outcome, result = c.event.outcome, results[c.event.outcome]
        if result and c.event.type == "result" then
            local age = limit and 320 or t-c.atMs
            f.result = {outcome = outcome, dy = -8*(1-ease(fraction(age, 200))),
                scale = outcome == "win" and 1+.04*(1-math.abs(2*fraction(age, 120)-1)) or 1,
                edgeAlpha = outcome == "loss" and lerp(.25, 1, fraction(age, 160)) or nil,
                text = result[2], color = result[3]}
        end
    end
    local present = index(f.board)
    for uid in pairs(present) do f.poses[uid] = pose() end
    if limit then return f end
    for _, beat in ipairs(plan.beats) do
        if beat.startMs > t then break end
        if beat.endMs + 300 > t or (previous and beat.endMs > previous) then
            for _, c in ipairs(beat.cues) do
                local age = t-c.atMs
                local flash = c.kind == "damage" and 90 or c.kind == "impact" and 80 or c.kind == "summon" and 120
                local carry = flash and previous and previous < c.atMs and age >= flash
                if c.kind == "popup" and c.x and not f.result and age >= 0 and age < c.durMs then
                    local key = c.x .. c.label .. (c.text and c.value == nil and c.text or "")
                    local last = merged[key]
                    if type(c.value) == "number" and last and c.atMs-last.atMs <= 100 then
                        last.value, last.age, last.atMs = last.value+c.value, age, c.atMs
                    else
                        local p = {}
                        for field, v in pairs(c) do p[field] = v end
                        p.age, p.order, merged[key] = age, #pending+1, p
                        append(pending, p)
                    end
                elseif age >= 0 and (age < c.durMs or carry) then
                    local at = carry and c.kind ~= "summon" and 0 or age
                    effect(f, c, at, width, present, carry)
                    if age < 112 and not (opts and opts.reduceMotion) and (c.kind == "impact" or (c.kind == "damage" and (c.value or 0) > 0)) then
                        local w = wave[math.floor(age/16)+1]
                        local direction = c.targetX and (c.kind == "impact" and sign(c.targetX-c.x) or sign((c.x or 0)-c.targetX))
                            or (c.side == "player" and -1 or 1)
                        if math.abs(w[1]) > math.abs(f.shake.x) then f.shake.x, f.shake.y = w[1]*direction, w[2] end
                    end
                end
            end
        end
    end
    popups(f, pending)
    return f
end
function M.sample(plan, timeMs, opts) return sample(plan, math.max(0, timeMs), opts) end
function M.player(plan, opts)
    local p, clock, real, speed, paused, position, next_sound = {}, 0, 0, 1, false, 0, 1
    local active, occupied, last, settled, requests, heard_impact = nil, 0, {}, {}, {}, nil
    local frame = sample(plan, 0, opts, 0)
    local function render(limit, previous)
        frame = sample(plan, clock, opts, limit, previous)
        while plan.commits[position+1] and plan.commits[position+1].seq <= frame.cursorSeq do position = position+1 end
        return frame
    end
    local function play(skip)
        local best, confirmed = nil, {}
        while plan.sounds[next_sound] and plan.sounds[next_sound].atMs <= clock do
            local s = plan.sounds[next_sound]; next_sound = next_sound+1
            local h, battle = M.SOUND_HOOKS[s.soundKey], s.battleId or plan
            if (not skip or s.result) and not (s.result and settled[battle]) and not requests[s.requestId]
                and not (s.impactSeq and s.impactSeq == heard_impact)
                and real-(last[s.soundKey] or -math.huge) >= h.minGapMs
                and (not active or real >= occupied or h.priority > M.SOUND_HOOKS[active.soundKey].priority)
                and (not best or h.priority > M.SOUND_HOOKS[best.soundKey].priority) then best = s end
            if s.requestId then confirmed[s.requestId] = true end
        end
        for id in pairs(confirmed) do requests[id] = true end
        if best then
            active, last[best.soundKey] = best, real
            occupied = real+M.SOUND_HOOKS[best.soundKey].occupancyMs
            if best.result then settled[best.battleId or plan] = true end
            if best.soundKey == "impact" then heard_impact = best.seq end
        end
    end
    function p.active_sound() return active end
    function p.set_speed(a, b) local n = b or a; assert(n == 1 or n == 2 or n == 3); speed = n end
    function p.toggle_pause() paused, active = not paused, nil; return paused end
    local function step(offset)
        paused, active, heard_impact = true, nil, nil
        position = math.max(0, math.min(#plan.commits, position+offset))
        local c = plan.commits[position]
        clock, next_sound = c and c.atMs or 0, 1
        while c and plan.sounds[next_sound] and plan.sounds[next_sound].atMs <= clock do next_sound = next_sound+1 end
        return render(c and c.seq or 0)
    end
    p.step_next, p.step_prev = function() return step(1) end, function() return step(-1) end
    function p.skip_to_end()
        active, clock, paused = nil, plan.endMs, true
        play(true)
        return render(plan.endSeq)
    end
    function p.restart()
        clock, speed, paused, position, next_sound, active, heard_impact = 0, 1, false, 0, 1, nil, nil
        return render(0)
    end
    function p.update(a, b)
        local dt = math.max(0, b or a)*1000
        real = real+dt
        if paused then return frame end
        local previous = position == 0 and -1 or clock
        clock = math.min(plan.endMs+300, clock+dt*speed)
        play(false)
        return render(nil, previous)
    end
    return p
end
return M
