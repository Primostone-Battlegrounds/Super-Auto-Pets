local audio_catalog = require("autopets.audio_catalog")
local M = {SOUND_HOOKS = audio_catalog.to_sound_hooks()}
M.sounds = M.SOUND_HOOKS
local function make_pace(a, extra)
    local p = {lengths = {start = a[1], attack = a[2], damage = a[3], buff = a[4], perk = a[5], shield = a[5], summon = a[6],
        faint = a[7], skill = a[8], knock_out = a[8], snipe = a[9], swallow = a[10], transform = a[10], result = a[11]},
        startFadeAt = a[12], atkDur = a[2], windup = a[13], lungeEnd = a[14], hitstopEnd = a[15], recoilEnd = a[16], settleEnd = a[17],
        dmgCueDur = a[18], flashDur = a[19], burstDur = a[20], shakeDur = a[21], shakeStep = a[22], splashStep = a[23], splashTail = a[24],
        arcProg = a[25], arcFade = a[26], buffDur = a[4], buff1 = a[27], buff2 = a[28], skillDur = a[8], skillUp = a[29],
        snipeDur = a[9], snipeLag = a[30], summonDur = a[6], sum1 = a[31], sum2 = a[32], faintDur = a[7], faintPause = a[33],
        swalDur = a[34], transDur = a[35], transFade = a[36], shiftDur = a[37],
        popupDur = a[38], popIn = a[39], popSettle = a[40], popFadeAt = a[41], resDur = a[11], tailMs = a[42],
        kbAtkDur = a[43], kbSlotDur = a[44], normalHitstopEnd = a[45], skillCastDur = a[46], emptyTailMs = a[47],
        traumaShake = a[48]}
    if extra then
        for k, v in pairs(extra) do p[k] = v end
    end
    return p
end
M.KNOCKBACK_EXIT_X = 660
M.KO_FLYOUT_TRAVEL_X = 425 -- 425 * 1.024 = 435.2px prototype horizontal KO flyout travel
local entry_distance, entry_delay = 360, {player = 0, enemy = 0}
local PACES = {
    legacy = make_pace({300, 320, 120, 180, 140, 240, 200, 160, 220, 180, 320, 220, 80, 180, 220, 270, 320, 112, 90, 96, 112, 16, 32, 140, 84, 48, 60, 120, 56, 24, 120, 180, 44, 100, 110, 70, 160, 300, 66, 74, 135, 300, 360, 280, 220, 160, 300, false}, {
        recoilMode = "split_6stage",
        entryMs = 300,
        introSettle = 0,
    }),
    -- Frozen Group B (1x):
    -- entry 520 + introSettle 420 = 940 | skill 380 | damage 260 | buff 340
    -- clash: windup 240 + lunge 115 + hitstop (95 light / 165 heavy) + unified_back recoil 290 = 740 light / 810 heavy
    -- popup 720 | faint 400 | knockback 420 | summon 360 | shift 250 | result 420 | endFreeze 780 | emptyTailMs 220
    comfortable = make_pace({940, 740, 260, 340, 340, 360, 400, 380, 260, 340, 420, 380, 240, 355, 520, 740, 740, 260, 220, 250, 240, 20, 64, 260, 124, 70, 153, 240, 152, 28, 150, 252, 80, 190, 210, 130, 250, 720, 158, 120, 562, 780, 420, 400, 450, 380, 220, true}, {
        recoilMode = "unified_back",
        entryMs = 520,
        introSettle = 420,
        lungeDur = 115,
        lightHitstopMs = 95,
        heavyHitstopMs = 165,
        recoilTotalMs = 290,
        lightClashDur = 740,
        heavyClashDur = 810,
        heavyBurstDur = 320,
        koFlyoutMs = 420,
        normalFaintMs = 400,
        endFreezeMs = 780,
    }),
}
local direct = {buy = true, sell = true, reroll = true, freeze = true, unfreeze = true, merge = true, level_up = true, feed = true, faint = true, summon = true, swap = true, swallow = true, transform = true, error = true}
local results = {win = {"victory", "胜利", "#25623A"}, loss = {"defeat", "落败", "#9C2D49"}, draw = {"draw", "平局", "#6F4B2A"}}
local INTENT_COLORS = {
    buff = "#5CE676", debuff = "#E84A6F", offense = "#FF7A3D",
    summon = "#64C8FF", defense = "#5AC8FF", swallow = "#B67DFF",
    transform = "#C084FF", skill = "#FFB84D",
}
local TRAUMA_BY_WEIGHT = {0.44, 0.70, 1.00}
local TRAUMA_DECAY = 4.0 -- trauma lost per second (~110ms light / ~175ms mid / ~250ms heavy)
local TRAUMA_MAX_X, TRAUMA_MAX_Y = 12.5, 6.8
local sides, RAD2DEG = {"player", "enemy"}, 180 / math.pi
local function fraction(t, d) if d <= 0 then return 1 end; return math.max(0, math.min(1, t / d)) end
local function lerp(a, b, u) return a + (b - a) * u end
local function ease_in_quad(u) return u * u end
local function ease(u) local inv = 1 - u; return 1 - inv * inv * inv end
local function ease_out_back(u)
    local c1 = 1.70158
    local c3 = c1 + 1
    local t = u - 1
    return 1 + c3 * t * t * t + c1 * t * t
end
M.easings = {ease_in_quad = ease_in_quad, ease_out_cubic = ease, ease_out_back = ease_out_back}
local function ease_io(u) return u < .5 and 4 * u * u * u or 1 - (2 - 2 * u) ^ 3 / 2 end
local function smooth(u) return u * u * (3 - 2 * u) end
local function sign(x) return x > 0 and 1 or x < 0 and -1 or 0 end
local function append(list, entry) list[#list + 1] = entry; return entry end
local function x_at(side, slot) return (side == "player" and -1 or 1) * (50 + 100 * (slot - 1)) end
local function index(board)
    local entries = {}
    for _, side in ipairs(sides) do
        for i, unit in ipairs(board[side] or {}) do
            local slot = unit.slot or i
            if unit.uid then entries[unit.uid] = {unit = unit, side = side, slot = slot, x = x_at(side, slot)} end
        end
    end
    return entries
end
local function locate(board, side, slot)
    if not side or not slot then return end
    for i, unit in ipairs(board[side] or {}) do
        if (unit.slot or i) == slot then return unit.uid end
    end
end
local function delta(old, key, new) return old and old.unit[key] and new and new - old.unit[key] end
local function shake_weight(loss, lethal, comfortable)
    local dmg = loss or 0
    if comfortable then
        if dmg >= 8 or (lethal and dmg >= 6) then return 3 end
        if dmg >= 4 or lethal then return 2 end
        return 1
    end
    return (lethal or dmg >= 8) and 3 or dmg >= 4 and 2 or 1
end
local function uid_lt(a, b)
    local na, nb = tonumber(a), tonumber(b)
    if na and nb and na ~= nb then return na < nb end
    return tostring(a) < tostring(b)
end
local function impact_squash(c, cfg)
    if cfg and cfg.recoilMode == "unified_back" then
        local heavy = (c and c.heavy == true) or ((c and c.weight or 1) >= 3)
        return heavy and 0.72 or 0.80, heavy and 1.30 or 1.20
    end
    if not (cfg and cfg.traumaShake) then return 1.22, 0.74 end
    local w = c and c.weight or 1
    if w >= 3 or (c and c.heavy) then return 1.36, 0.62 end
    if w == 2 then return 1.26, 0.72 end
    return 1.18, 0.80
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
        local present_before = uid ~= nil and before[uid] ~= nil
        local present_after = uid ~= nil and after[uid] ~= nil
        local old, new = before[uid] or history[uid], after[uid]
        local tiger_uid = e.tiger_uid
        local tiger_present_before = tiger_uid ~= nil and before[tiger_uid] ~= nil
        local tiger = tiger_uid ~= nil and (before[tiger_uid] or history[tiger_uid]) or nil
        local health = delta(before[uid], "health", e.board and new and new.unit.health or e.health)
        local loss = e.type == "damage" and (e.amount or e.health_loss or (health and math.max(0, -health)))
        local after_hp = e.health ~= nil and e.health or (new and new.unit.health)
        local lethal = e.type == "damage" and (loss or 0) > 0
            and ((after_hp ~= nil and after_hp <= 0)
                or (after_hp == nil and before[uid] and before[uid].unit.health and loss >= before[uid].unit.health))
        local atk_delta = e.delta_attack or e.attack_amount or e.attack_delta or delta(before[uid], "attack", new and new.unit.attack)
        local hp_delta = e.delta_health or e.health_amount or e.health_delta or (e.type == "buff" and e.amount) or health
        local r = append(records, {event = e, kind = e.type, seq = e.seq or (records[i - 1] and records[i - 1].seq + 1 or 1),
            uid = uid, target = target, source = source, actor = entry and new or old or new,
            present_before = present_before, present_after = present_after,
            target_present_before = target ~= nil and before[target] ~= nil,
            tiger_uid = tiger_uid, tiger = tiger, tiger_present_before = tiger_present_before,
            aim = before[target] or history[target], origin = before[source] or history[source], old = old,
            board = next_board, moves = {}, removed = {}, loss = loss, lethal = lethal or false,
            atk = atk_delta, hp = hp_delta})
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

-- True causal analysis across battle events (zero engine/RNG changes).
-- Classifies whether skill / knock_out / faint records produce concrete state changes or visible effects,
-- anchors Tiger-copied skills to the live Tiger actor, and passes caster origin coordinates to caused buffs.
local function is_perk_summon(skill_r, sum_r)
    if sum_r.kind ~= "summon" or sum_r.source ~= skill_r.uid then return false end
    if skill_r.event.trigger ~= "faint" then return false end
    local perk = skill_r.old and skill_r.old.unit and skill_r.old.unit.perk
    if perk == "honey" and sum_r.event.id == "bee" and skill_r.event.id ~= "whale" then return true end
    if perk == "mushroom" and sum_r.event.id == skill_r.event.id then
        local atk = sum_r.event.attack or (sum_r.actor and sum_r.actor.unit.attack)
        local hp = sum_r.event.health or (sum_r.actor and sum_r.actor.unit.health)
        if atk == 1 and hp == 1 then return true end
    end
    return false
end

local function analyze_causality(records)
    local has_battle_envelope = false
    for i = 1, #records do
        local r = records[i]
        local k, e = r.kind, r.event
        if k == "start" or k == "result" or k == "attack" or k == "faint"
            or e.strike ~= nil or e.trigger ~= nil or e.target_uid ~= nil then
            has_battle_envelope = true
            break
        end
    end

    -- Pass 1: skill causality, semantic intent, live caster resolution, and buff origin propagation.
    for i = 1, #records do
        local r = records[i]
        if r.kind == "skill" then
            local e = r.event
            local primary_intent, effect_count = nil, 0
            local caster_x = (r.tiger_present_before and r.tiger and r.tiger.x)
                or (r.present_before and r.actor and r.actor.x)
                or (r.old and r.old.x)
            for j = i + 1, #records do
                local d = records[j]
                local dk = d.kind
                if (e.strike ~= nil and d.event.strike ~= nil and d.event.strike ~= e.strike)
                    or dk == "attack" or dk == "result" or dk == "start"
                    or dk == "knock_out" or dk == "skill" or dk == "faint" then
                    break
                end
                local intent = nil
                if dk == "snipe" and (d.uid == r.uid or d.source == r.uid or d.source == nil) then
                    intent = "offense"
                elseif dk == "damage" and (d.source == r.uid or d.source == nil)
                    and ((d.loss or 0) > 0 or (d.event.blocked or d.event.absorbed or 0) > 0 or d.repositioned) then
                    intent = "offense"
                elseif dk == "buff" and ((d.atk or 0) ~= 0 or (d.hp or 0) ~= 0) then
                    intent = ((d.atk or 0) < 0 or ((d.hp or 0) < 0 and (d.atk or 0) == 0)) and "debuff" or "buff"
                    if caster_x and not d.origin_x then d.origin_x = caster_x end
                elseif dk == "perk" and (d.event.perk ~= d.event.previous_perk or d.event.perk ~= nil or d.event.previous_perk ~= nil) then
                    intent = "defense"
                elseif dk == "shield" and (d.event.amount or 0) > 0 then
                    intent = "defense"
                elseif dk == "summon" and (d.source == r.uid or d.source == nil) and not is_perk_summon(r, d) then
                    intent = "summon"
                elseif dk == "swallow" and (d.source == r.uid or d.uid == r.uid) then
                    intent = "swallow"
                elseif dk == "transform" then
                    intent = "transform"
                end
                if intent then
                    effect_count = effect_count + 1
                    if not primary_intent then primary_intent = intent end
                end
            end

            local synthetic_standalone = (not has_battle_envelope) and e.trigger == nil and r.present_before
            if effect_count > 0 then
                r.causal_noop, r.has_effect, r.intent = false, true, primary_intent
                if e.copied and r.tiger_present_before and r.tiger then
                    r.cast_actor, r.cast_uid, r.live_caster = r.tiger, r.tiger_uid, true
                elseif r.present_before and r.actor then
                    r.cast_actor, r.cast_uid, r.live_caster = r.actor, r.uid, true
                else
                    r.live_caster = false
                end
            elseif synthetic_standalone then
                r.causal_noop, r.has_effect, r.intent = false, true, "skill"
                r.cast_actor, r.cast_uid, r.live_caster = r.actor, r.uid, true
            else
                r.causal_noop, r.has_effect, r.live_caster = true, false, false
            end
        end
    end

    -- Pass 2: knock_out causality (only real knock_out abilities like Hippo/Rhino/Tiger copies are causal).
    for i = 1, #records do
        local r = records[i]
        if r.kind == "knock_out" then
            local e = r.event
            local synthetic_standalone = (not has_battle_envelope) and e.target_uid == nil and r.present_before
            local found_skill, found_effect, intent = false, false, nil
            for j = i + 1, #records do
                local d = records[j]
                local dk = d.kind
                if (e.strike ~= nil and d.event.strike ~= nil and d.event.strike ~= e.strike)
                    or dk == "attack" or dk == "result" or dk == "start" or dk == "knock_out" then
                    break
                end
                if dk == "skill" and d.uid == r.uid and d.event.trigger == "knock_out" then
                    if not d.causal_noop then
                        found_skill, found_effect, intent = true, true, d.intent
                    end
                    break
                elseif dk == "buff" and d.uid == r.uid and ((d.atk or 0) ~= 0 or (d.hp or 0) ~= 0) then
                    found_effect, intent = true, ((d.atk or 0) < 0 or ((d.hp or 0) < 0 and (d.atk or 0) == 0)) and "debuff" or "buff"
                    break
                elseif (dk == "snipe" or dk == "damage") and (d.uid == r.uid or d.source == r.uid) then
                    found_effect, intent = true, "offense"
                    break
                end
            end
            if found_effect then
                r.causal_noop, r.has_effect, r.intent = false, true, intent
                r.delegates_to_skill = found_skill
                r.live_caster = r.present_before and not found_skill
                if r.live_caster then r.cast_actor, r.cast_uid = r.actor, r.uid end
            elseif synthetic_standalone then
                r.causal_noop, r.has_effect, r.intent = false, true, "offense"
                r.cast_actor, r.cast_uid, r.live_caster = r.actor, r.uid, true
            else
                r.causal_noop, r.has_effect, r.live_caster = true, false, false
            end
        end
    end

    -- Pass 3: faint effect annotation (so UI banner never falsely claims a faint ability on vanilla deaths).
    for i = 1, #records do
        local r = records[i]
        if r.kind == "faint" and r.uid ~= nil then
            local e = r.event
            local has_faint_effect = false
            for j = i + 1, #records do
                local d = records[j]
                local dk = d.kind
                if (e.strike ~= nil and d.event.strike ~= nil and d.event.strike ~= e.strike)
                    or dk == "attack" or dk == "result" or dk == "start" then
                    break
                end
                if dk == "skill" and d.uid == r.uid and d.event.trigger == "faint" and not d.causal_noop then
                    has_faint_effect = true; break
                elseif dk == "summon" and d.source == r.uid then
                    has_faint_effect = true; break
                end
            end
            r.has_effect = has_faint_effect
        end
    end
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
local function add_cue(beat, r, at, kind, duration, key, override_actor, override_uid)
    local actor = override_actor or r.actor
    local target = r.aim or r.origin
    return append(beat.cues, {kind = kind, atMs = at, durMs = duration, seq = r.seq, uid = override_uid or r.uid,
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
    return c
end
local function commit_record(plan, beat, r, at)
    local meta = {noop = r.causal_noop == true or r.delegates_to_skill == true, hasEffect = r.has_effect == true,
        intent = r.intent, copied = r.event.copied == true}
    return append(plan.commits, append(beat.commit, {atMs = at, seq = r.seq, board = r.board, event = r.event, meta = meta}))
end
local function add_sound(plan, at, seq, key, e, result, impact_seq)
    local hook = M.SOUND_HOOKS[key]
    if not hook then return nil end
    plan._soundOrder = (plan._soundOrder or 0) + 1
    return append(plan.sounds, {atMs = at, seq = seq, soundKey = key, staticId = hook.staticId,
        battleId = e.battleId or e.battle_id or plan.battleId, result = result and true or nil,
        requestId = e.requestId, impactSeq = impact_seq, _order = plan._soundOrder})
end
local function emit(plan, beat, r, at, paired, impact, suppress_sound, dur_override)
    local e, k, cfg = r.event, r.kind, plan.cfg
    local comfortable = plan.pace == "comfortable"
    local result, absorbed = k == "result" and results[e.outcome], e.blocked or e.absorbed or 0
    local has_arc = k == "snipe" and r.actor and r.aim and r.actor.x and r.aim.x
    local buff_key = k == "buff" and (((r.atk or 0) < 0 or ((r.hp or 0) < 0 and (r.atk or 0) == 0)) and "debuff"
        or ((r.atk or 0) ~= 0 or (r.hp or 0) ~= 0) and "buff") or nil
    local perk_break = k == "perk" and e.perk == nil and (e.previous_perk == "melon" or e.previous_perk == "coconut")
    local perk_grant = k == "perk" and e.perk ~= nil and e.perk ~= e.previous_perk
    local is_def_perk = perk_grant and (e.perk == "melon" or e.perk == "coconut" or e.perk == "garlic")
    local is_splash = k == "damage" and e.kind == "splash"
    local is_ranged_dmg = k == "damage" and not impact and (r.loss or 0) > 0 and (e.kind == "snipe" or e.kind == "ability" or e.kind == "skill" or (r.source ~= nil and r.source ~= r.uid))
    local key
    if not suppress_sound then
        if result then key = result[1]
        elseif k == "start" and comfortable then key = "start_clash"
        elseif has_arc then key = comfortable and "snipe_launch" or "snipe"
        elseif k == "snipe" then key = "skill"
        elseif (k == "skill" or k == "knock_out") and not r.causal_noop and r.live_caster then key = "skill"
        elseif perk_break then key = "shield_break"
        elseif is_def_perk and comfortable then key = "shield_gain"
        elseif buff_key then key = buff_key
        elseif k == "damage" then
            if absorbed > 0 then key = comfortable and "shield_block" or "guard"
            elseif is_splash and comfortable then key = "splash"
            elseif is_ranged_dmg and comfortable and (e.kind == "snipe" or (r.origin and r.actor and math.abs(r.origin.x - r.actor.x) > 100)) then key = "snipe"
            elseif (r.loss or 0) > 0 and (not impact or (not comfortable and at > impact.atMs)) then key = "hurt" end
        elseif direct[k] then key = k end
    end
    commit_record(plan, beat, r, at)
    local cue_dur = dur_override or (k == "damage" and cfg.dmgCueDur or cfg.lengths[k] or 0)
    local cast_actor, cast_uid = (k == "skill" or k == "knock_out") and r.cast_actor or nil, (k == "skill" or k == "knock_out") and r.cast_uid or nil
    local c = add_cue(beat, r, at, k, cue_dur, key, cast_actor, cast_uid)
    c.paired, c.value, c.absorbed, c.old, c.lethal = paired, r.loss, absorbed, r.old, r.lethal
    c.atk, c.hp, c.weight = r.atk or 0, r.hp or 0, k == "damage" and shake_weight(r.loss, r.lethal, comfortable) or nil
    c.fromAttackImpact = impact ~= nil
    c.dmgKind = k == "damage" and e.kind or nil
    c.splashFromX = is_splash and (c.side == "player" and -50 or 50) or nil
    c.originX = r.origin_x
    c.intent, c.noop, c.liveCaster = r.intent, r.causal_noop == true or r.delegates_to_skill == true, r.live_caster == true
    c.castUid = cast_uid
    c.presentBefore = r.present_before == true
    c.shieldBreak, c.perkGranted, c.perkId = perk_break, perk_grant, e.perk or e.previous_perk
    c.text = e.text or e.reason or e.ability or e.trigger or prompts[k]
    if k == "snipe" and not (c.x and c.targetX) then
        c.kind, c.durMs, c.liveCaster, c.intent = "skill", cfg.skillDur, r.present_before == true, "offense"
    end
    if key then add_sound(plan, at, r.seq, key, e, result, key == "hurt" and impact and impact.seq or nil) end
    if k == "damage" then
        if (r.loss or 0) > 0 then
            local pc = popup(plan, beat, r, at, "loss", r.loss)
            if pc then pc.weight, pc.lethal = c.weight, r.lethal end
        end
        if absorbed > 0 then
            local pc = popup(plan, beat, r, at, "shield", absorbed)
            if pc then pc.weight = 2 end
        end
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
    analyze_causality(records)
    local first_removed, removed_order, swallowed, attack_lethal, last_attack_beat = {}, {}, {}, {}, {}
    local hs_default = cfg.hitstopEnd - cfg.lungeEnd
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
    local function compute_max_kb_finish()
        local max_finish = 0
        for _, id in ipairs(removed_order) do
            if not swallowed[id] then
                local rem, al = first_removed[id], attack_lethal[id]
                local from_atk = al ~= nil and rem.atMs >= al.beat.endMs
                    and (last_attack_beat[id] == nil or last_attack_beat[id] == al.beat)
                local finish
                if from_atk and al.attackCue then finish = al.hitstopEnd + cfg.kbAtkDur
                elseif from_atk then finish = al.dmgAt + (al.hitstopMs or hs_default) + cfg.kbSlotDur
                else finish = rem.atMs + cfg.kbSlotDur end
                if finish > max_finish then max_finish = finish end
            end
        end
        for id, al in pairs(attack_lethal) do
            if not first_removed[id] and not swallowed[id] and al and al.old then
                local finish = al.attackCue and (al.hitstopEnd + cfg.kbAtkDur) or (al.dmgAt + (al.hitstopMs or hs_default) + cfg.kbSlotDur)
                if finish > max_finish then max_finish = finish end
            end
        end
        return max_finish
    end
    local function faint_already_handled(r)
        local saw_unhandled = false
        for _, old in ipairs(r.removed) do
            local id = old.unit.uid
            if id ~= nil and not swallowed[id] and not attack_lethal[id] and not first_removed[id] then
                saw_unhandled = true; break
            end
        end
        if not saw_unhandled and r.uid ~= nil and not swallowed[r.uid] and not attack_lethal[r.uid] and not first_removed[r.uid] then
            saw_unhandled = true
        end
        return not saw_unhandled
    end
    local function build_event_boundaries(p, max_clock)
        local seq_to_commit = {}
        for ci, c in ipairs(p.commits) do
            seq_to_commit[c.seq] = ci
        end
        local boundaries, pending_noop = {}, nil
        local function finish_group(g, bt, bi)
            local last_c = bt.commit[#bt.commit]
            g.endMs = math.max(g.endMs, bt.endMs)
            g.beatEnd = bi
            if last_c then
                g.endSeq = last_c.seq
                g.commitIndex = seq_to_commit[last_c.seq] or g.commitIndex
            end
        end
        local function can_merge(cur, bt)
            if not cur then return false end
            if bt.noop then return true end
            local k = bt.primaryKind
            if bt.handledFaint and (cur.kind == "clash" or cur.kind == "skill" or cur.kind == "snipe" or cur.kind == "damage") then
                return true
            end
            if (cur.kind == "skill" or cur.kind == "knock_out")
                and k ~= "start" and k ~= "attack" and k ~= "result" and k ~= "skill" and k ~= "knock_out" then
                return true
            end
            if (cur.kind == "snipe" or cur.kind == "damage") and (k == "damage" or k == "faint") then
                if cur.kind == "snipe" or k == "faint" then return true end
            end
            return false
        end
        for bi, bt in ipairs(p.beats) do
            local first_c = bt.commit[1]
            local last_c = bt.commit[#bt.commit]
            if #boundaries == 0 and bt.noop then
                if not pending_noop then
                    pending_noop = {startMs = bt.startMs, startSeq = first_c and first_c.seq or 0, beatStart = bi}
                end
            else
                local cur = boundaries[#boundaries]
                if can_merge(cur, bt) then
                    finish_group(cur, bt, bi)
                else
                    local kind = bt.primaryKind == "attack" and "clash" or (bt.primaryKind or "event")
                    local g = append(boundaries, {
                        index = #boundaries + 1,
                        kind = kind,
                        startMs = pending_noop and pending_noop.startMs or bt.startMs,
                        endMs = bt.endMs,
                        startSeq = pending_noop and pending_noop.startSeq or (first_c and first_c.seq or 0),
                        endSeq = last_c and last_c.seq or 0,
                        commitIndex = last_c and seq_to_commit[last_c.seq] or 0,
                        beatStart = pending_noop and pending_noop.beatStart or bi,
                        beatEnd = bi,
                    })
                    pending_noop = nil
                    if g.kind == "result" then
                        g.endMs = math.max(g.endMs, max_clock)
                    end
                end
            end
        end
        if pending_noop and #p.beats > 0 then
            local last_b = p.beats[#p.beats]
            local last_c = last_b.commit[#last_b.commit]
            append(boundaries, {
                index = 1,
                kind = last_b.primaryKind or "event",
                startMs = pending_noop.startMs,
                endMs = math.max(last_b.endMs, max_clock),
                startSeq = pending_noop.startSeq,
                endSeq = last_c and last_c.seq or 0,
                commitIndex = last_c and seq_to_commit[last_c.seq] or 0,
                beatStart = pending_noop.beatStart,
                beatEnd = #p.beats,
            })
        end
        for idx, ev in ipairs(boundaries) do
            local next_start = boundaries[idx + 1] and boundaries[idx + 1].startMs or max_clock
            for _, kb in ipairs(p.knockbacks or {}) do
                if kb.launchMs >= ev.startMs and kb.launchMs <= ev.endMs and kb.finishMs > ev.endMs then
                    ev.endMs = math.min(kb.finishMs, next_start)
                end
            end
        end
        if #boundaries > 0 then
            local last_ev = boundaries[#boundaries]
            last_ev.endMs = math.max(last_ev.endMs, max_clock)
        end
        return boundaries
    end
    for _, e in ipairs(events) do plan.battleId = e.battleId or e.battle_id or plan.battleId end
    local last_faint_sound_at = -math.huge
    while i <= #records do
        local a, b, at = records[i], records[i + 1], plan.endMs
        local paired = reciprocal(a, b)
        local duration, suppress_sound, is_handled_faint = cfg.lengths[a.kind] or 0, false, false
        if a.kind == "snipe" and not (a.actor and a.aim) then
            duration = cfg.skillDur
        elseif a.kind == "knock_out" then
            if a.causal_noop or a.delegates_to_skill then
                duration, suppress_sound = 0, true
            elseif plan.pace == "comfortable" and a.event.target_uid ~= nil then
                duration = cfg.skillCastDur
            end
        elseif a.kind == "skill" then
            if a.causal_noop or not a.live_caster then
                duration, suppress_sound = 0, true
            elseif plan.pace == "comfortable" and a.event.trigger ~= nil then
                duration = cfg.skillCastDur
            end
        elseif a.kind == "faint" then
            if faint_already_handled(a) then
                is_handled_faint = true
                local records_new = false
                for _, old in ipairs(a.removed) do
                    local id = old.unit.uid
                    if id ~= nil and not swallowed[id] and not first_removed[id] then records_new = true; break end
                end
                if not records_new and a.uid ~= nil and a.old and not swallowed[a.uid] and not first_removed[a.uid] then
                    records_new = true
                end
                if cfg.recoilMode == "unified_back" and #a.moves > 0 then
                    -- Allow surviving backline units to complete their 250ms shift slide without double-death wait.
                    duration = cfg.shiftDur
                else
                    -- 1ms micro-step on each new attack-lethal removal preserves staggered removeMs for classic replays
                    -- while eliminating empty-stage faint waits on simultaneous kills.
                    duration = records_new and 1 or 0
                end
                if not records_new or plan.pace == "comfortable" or (at - last_faint_sound_at) <= 2 then
                    suppress_sound = true
                else
                    last_faint_sound_at = at
                end
            else
                last_faint_sound_at = at
            end
        elseif a.kind == "advance" then
            duration = cfg.shiftDur
        elseif a.kind == "result" then
            local kb_done = compute_max_kb_finish()
            if kb_done > at then at = kb_done end
        end
        local beat = append(plan.beats, {startMs = at, endMs = at + duration, commit = {}, cues = {},
            primaryKind = a.kind, primaryUid = a.uid, strike = a.event and a.event.strike,
            noop = (a.kind == "skill" or a.kind == "knock_out") and duration == 0,
            handledFaint = is_handled_faint, hasMoves = #a.moves > 0})
        if (a.kind == "skill" or a.kind == "knock_out") and duration == 0 then
            commit_record(plan, beat, a, at); note_removals(a, at); i = i + 1
        else
            local a_cue = emit(plan, beat, a, at, paired, nil, suppress_sound, duration); note_removals(a, at); i = i + 1
            local b_cue
            if paired then b_cue = emit(plan, beat, b, at, true); note_removals(b, at); i = i + 1 end
            if a.kind == "attack" and a.actor and a.aim and (a.present_before or (paired and b.present_before)) then
                local atk_cues, dmg_cues, pending_lethal = {}, {}, {}
                if a.uid ~= nil then atk_cues[a.uid], last_attack_beat[a.uid] = a_cue, beat end
                if paired and b.uid ~= nil then atk_cues[b.uid], last_attack_beat[b.uid] = b_cue, beat end
                local impact = add_cue(beat, a, at + cfg.lungeEnd, "impact", math.max(cfg.burstDur, cfg.shakeDur), "impact")
                impact.paired, impact.weight = paired, 1
                local snd = add_sound(plan, impact.atMs, a.seq, "impact", a.event, false, nil)
                local n, hit, first_d, max_loss, max_abs, lethal = 0, impact.atMs, nil, 0, 0, false
                while follows(a, records[i]) or (paired and follows(b, records[i]))
                    or (records[i] and records[i].kind == "perk" and not records[i].repositioned
                        and records[i].event.perk == nil and records[i].event.strike == a.event.strike) do
                    local d = records[i]
                    if d.kind == "perk" then emit(plan, beat, d, hit, nil, impact); note_removals(d, hit); i = i + 1
                    else
                        local mutual = n == 1 and paired and first_d.source == d.uid and first_d.uid == d.source
                        if n > 0 and not mutual then hit = hit + cfg.splashStep end
                        if (d.loss or 0) > max_loss then max_loss = d.loss end
                        local d_abs = d.event.blocked or d.event.absorbed or 0
                        if d_abs > max_abs then max_abs = d_abs end
                        if d.lethal then
                            lethal = true
                            if d.uid ~= nil then
                                local entry = {uid = d.uid, beat = beat, hitstopEnd = at + cfg.hitstopEnd,
                                    hitstopMs = hs_default, dmgAt = hit, seq = d.seq, old = d.old or d.actor, attackCue = atk_cues[d.uid]}
                                attack_lethal[d.uid] = entry
                                append(pending_lethal, entry)
                            end
                        end
                        local dc = emit(plan, beat, d, hit, nil, impact); append(dmg_cues, dc)
                        note_removals(d, hit); first_d, n, i = first_d or d, n + 1, i + 1
                        beat.endMs = math.max(beat.endMs, hit + cfg.splashTail)
                    end
                end
                local comfortable = plan.pace == "comfortable"
                local atk_force = 0
                local a_atk = a.actor and a.actor.unit and a.actor.unit.attack or 0
                local b_atk = (paired and b and b.actor and b.actor.unit and b.actor.unit.attack) or 0
                if comfortable and (max_loss > 0 or max_abs > 0) then
                    atk_force = math.max(a_atk, b_atk)
                end
                local effective_force = comfortable and math.max(max_loss, max_abs, atk_force) or max_loss
                local weight = shake_weight(effective_force, lethal, comfortable)
                local is_heavy = weight >= 3 or effective_force >= 10
                local hitstop_end = cfg.hitstopEnd
                local cycle_end = cfg.settleEnd
                if cfg.recoilMode == "unified_back" then
                    hitstop_end = is_heavy and cfg.hitstopEnd or cfg.normalHitstopEnd
                    cycle_end = hitstop_end + cfg.recoilTotalMs
                elseif comfortable then
                    if is_heavy then hitstop_end = cfg.hitstopEnd
                    elseif weight == 2 then hitstop_end = math.floor((cfg.normalHitstopEnd + cfg.hitstopEnd) * 0.5)
                    else hitstop_end = cfg.normalHitstopEnd end
                end
                local hitstop_ms = hitstop_end - cfg.lungeEnd
                local imp_burst = (is_heavy and cfg.heavyBurstDur) or cfg.burstDur
                impact.durMs = math.max(imp_burst, cfg.shakeDur)
                impact.value, impact.lethal, impact.weight, impact.heavy, impact.hitstopMs = max_loss, lethal, weight, is_heavy, hitstop_ms
                a_cue.weight, a_cue.lethal, a_cue.heavy, a_cue.hitstopEnd, a_cue.cycleEnd, a_cue.selfAtk = weight, lethal, is_heavy, hitstop_end, cycle_end, a_atk
                if cfg.recoilMode == "unified_back" then
                    a_cue.durMs = cycle_end
                    beat.endMs = math.max(beat.endMs, at + cycle_end)
                end
                if b_cue then
                    b_cue.weight, b_cue.lethal, b_cue.heavy, b_cue.hitstopEnd, b_cue.cycleEnd, b_cue.selfAtk = weight, lethal, is_heavy, hitstop_end, cycle_end, b_atk
                    if cfg.recoilMode == "unified_back" then b_cue.durMs = cycle_end end
                end
                for _, dc in ipairs(dmg_cues) do dc.hitstopMs = hitstop_ms; if comfortable and weight > (dc.weight or 1) then dc.weight = weight end end
                for _, pl in ipairs(pending_lethal) do pl.hitstopEnd, pl.hitstopMs = at + hitstop_end, hitstop_ms end
                if effective_force >= 10 or (comfortable and is_heavy) then
                    impact.soundKey, snd.soundKey, snd.staticId = "heavy_impact", "heavy_impact", M.SOUND_HOOKS.heavy_impact.staticId
                end
                if comfortable and #pending_lethal > 0 then
                    local launch_at, launch_seq = math.huge, nil
                    for _, pl in ipairs(pending_lethal) do
                        if not pl.attackCue then
                            local launch = pl.dmgAt + pl.hitstopMs
                            if launch < launch_at then launch_at, launch_seq = launch, pl.seq end
                        end
                    end
                    if launch_seq ~= nil and launch_at - last_faint_sound_at > 2 then
                        add_sound(plan, launch_at, launch_seq, "faint", a.event, false, nil)
                        last_faint_sound_at = launch_at
                    end
                end
            end
        end
        plan.endMs, plan.endSeq = beat.endMs, beat.commit[#beat.commit].seq
    end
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
                launchMs, flyDur = al.dmgAt + (al.hitstopMs or hs_default), cfg.kbSlotDur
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
            local launchMs = al.attackCue and al.hitstopEnd or (al.dmgAt + (al.hitstopMs or hs_default))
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
    table.sort(plan.sounds, function(a, b)
        if a.atMs ~= b.atMs then return a.atMs < b.atMs end
        return (a._order or 0) < (b._order or 0)
    end)
    -- Empty-board tail hold (220ms) replaces normal end freeze (780ms) when both sides have 0 survivors.
    plan.isEmptyFinalBoard = next(final_present) == nil
    if plan.isEmptyFinalBoard and cfg.emptyTailMs and cfg.emptyTailMs < plan.tailMs then
        plan.tailMs = cfg.emptyTailMs
    end
    plan.endFreezeMs = plan.tailMs
    local max_clock = (plan.endMs or 0) + (plan.tailMs or 300)
    for _, kb in ipairs(plan.knockbacks or {}) do
        if kb.finishMs and kb.finishMs > max_clock then max_clock = kb.finishMs end
    end
    plan.maxClockMs = max_clock
    plan.event_boundaries = build_event_boundaries(plan, max_clock)
    plan.shifts, plan._soundOrder = nil, nil; return plan
end
local function pose() return {dx = 0, dy = 0, scaleX = 1, scaleY = 1, rotZ = 0, alpha = 1, flashAlpha = 0} end
local function contact(c, width)
    local d, gap = sign(c.targetX - c.x), math.abs(c.targetX - c.x)
    return d, math.max(0, c.paired and gap / 2 - (width / 2 - 3) or gap - (width - 6)) * d
end
local function attack_pose(p, c, t, width, cfg)
    local d, dx = contact(c, width)
    if cfg.recoilMode == "unified_back" then
        local hs_end = c.hitstopEnd or cfg.normalHitstopEnd
        local cycle_end = c.cycleEnd or (hs_end + cfg.recoilTotalMs)
        local heavy = c.heavy == true or (c.weight or 1) >= 3
        local pull = 28
        local impact_sx, impact_sy = impact_squash(c, cfg)
        local impact_rot = -(heavy and 15 or 10) * d
        if t < cfg.windup then
            local u = ease_in_quad(fraction(t, cfg.windup))
            p.dx = -pull * d * u
            p.dy = 0
            p.scaleX = 1 - 0.14 * u
            p.scaleY = 1 + 0.12 * u
            p.rotZ = -12 * d * u
        elseif t < cfg.lungeEnd then
            local lu = fraction(t - cfg.windup, cfg.lungeEnd - cfg.windup)
            local u = ease(lu)
            local arc = math.sin(u * math.pi)
            p.dx = lerp(-pull * d, dx, u)
            p.dy = arc * 18
            p.scaleX = 1 + 0.20 * arc
            p.scaleY = 1 - 0.14 * arc
            p.rotZ = 15 * d * u
            if lu >= 0.15 and lu <= 0.90 then
                local self_atk = c.selfAtk or 0
                local heavy_self = self_atk >= 8 or (c.selfAtk == nil and heavy)
                local med_self = (not heavy_self) and (self_atk >= 4 or (c.selfAtk == nil and (c.weight or 1) == 2))
                local vel = (lu - 0.15) / 0.75
                local env = math.sin(math.max(0, math.min(1, vel)) * math.pi)
                local tw = (heavy_self and 62 or (med_self and 50 or 42)) * (0.65 + 0.35 * vel)
                local th = heavy_self and 10 or (med_self and 8 or 7)
                local tcol = heavy_self and "#FF6E40" or (med_self and "#FFBE47" or "#FFE07D")
                local t_alpha = (heavy_self and 0.58 or (med_self and 0.48 or 0.40)) * env
                if t_alpha > 0.05 then
                    p.trail = {x = c.x + p.dx - 32 * d, y = 44 + p.dy, w = tw, h = th, dir = d, alpha = t_alpha,
                        color = tcol, priority = self_atk, shape = 106025}
                end
            end
        elseif t < hs_end then
            local ht = fraction(t - cfg.lungeEnd, hs_end - cfg.lungeEnd)
            local decay = math.max(0, 1 - ht / 0.85)
            local shudder = math.sin(t * 0.55) * (heavy and 6.0 or 3.5) * decay
            p.dx, p.dy = dx + shudder, 0
            p.scaleX, p.scaleY = impact_sx, impact_sy
            p.rotZ, p.hitstop = impact_rot, true
        elseif c.lethalLaunchAt then
            return
        elseif t < cycle_end then
            local raw_t = fraction(t - hs_end, cfg.recoilTotalMs)
            local u = math.min(1, raw_t * 1.15)
            local elastic = ease_out_back(u)
            local settle_scale = 1 - math.min(1, raw_t * 1.3)
            p.dx = dx + (0 - dx) * elastic
            p.dy = math.sin(u * math.pi) * 28.8
            p.scaleX = 1 - 0.12 * settle_scale
            p.scaleY = 1 + 0.12 * settle_scale
            p.rotZ = -11 * d * (1 - u)
        end
        return
    end
    local hs_end = c.hitstopEnd or cfg.hitstopEnd
    local isx, isy = impact_squash(c, cfg)
    local w = c.weight or 1
    local comfort = cfg.traumaShake == true
    local heavy = comfort and (c.heavy or w >= 3)
    local med = comfort and (not heavy) and w == 2
    local pull = heavy and 18 or (med and 14 or (comfort and 10 or 11))
    local impact_rot = heavy and 14 or (med and 12 or (comfort and 10 or 6))
    local lunge_rot = comfort and impact_rot or 11
    local recoil_dx = heavy and -14 or (med and -10 or -6)
    if t < cfg.windup then
        local u = (t / cfg.windup) ^ 2
        local lean = heavy and -13 or (med and -10 or -8)
        local sq = heavy and .14 or (med and .12 or .10)
        p.dx, p.dy, p.scaleX, p.scaleY, p.rotZ = -pull * d * u, (heavy and 6 or 3.5) * u, 1 - sq * u, 1 + sq * u, lean * d * u
    elseif t < cfg.lungeEnd then
        local lu = (t - cfg.windup) / (cfg.lungeEnd - cfg.windup)
        local u = comfort and (lu ^ 2.15) or ease_io(lu)
        local lean = heavy and -13 or (med and -10 or -8)
        local sq = heavy and .14 or (med and .12 or .10)
        p.dx, p.dy = lerp(-pull * d, dx, u), (heavy and 6 or 3.5) * (1 - u)
        p.scaleX, p.scaleY = lerp(1 - sq, heavy and 1.26 or (med and 1.19 or 1.14), u), lerp(1 + sq, heavy and .76 or (med and .83 or .88), u)
        p.rotZ = lerp(lean * d, lunge_rot * d, u)
        if not comfort then
            p.trail = {x = c.x + p.dx - 26 * d, y = 44 + p.dy, w = 52, h = 9, dir = d, alpha = .68, color = "#FFD76B", shape = 106025}
        elseif lu >= 0.42 then
            local self_atk = c.selfAtk or 0
            local heavy_self = self_atk >= 8 or (c.selfAtk == nil and heavy)
            local med_self = (not heavy_self) and (self_atk >= 4 or (c.selfAtk == nil and med))
            local vel = (lu - 0.42) / 0.58
            local env = math.sin(math.max(0, math.min(1, vel)) * math.pi)
            local tw = (heavy_self and 62 or (med_self and 50 or 42)) * (0.65 + 0.35 * vel)
            local th = heavy_self and 10 or (med_self and 8 or 7)
            local tcol = heavy_self and "#FF6E40" or (med_self and "#FFBE47" or "#FFE07D")
            local t_alpha = (heavy_self and 0.58 or (med_self and 0.48 or 0.40)) * env
            if t_alpha > 0.05 then
                p.trail = {x = c.x + p.dx - 32 * d, y = 44 + p.dy, w = tw, h = th, dir = d, alpha = t_alpha,
                    color = tcol, priority = self_atk, shape = 106025}
            end
        end
    elseif t < hs_end then
        local shudder = 0
        local hs_age = t - cfg.lungeEnd
        if heavy and hs_age >= 22 and (hs_end - t) > 12 then
            shudder = 2.0 * math.sin((hs_age - 22) * 0.42) * d
        end
        p.dx, p.dy, p.scaleX, p.scaleY, p.rotZ, p.hitstop = dx + shudder, heavy and -3 or -1.5, isx, isy, impact_rot * d, true
    elseif c.lethalLaunchAt then return
    elseif t < cfg.recoilEnd then
        local u = ease(fraction(t - hs_end, cfg.recoilEnd - hs_end))
        p.dx, p.dy = lerp(dx, recoil_dx * d, u), lerp(heavy and -3 or -1.5, heavy and 5 or 2, math.sin(u * math.pi))
        p.scaleX, p.scaleY = lerp(isx, heavy and .90 or .94, u), lerp(isy, heavy and 1.12 or 1.07, u)
        p.rotZ = lerp(impact_rot * d, (heavy and -7 or -4) * d, u)
    elseif t < cfg.settleEnd then
        local u = 1 - smooth(fraction(t - cfg.recoilEnd, cfg.settleEnd - cfg.recoilEnd))
        p.dx, p.dy, p.scaleX, p.scaleY, p.rotZ = recoil_dx * d * u, 0, 1 - (heavy and .10 or .06) * u, 1 + (heavy and .12 or .07) * u, (heavy and -7 or -4) * d * u
    end
end
local function knockback_pose(p, kb, age, width, cfg)
    local u = fraction(age, kb.flyDur)
    local out_dir = kb.side == "player" and -1 or 1
    if cfg and cfg.recoilMode == "unified_back" then
        if kb.fromAttack and kb.attackCue then
            local d, cdx = contact(kb.attackCue, width)
            local heavy = kb.attackCue.heavy == true or (kb.attackCue.weight or 1) >= 3
            local start_sx, start_sy = impact_squash(kb.attackCue, cfg)
            local start_rot = -(heavy and 15 or 10) * d
            local blend = math.min(1, u * 4)
            local target_scale = 1 - 0.15 * u
            p.dx = cdx + out_dir * M.KO_FLYOUT_TRAVEL_X * u
            p.dy = math.sin(u * math.pi) * 180 - 86.4 * u * u
            p.rotZ = start_rot + out_dir * 520 * u
            p.scaleX = start_sx * (1 - blend) + target_scale * blend
            p.scaleY = start_sy * (1 - blend) + target_scale * blend
            p.alpha = math.max(0, 1 - (u ^ 2.2))
            p.knockback, p.koStyle, p.launchMs, p.offscreen = true, "flyout", kb.launchMs, false
        else
            p.dx = out_dir * 38.4 * u
            p.dy = -39.6 * ease_in_quad(u)
            p.rotZ = out_dir * 38 * ease(u)
            p.scaleX = 1 + 0.08 * u
            p.scaleY = 1 - 0.24 * u
            p.alpha = math.max(0, 1 - (u ^ 1.5))
            p.knockback, p.koStyle, p.launchMs, p.offscreen = true, "normal_faint", kb.launchMs, false
        end
        return
    end
    local comfort = cfg and cfg.traumaShake == true
    local start_dx, start_dy, start_rot, start_sx, start_sy = 0, 0, 0, 1, 1
    if kb.fromAttack and kb.attackCue then
        local d, cdx = contact(kb.attackCue, width)
        local heavy = comfort and (kb.attackCue.heavy or (kb.attackCue.weight or 1) >= 3)
        local med = comfort and (not heavy) and (kb.attackCue.weight or 1) == 2
        local irot = heavy and 14 or (med and 12 or (comfort and 10 or 6))
        start_dx, start_dy, start_rot = cdx, heavy and -3 or -1.5, irot * d
        start_sx, start_sy = impact_squash(kb.attackCue, cfg)
    end
    local end_dx = out_dir * M.KNOCKBACK_EXIT_X - kb.x
    local hx = comfort and (1 - (1 - u) ^ 1.85) or (u * (1.25 - 0.25 * u))
    local dist_ratio = math.min(1, math.abs(end_dx - start_dx) / 600)
    local v_up = comfort and (320 + 100 * dist_ratio) or (280 + 80 * dist_ratio)
    local grav = comfort and (360 + 115 * dist_ratio) or (320 + 95 * dist_ratio)
    local spin = comfort and (340 + 200 * dist_ratio) or (280 + 180 * dist_ratio)
    local rot_blend = ease(math.min(1, u * 4))
    p.dx = lerp(start_dx, end_dx, hx)
    p.dy = start_dy * (1 - u) + v_up * u - grav * u * u
    p.rotZ = start_rot * (1 - rot_blend) + out_dir * spin * u
    if kb.fromAttack then
        if comfort and u < 0.14 then
            local su = ease(u / 0.14)
            p.scaleX, p.scaleY = lerp(start_sx, 1.18, su), lerp(start_sy, 0.84, su)
        else
            local su = ease(math.min(1, (u - (comfort and 0.14 or 0)) / 0.18))
            p.scaleX, p.scaleY = lerp(comfort and 1.18 or start_sx, 0.98, su), lerp(comfort and 0.84 or start_sy, 0.98, su)
        end
    elseif u < 0.10 then
        local su = ease(u / 0.10)
        p.scaleX, p.scaleY = lerp(1, comfort and 1.14 or 1.08, su), lerp(1, comfort and 0.86 or 0.92, su)
    else
        local su = ease(math.min(1, (u - 0.10) / 0.18))
        p.scaleX, p.scaleY = lerp(comfort and 1.14 or 1.08, 0.98, su), lerp(comfort and 0.86 or 0.92, 0.98, su)
    end
    p.alpha, p.knockback, p.launchMs, p.offscreen = 1, true, kb.launchMs, false
end
-- BEGIN SOLO SINGLE ROOT
entry_distance, entry_delay.enemy = 630, 0.44
local function knockback_wake(frame, kb, pose_now, age)
    local u = age / kb.flyDur
    if pose_now.koStyle ~= "flyout" or u <= 0.08 or #frame.dusts >= 2 then return end
    local direction = kb.side == "player" and -1 or 1
    append(frame.dusts, {uid = kb.uid, x = kb.x + pose_now.dx - direction * (18 + 68 * u),
        y = 84 + pose_now.dy * 0.60, w = 20 + 42 * u, h = 15 + 12 * u,
        alpha = math.min(1, (u - 0.08) * 14) * 0.96 * (1 - u * 0.65), color = "#FFFFFF"})
end
-- END SOLO SINGLE ROOT
local waves = {{{0, 0}, {2, -1}, {-2, 1}, {1, -1}, {-1, 0}, {1, 0}, {0, 0}, {0, 0}},
    {{0, 0}, {4, -2}, {-3, 2}, {2, -1}, {-2, 1}, {1, 0}, {-1, 0}, {0, 0}},
    {{0, 0}, {6, -3}, {-5, 3}, {4, -2}, {-3, 1}, {2, -1}, {-1, 0}, {0, 0}}}
local function projectile(x0, x1, u) return lerp(x0, x1, u), 44 + 200 * u * (1 - u), math.atan(200 * (1 - 2 * u), x1 - x0) * RAD2DEG end
local function push_glow(f, entry, reduce_flash)
    if #f.glows >= 2 then return end
    if reduce_flash and entry.alpha then entry.alpha = math.min(entry.alpha, 0.42) end
    append(f.glows, entry)
end
local function damage_starburst(c, t, cfg, reduce_flash)
    local u = ease(t / cfg.burstDur)
    local w = c.weight or 1
    local heavy = w >= 3
    local is_sp = c.dmgKind == "splash"
    local boost = heavy and 1.32 or (w == 2 and 1.12 or (is_sp and 1.06 or 0.94))
    local raw_alpha = t < 55 and (heavy and .90 or .78) or .72 * (1 - (t - 55) / math.max(1, cfg.burstDur - 55))
    local alpha = reduce_flash and math.min(raw_alpha * 0.45, 0.36) or raw_alpha
    local outer_col = is_sp and "#FF5A36" or (heavy and "#FF4A36" or "#FF9D3B")
    local inner_col = reduce_flash and "#FFE7B3" or "#FFFDF5"
    return {x = c.x, y = 44, weight = w, heavy = heavy, lethal = c.lethal or false,
        progress = u, hitstop = t < 55, reducedFlash = reduce_flash or nil, kind = c.dmgKind or "skill_hit",
        layer = "back", layers = {
        {shape = 106025, w = lerp(20, 48 * boost, u), h = lerp(20, 36 * boost, u), color = outer_col, alpha = alpha},
        {shape = 106025, w = lerp(14, 34 * boost, u), h = lerp(14, 26 * boost, u), color = inner_col, alpha = alpha * .88}}}
end
local function effect(f, c, t, width, present, carry, active_atk, active_kb, cfg, reduce_flash, splash_overflow, previous)
    local k, x, uid = c.kind, c.x, c.uid
    local hs = c.hitstopMs or (cfg.lightHitstopMs or (cfg.hitstopEnd - cfg.lungeEnd))
    if k == "start" then
        local entry_end = cfg.entryMs or cfg.lengths.start
        f.frontAlpha = 1 - fraction(t - cfg.startFadeAt, entry_end - cfg.startFadeAt)
        if cfg.recoilMode == "unified_back" and t < entry_end then
            local t_norm = fraction(t, entry_end)
            for p_uid, entry in pairs(present) do
                local up = f.poses[p_uid]
                if up and not active_kb[p_uid] then
                    local dir = entry.side == "player" and 1 or -1
                    local stagger = ((entry.slot or 1) - 1) * 0.065 + entry_delay[entry.side]
                    local local_t = fraction(t_norm - stagger, math.max(0.25, 1 - stagger))
                    up.dx = up.dx - dir * entry_distance * (1 - ease(local_t))
                    up.dy = up.dy + math.abs(math.sin(local_t * math.pi * 2.5)) * (1 - local_t) * 32.4
                end
            end
        end
        return
    end
    if not x and k ~= "shift" then return end
    local p, departing = f.poses[uid], k == "swallow" and t < cfg.swalDur
    if not p and c.old and (departing or carry and k == "damage" and (c.value or 0) > 0 and not present[uid]) then
        p = pose(); f.poses[uid], f.ghosts[uid] = p, c.old
    end
    if k == "attack" and p and c.targetX and (present[uid] or c.presentBefore) then
        active_atk[uid] = (not active_kb[uid]) and t < (c.cycleEnd or cfg.settleEnd)
        attack_pose(p, c, t, width, cfg)
    elseif k == "damage" and t < cfg.dmgCueDur then
        local fd = cfg.recoilMode == "unified_back" and math.max(cfg.flashDur, hs + 95) or cfg.flashDur
        if c.splashFromX and c.splashFromX ~= x and #f.arcs < 2 then
            append(f.arcs, {kind = "splash", fromX = c.splashFromX, toX = x, y = 44,
                progress = ease(fraction(t, cfg.arcProg)), alpha = 1 - fraction(t - cfg.arcFade, cfg.dmgCueDur - cfg.arcFade),
                color = "#FF5A36", core = "#FFD166"})
        end
        -- A splash hits a separate target even when it belongs to a melee beat.
        if cfg.traumaShake and (not c.fromAttackImpact or c.dmgKind == "splash")
            and (c.value or 0) > 0 and t < cfg.burstDur and not (splash_overflow and splash_overflow[c]) then
            if #f.impacts < 2 then
                append(f.impacts, damage_starburst(c, t, cfg, reduce_flash))
            elseif splash_overflow and c.dmgKind == "splash" and previous < c.atMs then
                splash_overflow[c] = true
                append(splash_overflow, c)
            end
        end
        if t < fd and p and (c.value or 0) > 0 then
            local raw_fa = t < hs and 1 or 1 - fraction(t - hs, fd - hs)
            local fa = reduce_flash and (raw_fa * 0.35) or raw_fa
            local heavy_hit = cfg.traumaShake and ((c.weight or 1) >= 3 or c.lethal)
            p.flashColor = reduce_flash and "#FFD89B" or (heavy_hit and "#FFF4C2" or "#FFFDF5")
            p.flashAlpha = math.max(p.flashAlpha, fa)
            if not active_atk[uid] and not active_kb[uid] then
                local j, kd = 1 - t / fd, c.side == "player" and -1 or 1
                local k_amp = cfg.traumaShake and ((c.weight or 1) >= 3 and 9.5 or ((c.weight or 1) == 2 and 7.0 or 5.2)) or 4.5
                local tilt = cfg.traumaShake and (k_amp + 2.5) or 6
                local stretch = cfg.traumaShake and .09 or .06
                p.dx, p.rotZ = p.dx + k_amp * kd * math.sin(t * .16) * j, p.rotZ - tilt * kd * j
                p.scaleX, p.scaleY = p.scaleX + stretch * j, p.scaleY - stretch * j
            end
        end
        if t < fd and p and c.absorbed > 0 then
            local h = fd / 2
            local u = 1 - math.abs(t - h) / h
            p.shieldColor, p.shieldScale = "#BCEBFF", 1 + (cfg.traumaShake and .24 or .20) * u
            push_glow(f, {uid = uid, kind = "shield_block", layer = "under", x = x, y = 44, shape = 107012,
                color = "#5AC8FF", scale = lerp(0.95, cfg.traumaShake and 1.38 or 1.32, u), alpha = (cfg.traumaShake and 0.68 or 0.62) * u}, reduce_flash)
        end
    elseif k == "impact" and #f.impacts < 2 then
        local burst_dur = (c.heavy and cfg.heavyBurstDur) or cfg.burstDur
        if t < burst_dur then
            local d, dx = contact(c, width)
            local w = c.weight or 1
            local heavy = cfg.traumaShake and (c.heavy or w >= 3)
            local med = cfg.traumaShake and (not heavy) and w == 2
            local u, center = ease(t / burst_dur), x + dx + d * (width / 2 - 3)
            local boost = heavy and 1.36 or (med and 1.18 or (w == 3 and 1.20 or 1.00))
            local peak_a = cfg.traumaShake and (heavy and .88 or (med and .82 or .74)) or .58
            local tail_a = cfg.traumaShake and (heavy and .78 or (med and .70 or .62)) or .50
            local raw_alpha = t < hs and peak_a or tail_a * (1 - (t - hs) / math.max(1, burst_dur - hs))
            local alpha = reduce_flash and math.min(raw_alpha * 0.42, 0.38) or raw_alpha
            local outer_col = heavy and "#FF4530" or (med and "#FF9A36" or "#FFD76B")
            local inner_col = reduce_flash and "#FFE7B3" or "#FFFDF5"
            append(f.impacts, {x = center, y = 44, weight = w, heavy = heavy or false, lethal = c.lethal or false,
                progress = u, hitstop = t < hs, reducedFlash = reduce_flash or nil, layer = "back", layers = {
                {shape = 106025, w = lerp(24, 56 * boost, u), h = lerp(24, 42 * boost, u), color = outer_col, alpha = alpha},
                {shape = 106025, w = lerp(18, 40 * boost, u), h = lerp(18, 30 * boost, u), color = inner_col, alpha = alpha * .90}}})
        end
    elseif k == "buff" and p and not active_kb[uid] then
        local sd = c.side == "enemy" and -1 or 1
        local is_debuff = (c.atk or 0) < 0 or ((c.hp or 0) < 0 and (c.atk or 0) == 0)
        local dur = c.durMs > 0 and c.durMs or cfg.buffDur
        if is_debuff then
            local u = fraction(t, dur)
            local pulse = math.sin(u * math.pi)
            local drop = cfg.traumaShake and 9 or 5
            p.dy, p.rotZ = p.dy - drop * pulse, p.rotZ - (cfg.traumaShake and 9 or 5) * sd * (1 - u)
            p.scaleX, p.scaleY = p.scaleX * (1 - .11 * pulse), p.scaleY * (1 - .13 * pulse)
            p.debuffGlow = pulse
            push_glow(f, {uid = uid, kind = "debuff", layer = "under", x = x, y = 44, shape = 107012,
                color = "#E84A6F", scale = lerp(1.24, 0.90, u), alpha = 0.62 * pulse}, reduce_flash)
            if c.originX and c.originX ~= x and t < cfg.buff2 and #f.arcs < 2 then
                append(f.arcs, {kind = "debuff", fromX = c.originX, toX = x, y = 44,
                    progress = ease(fraction(t, cfg.buff1)), alpha = 1 - fraction(t - cfg.buff1, cfg.buff2 - cfg.buff1),
                    color = "#E84A6F", core = "#FFB3C6"})
            end
        else
            local hop = cfg.traumaShake and 17 or 13
            if t < cfg.buff1 then
                local u = ease(t / cfg.buff1)
                p.dy, p.scaleX, p.scaleY, p.rotZ, p.buffGlow = p.dy + hop * u, lerp(1, 1.13, u), lerp(1, 1.19, u), p.rotZ + 6 * sd * u, u
            elseif t < cfg.buff2 then
                local u = smooth((t - cfg.buff1) / (cfg.buff2 - cfg.buff1))
                p.dy, p.scaleX, p.scaleY, p.rotZ, p.buffGlow = p.dy + lerp(hop, -3, u), lerp(1.13, 1.06, u), lerp(1.19, .94, u), p.rotZ + lerp(6, -3, u) * sd, 1 - u
            else
                local u = smooth((t - cfg.buff2) / (cfg.buffDur - cfg.buff2))
                p.dy, p.scaleX, p.scaleY, p.rotZ = p.dy + lerp(-3, 0, u), lerp(1.06, 1, u), lerp(.94, 1, u), p.rotZ + lerp(-3, 0, u) * sd
            end
            local g_alpha = (p.buffGlow or 0) * 0.62
            if g_alpha > 0.04 then
                push_glow(f, {uid = uid, kind = "buff", layer = "under", x = x, y = 44, shape = 107012,
                    color = "#5CE676", scale = lerp(0.95, 1.40, p.buffGlow or 0), alpha = g_alpha}, reduce_flash)
            end
            if c.originX and c.originX ~= x and t < cfg.buff2 and #f.arcs < 2 then
                append(f.arcs, {kind = "buff", fromX = c.originX, toX = x, y = 44,
                    progress = ease(fraction(t, cfg.buff1)), alpha = 1 - fraction(t - cfg.buff1, cfg.buff2 - cfg.buff1),
                    color = "#5CE676", core = "#FFF3A8"})
            end
        end
    elseif k == "perk" then
        local dur = c.durMs > 0 and c.durMs or cfg.lengths.perk
        local u = fraction(t, dur)
        if c.shieldBreak then
            local fade = 1 - ease(u)
            if p then
                p.shieldColor, p.shieldScale, p.shieldBroken = "#8CE6FF", lerp(1.12, 1.56, ease(u)), true
            end
            push_glow(f, {uid = uid, kind = "shield_break", layer = "under", x = x, y = 44, shape = 107012,
                color = "#8CE6FF", scale = lerp(1.08, 1.64, ease(u)), alpha = 0.76 * fade}, reduce_flash)
            if u < 0.72 and #f.dusts <= 3 then
                local eu = ease(u / 0.72)
                for i = -1, 1, 2 do
                    append(f.dusts, {x = x + (16 + 26 * eu) * i, y = 48 + 18 * eu - 20 * eu * eu,
                        w = lerp(16, 7, eu), h = lerp(14, 6, eu), alpha = (1 - eu) * 0.95,
                        shape = 106025, color = i < 0 and "#8CE6FF" or "#E6FAFF"})
                end
            end
        elseif c.perkGranted and present[uid] then
            local pulse = math.sin(u * math.pi)
            if p and not active_kb[uid] then
                p.scaleX, p.scaleY = p.scaleX * (1 + .10 * pulse), p.scaleY * (1 + .10 * pulse)
            end
            local is_def = c.perkId == "melon" or c.perkId == "coconut" or c.perkId == "garlic"
            push_glow(f, {uid = uid, kind = "perk", layer = "under", x = x, y = 44, shape = 107012,
                color = is_def and "#5AC8FF" or "#5CE676", scale = lerp(0.92, 1.32, pulse), alpha = 0.60 * pulse}, reduce_flash)
        end
    elseif (k == "skill" or k == "knock_out") and not c.noop and c.liveCaster and present[c.castUid or uid] then
        local dur = c.durMs > 0 and c.durMs or cfg.skillDur
        local col = INTENT_COLORS[c.intent] or INTENT_COLORS.skill
        local target_uid = c.castUid or uid
        local cp = f.poses[target_uid]
        if cfg.recoilMode == "unified_back" then
            local u = fraction(t, dur)
            local pulse = math.sin(u * math.pi)
            if cp and not active_atk[target_uid] and not active_kb[target_uid] then
                cp.dy = cp.dy + 22 * pulse
                cp.scaleX = cp.scaleX * (1 + 0.13 * pulse)
                cp.scaleY = cp.scaleY * (1 + 0.13 * pulse)
                cp.highlighted = true
            end
            push_glow(f, {uid = target_uid, kind = c.intent or "skill", layer = "under", x = x, y = 44, shape = 107012,
                color = col, scale = lerp(0.92, 1.48, pulse), alpha = math.max(0.18, 0.78 * pulse)}, reduce_flash)
        else
            local up_t = math.min(cfg.skillUp, dur * 0.40)
            local up = t < up_t
            local u = up and fraction(t, up_t) or fraction(t - up_t, dur - up_t)
            if cp and not active_atk[target_uid] and not active_kb[target_uid] then
                local lift = up and ease(u) or (1 - smooth(u))
                cp.dy = cp.dy + (cfg.traumaShake and 12 or 7) * lift
                cp.scaleX = cp.scaleX * (1 + (cfg.traumaShake and 0.09 or 0.06) * lift)
                cp.scaleY = cp.scaleY * (1 + (cfg.traumaShake and 0.12 or 0.08) * lift)
                cp.highlighted = true
            end
            local gs = cfg.traumaShake and 1.48 or 1.42
            local ga = cfg.traumaShake and .74 or .68
            push_glow(f, {uid = target_uid, kind = c.intent or "skill", layer = "under", x = x, y = 44, shape = 107012, color = col,
                scale = up and lerp(1, gs, u) or lerp(gs, 1.10, u),
                alpha = up and lerp(cfg.traumaShake and .24 or .20, ga, u) or lerp(ga, 0, u)}, reduce_flash)
        end
    elseif k == "snipe" and #f.projectiles < 2 then
        local px, py, rot = projectile(x, c.targetX, t / cfg.snipeDur)
        local tx, ty, trot = projectile(x, c.targetX, fraction(t - cfg.snipeLag, cfg.snipeDur))
        local tx2, ty2 = projectile(x, c.targetX, fraction(t - 2 * cfg.snipeLag, cfg.snipeDur))
        append(f.projectiles, {x = px, y = py, w = 15, h = 15, rotZ = rot, color = "#FF8C3B",
            trail = {x = tx, y = ty, w = 26, h = 8, rotZ = trot}, tail = {x = tx2, y = ty2, alpha = .42}})
    elseif k == "summon" then
        local sd, up = c.side == "enemy" and -1 or 1, t < cfg.sum1
        local u = up and t / cfg.sum1 or (t < cfg.sum2 and (t - cfg.sum1) / (cfg.sum2 - cfg.sum1) or (t - cfg.sum2) / (cfg.summonDur - cfg.sum2))
        if cfg.recoilMode == "unified_back" then
            if p then
                local st = fraction(t, cfg.summonDur)
                local drop_y = (1 - ease_out_back(st)) * 100.8
                local squash = st > 0.7 and (math.sin(((st - 0.7) / 0.3) * math.pi) * 0.18) or 0
                local eu = ease(st)
                p.dy = math.max(-8.6, drop_y)
                p.scaleX = 0.65 + 0.35 * eu + squash
                p.scaleY = 0.65 + 0.35 * eu - squash * 0.8
                p.alpha = math.min(1, st * 2.4)
                p.rotZ = 0
            end
        else
            if p and up then local eu = ease(u); p.alpha, p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(.30, 1, u), lerp(22, -4, eu), lerp(.74, 1.15, eu), lerp(.66, .88, eu), lerp(-7, 5, eu) * sd
            elseif p and t < cfg.sum2 then local su = smooth(u); p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(-4, 5, su), lerp(1.15, .95, su), lerp(.88, 1.08, su), lerp(5, -2, su) * sd
            elseif p and t < cfg.summonDur then local su = smooth(u); p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(5, 0, su), lerp(.95, 1, su), lerp(1.08, 1, su), lerp(-2, 0, su) * sd end
        end
        if up then
            push_glow(f, {uid = uid, kind = "summon", layer = "under", x = x, y = 44, shape = 107012,
                color = "#64C8FF", scale = lerp(0.85, 1.36, ease(u)), alpha = 0.56 * (1 - u)}, reduce_flash)
        end
        if (up or carry) and #f.dusts <= 3 then
            local du = carry and 0 or u; local eu = ease(du); local size = 1 + .95 * eu
            if cfg.traumaShake then
                for _, i in ipairs({-1, 1}) do
                    append(f.dusts, {x = x + (15 + 14 * eu) * i, y = 44 - 7 + 6 * eu,
                        w = 18 * size, h = 13 * size, alpha = 1 - du, shape = 106025,
                        color = i < 0 and "#FFFFFF" or "#EEF6FF"})
                end
            else
                for i = -1, 1 do append(f.dusts, {x = x + (13 + 11 * eu) * i, y = 44 - (i == 0 and 9 or 6) + 5 * eu,
                    w = (i == 0 and 15 or 11) * size, h = (i == 0 and 11 or 8) * size, alpha = 1 - du, shape = 106025, color = i == 0 and "#FFF3D1" or "#F5D8A3"}) end
            end
        end
    elseif k == "shift" and p and not active_kb[uid] then
        local prog = cfg.recoilMode == "unified_back" and ease(fraction(t, cfg.shiftDur)) or smooth(t / cfg.shiftDur)
        p.dx = p.dx + c.value * (1 - prog)
    elseif departing and p and c.old then
        local u, distance = t / cfg.swalDur, (c.targetX or x) - x
        p.dx, p.alpha, p.scaleX, p.rotZ = sign(distance) * math.min(22, math.abs(distance)) * ease(u), 1 - u, 1 - .40 * u, sign(distance) * 14 * u; p.scaleY = p.scaleX
        if present[uid] then p.dx = p.dx + x - present[uid].x end
    elseif k == "transform" and p then
        local u = fraction(t, cfg.transDur)
        p.scaleX = lerp(.80, 1, ease(u))
        p.scaleY, p.previousId, p.previousAlpha = p.scaleX, c.old and c.old.unit.id, 1 - fraction(t, cfg.transFade)
        push_glow(f, {uid = uid, kind = "transform", layer = "under", x = x, y = 44, shape = 107012,
            color = "#C084FF", scale = lerp(0.95, 1.44, ease(u)), alpha = 0.64 * (1 - u)}, reduce_flash)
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
            local peak_sc = 1.12
            if cfg.traumaShake then
                if c.label == "loss" and ((c.weight or 1) >= 3 or (c.value or 0) >= 8) then peak_sc = 1.36
                elseif (c.label == "loss" and ((c.weight or 1) == 2 or c.lethal)) or c.label == "shield" then peak_sc = 1.24 end
            end
            local base_sc = cfg.traumaShake and .78 or .80
            c.floatY = (cfg.traumaShake and 18 or 16) * ease(fraction(t - cfg.popIn, rise))
            c.y = c.lane or (t < cfg.popIn and lerp(90, 114, ease(t / cfg.popIn)) or lerp(114, 134, ease((t - cfg.popIn) / rise)))
            c.scale = t < cfg.popIn and lerp(base_sc, peak_sc, ease(t / cfg.popIn)) or lerp(peak_sc, 1, smooth(fraction(t - cfg.popIn, cfg.popSettle)))
            c.alpha, c.w, c.h, c.fontSize, c.text = 1 - fraction(t - cfg.popFadeAt, fade), 96, 38, 18, popup_text(c)
            c.plateColor, c.plateAlpha, c.icon = "#FFF5DA", .96, c.label == "state" and c.value or 107015
            append(f.popups, c)
        end
    end
end
local function sample(plan, t, opts, limit, previous, anchors, splash_overflow)
    local cfg = plan.cfg or PACES.legacy
    local f = {cursorSeq = 0, board = plan.openingBoard, poses = {}, shake = {x = 0, y = 0}, frontAlpha = 0,
        ghosts = {}, glows = {}, projectiles = {}, impacts = {}, arcs = {}, dusts = {}, popups = {}}
    local pending, merged, active_atk, active_kb = {}, {}, {}, {}
    local width = (opts and opts.portraitWidth) or 66
    local no_shake = opts and (opts.reduceMotion or opts.screen_shake == false)
    local reduce_flash = opts and (opts.reduceFlash == true or (opts.reduceFlash == nil and opts.reduceMotion == true)) or false
    for _, c in ipairs(plan.commits) do
        if c.atMs > t or (limit and c.seq > limit) then break end
        f.cursorSeq, f.board, f.event, f.eventMeta = c.seq, c.board, c.event, c.meta
        if not (c.meta and c.meta.noop) then
            f.displayEvent, f.displayMeta = c.event, c.meta
        end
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
    local queued_splashes = splash_overflow and #splash_overflow or 0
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
            knockback_pose(p, kb, age, width, cfg)
            -- BEGIN SOLO SINGLE ROOT
            knockback_wake(f, kb, p, age)
            -- END SOLO SINGLE ROOT
            if present[kb.uid] and present[kb.uid].x ~= kb.x then p.dx = p.dx + kb.x - present[kb.uid].x end
        elseif age >= kb.flyDur and present[kb.uid] then
            active_kb[kb.uid] = true
            local p = f.poses[kb.uid]
            local out_dir = kb.side == "player" and -1 or 1
            p.dx, p.alpha, p.knockback, p.offscreen = out_dir * M.KNOCKBACK_EXIT_X - present[kb.uid].x, 0, true, true
        end
    end
    local pop_win = plan.popupDur or cfg.popupDur
    local trauma, trauma_dir, trauma_age, trauma_best_rem = 0, 1, 0, 0
    local trauma_seen_at = nil
    for _, beat in ipairs(plan.beats) do
        if beat.startMs > t then break end
        if beat.endMs + pop_win > t or (previous and beat.endMs > previous) then
            for _, c in ipairs(beat.cues) do
                local age = t - c.atMs
                local bd = (c.kind == "impact" and c.heavy and cfg.heavyBurstDur) or cfg.burstDur
                local flash = c.kind == "damage" and cfg.flashDur or c.kind == "impact" and bd or c.kind == "summon" and cfg.sum1
                local carry = flash and previous and previous < c.atMs and age >= flash
                if c.kind == "popup" and c.x and not f.result and age >= 0 and age < c.durMs then
                    local key = c.x .. ":" .. (c.uid or "") .. ":" .. c.label .. (c.text and c.value == nil and c.text or "")
                    local last = merged[key]
                    if type(c.value) == "number" and last and c.atMs - last.atMs <= 100 then
                        last.value, last.age, last.atMs = last.value + c.value, age, c.atMs
                    else
                        local p = {}; for field, v in pairs(c) do p[field] = v end
                        p.age, p.order, merged[key] = age, #pending + 1, p; append(pending, p)
                    end
                elseif age >= 0 and (age < c.durMs or carry) then
                    local at = carry and c.kind ~= "summon" and 0 or age
                    effect(f, c, at, width, present, carry, active_atk, active_kb, cfg, reduce_flash,
                        splash_overflow, previous)
                    if not no_shake and (c.kind == "impact" or (c.kind == "damage" and (c.value or 0) > 0)) then
                        local direction = c.targetX and (c.kind == "impact" and sign(c.targetX - c.x) or sign((c.x or 0) - c.targetX))
                            or (c.side == "player" and -1 or 1)
                        if cfg.traumaShake then
                            -- Avoid double-counting impact + its same-millisecond paired damage(s).
                            local bucket = c.atMs
                            if c.kind == "impact" or trauma_seen_at ~= bucket then
                                local base = TRAUMA_BY_WEIGHT[c.weight or 2] or TRAUMA_BY_WEIGHT[2]
                                local rem = math.max(0, base - TRAUMA_DECAY * (age / 1000))
                                if rem > 0 then
                                    if c.kind == "impact" then trauma_seen_at = bucket end
                                    trauma = math.min(1, trauma + rem)
                                    if rem >= trauma_best_rem then
                                        trauma_best_rem, trauma_dir, trauma_age = rem, direction ~= 0 and direction or 1, age
                                    end
                                end
                            end
                        elseif age < cfg.shakeDur then
                            local w = (waves[c.weight or 2] or waves[2])[math.floor(age / cfg.shakeStep) + 1]
                            if math.abs(w[1]) > math.abs(f.shake.x) then f.shake.x, f.shake.y = w[1] * direction, w[2] end
                        end
                    end
                end
            end
        end
    end
    if cfg.traumaShake and not no_shake and trauma > 0 then
        local shake = trauma * trauma
        local phase = (trauma_age / 1000) * 34.0
        local sx = TRAUMA_MAX_X * shake * math.sin(phase * 1.7 + 1.25) * trauma_dir
        local sy = TRAUMA_MAX_Y * shake * math.sin(phase * 2.3 + 0.6)
        f.shake.x = math.floor(sx * 10 + 0.5) / 10
        f.shake.y = math.floor(sy * 10 + 0.5) / 10
        f.shake.trauma = trauma
    end
    -- Leave regular bursts their slots and retry only earlier overflow, once per cue.
    for _ = 1, math.min(queued_splashes, 2 - #f.impacts) do
        local c = table.remove(splash_overflow, 1)
        local age = t - c.atMs
        local burst_age = age < cfg.dmgCueDur and age < cfg.burstDur and age or 0
        append(f.impacts, damage_starburst(c, burst_age, cfg, reduce_flash))
    end
    popups(f, pending, cfg); return f
end
function M.sample(plan, timeMs, opts) return sample(plan, math.max(0, timeMs), opts) end
-- A manual event boundary freezes game time while an already launched pet finishes flying.
-- Keep its visual origin until both clocks have passed the flight, including after step/resume.
local function update_flight_anchors(knockbacks, anchors, previous, clock, vclock, dt, stopped)
    if dt >= 2000 then
        for uid in pairs(anchors) do anchors[uid] = nil end
    end
    if dt <= 0 then return end
    for _, kb in ipairs(knockbacks or {}) do
        local age, origin = clock - kb.launchMs, anchors[kb.uid]
        if dt < 2000 and previous < kb.launchMs and age > kb.flyDur * 0.25 then
            anchors[kb.uid] = vclock - kb.flyDur * 0.12
        elseif stopped and not origin and age >= 0 and age < kb.flyDur then
            anchors[kb.uid] = vclock - age
        elseif origin and age >= kb.flyDur and vclock - origin >= kb.flyDur then
            anchors[kb.uid] = nil
        end
    end
end

function M.player(plan, opts)
    local p, clock, vclock, real, speed, paused, position, next_sound = {}, 0, 0, 0, 1, false, 0, 1
    local active, occupied, last, due_last, settled, requests, heard_impact, anchors = nil, 0, {}, {}, {}, {}, nil, {}
    local due, splash_overflow = {}, {}
    local stop_at_ms, pending_stop_at_ms = nil, nil
    local boundaries = plan.event_boundaries or {}
    local max_clock = (plan.endMs or 0) + (plan.tailMs or 300)
    for _, kb in ipairs(plan.knockbacks or {}) do
        if kb.finishMs and kb.finishMs > max_clock then max_clock = kb.finishMs end
    end
    local frame = sample(plan, 0, opts, 0)
    local function sync_position(seq)
        position = 0
        while plan.commits[position + 1] and plan.commits[position + 1].seq <= seq do
            position = position + 1
        end
    end
    local function render(limit, previous)
        anchors._vclock = vclock
        frame = sample(plan, clock, opts, limit, previous, anchors, previous and splash_overflow)
        if limit or clock >= max_clock then splash_overflow = {} end
        sync_position(frame.cursorSeq)
        return frame
    end
    local function play(skip)
        due = {}
        local best, confirmed, batch = nil, {}, {}
        local req_best = {}
        while plan.sounds[next_sound] and plan.sounds[next_sound].atMs <= clock do
            local s = plan.sounds[next_sound]; next_sound = next_sound + 1
            local h, battle = M.SOUND_HOOKS[s.soundKey], s.battleId or plan
            if h then
                local allowed = (not skip or s.result) and not (s.result and settled[battle])
                    and not requests[s.requestId] and not (s.impactSeq and s.impactSeq == heard_impact)
                if allowed then
                    append(batch, s)
                    if s.requestId then
                        local prev = req_best[s.requestId]
                        if not prev or h.priority > M.SOUND_HOOKS[prev.soundKey].priority then
                            req_best[s.requestId] = s
                        end
                    end
                    if real - (last[s.soundKey] or -math.huge) >= h.minGapMs
                        and (not active or real >= occupied or h.priority > M.SOUND_HOOKS[active.soundKey].priority)
                        and (not best or h.priority > M.SOUND_HOOKS[best.soundKey].priority) then
                        best = s
                    end
                end
            end
            if s.requestId then confirmed[s.requestId] = true end
        end
        for id in pairs(confirmed) do requests[id] = true end

        -- Build ordered due_sounds() queue without 1-voice occupancy swallowing complementary cues.
        local batch_impact = heard_impact
        for i = 1, #batch do
            local s = batch[i]
            if s.soundKey == "impact" or s.soundKey == "heavy_impact" then batch_impact = s.seq end
        end
        local due_candidates = {}
        for i = 1, #batch do
            local s = batch[i]
            local h = M.SOUND_HOOKS[s.soundKey]
            local req_ok = (not s.requestId) or req_best[s.requestId] == s
            local imp_ok = not (s.impactSeq and s.impactSeq == batch_impact)
            if req_ok and imp_ok and real - (due_last[s.soundKey] or -math.huge) >= h.minGapMs then
                append(due_candidates, s)
            end
        end
        table.sort(due_candidates, function(a, b)
            if a.atMs ~= b.atMs then return a.atMs < b.atMs end
            local pa, pb = M.SOUND_HOOKS[a.soundKey].priority, M.SOUND_HOOKS[b.soundKey].priority
            if pa ~= pb then return pa > pb end
            return (a.seq or 0) < (b.seq or 0)
        end)
        local seen_key = {}
        for i = 1, #due_candidates do
            local s = due_candidates[i]
            local battle = s.battleId or plan
            if not seen_key[s.soundKey] and not (s.result and settled[battle]) then
                seen_key[s.soundKey] = true
                due_last[s.soundKey] = real
                append(due, s)
                if s.soundKey == "impact" or s.soundKey == "heavy_impact" then heard_impact = s.seq end
            end
        end
        if best then
            active, last[best.soundKey], occupied = best, real, real + M.SOUND_HOOKS[best.soundKey].occupancyMs
            if best.result then settled[best.battleId or plan] = true end
            if best.soundKey == "impact" or best.soundKey == "heavy_impact" then heard_impact = best.seq end
        end
        for i = 1, #due do
            if due[i].result then settled[due[i].battleId or plan] = true end
        end
    end
    local function next_boundary_end_after(t_ms)
        for i = 1, #boundaries do
            if boundaries[i].endMs > t_ms + 1e-6 then
                return boundaries[i].endMs, i
            end
        end
        return nil, nil
    end
    function p.active_sound() return active end
    function p.due_sounds()
        local out = {}
        for i = 1, #due do out[i] = due[i] end
        return out
    end
    function p.clock_ms() return clock end
    function p.is_paused() return paused end
    function p.get_speed() return speed end
    function p.event_boundaries() return boundaries end
    function p.stop_at_ms() return stop_at_ms end
    function p.get_event_stop() return stop_at_ms, pending_stop_at_ms end
    function p.current_event_index()
        local idx = 0
        for i = 1, #boundaries do
            if clock + 1e-6 >= boundaries[i].endMs then idx = i else break end
        end
        return idx
    end
    function p.has_active_knockbacks()
        for _, kb in ipairs(plan.knockbacks or {}) do
            local anchored = anchors[kb.uid]
            local age = anchored and (vclock - anchored) or (clock - kb.launchMs)
            if age >= 0 and age < kb.flyDur then return true end
        end
        return false
    end
    function p.set_speed(a, b) local n = b or a; assert(n == 1 or n == 2 or n == 3); speed = n end
    function p.set_paused(a, b)
        local want = (b ~= nil and b or a) == true
        if want then
            if stop_at_ms ~= nil then pending_stop_at_ms = stop_at_ms end
            paused, active, due, splash_overflow = true, nil, {}, {}
        else
            if stop_at_ms == nil and pending_stop_at_ms ~= nil then
                stop_at_ms = pending_stop_at_ms
            end
            paused = false
        end
        return paused
    end
    function p.toggle_pause()
        return p.set_paused(not paused)
    end
    function p.clear_event_stop()
        stop_at_ms, pending_stop_at_ms = nil, nil
    end
    function p.set_event_stop(s, ps)
        stop_at_ms, pending_stop_at_ms = s, ps
    end
    function p.set_stop_at_current_event_end()
        if paused then return nil end
        if stop_at_ms ~= nil and stop_at_ms > clock + 1e-6 then
            pending_stop_at_ms = stop_at_ms
            return stop_at_ms
        end
        local target = next_boundary_end_after(clock)
        stop_at_ms, pending_stop_at_ms = target, target
        return target
    end
    function p.step_event_play()
        if pending_stop_at_ms ~= nil and pending_stop_at_ms > clock + 1e-6 then
            stop_at_ms = pending_stop_at_ms
            paused = false
            return frame, stop_at_ms
        end
        local target = next_boundary_end_after(clock)
        if not target then
            paused, stop_at_ms, pending_stop_at_ms = true, nil, nil
            return frame, nil
        end
        stop_at_ms, pending_stop_at_ms, paused = target, target, false
        return frame, target
    end
    function p.seek_event(a, b)
        local idx = math.max(0, math.min(#boundaries, math.floor(tonumber(b or a) or 0)))
        paused, active, due, heard_impact, anchors, splash_overflow = true, nil, {}, nil, {}, {}
        stop_at_ms, pending_stop_at_ms = nil, nil
        if idx == 0 or not boundaries[idx] then
            clock, vclock, next_sound = 0, 0, 1
            return render(0)
        end
        local ev = boundaries[idx]
        clock, vclock, next_sound = ev.endMs, ev.endMs, 1
        while plan.sounds[next_sound] and plan.sounds[next_sound].atMs <= clock do next_sound = next_sound + 1 end
        return render(ev.endSeq)
    end
    function p.rewind_event()
        local target_idx = 0
        for i = #boundaries, 1, -1 do
            if boundaries[i].endMs < clock - 1e-6 then
                target_idx = i
                break
            end
        end
        return p.seek_event(target_idx)
    end
    local function step(offset)
        paused, active, due, heard_impact, anchors, splash_overflow = true, nil, {}, nil, {}, {}
        stop_at_ms, pending_stop_at_ms = nil, nil
        position = math.max(0, math.min(#plan.commits, position + offset))
        local c = plan.commits[position]; clock, vclock, next_sound = c and c.atMs or 0, c and c.atMs or 0, 1
        while c and plan.sounds[next_sound] and plan.sounds[next_sound].atMs <= clock do next_sound = next_sound + 1 end
        return render(c and c.seq or 0)
    end
    p.step_next, p.step_prev = function() return step(1) end, function() return step(-1) end
    function p.skip_to_end()
        active, due, clock, vclock, paused, anchors, splash_overflow = nil, {}, max_clock, max_clock, true, {}, {}
        stop_at_ms, pending_stop_at_ms = nil, nil
        play(true)
        return render(plan.endSeq)
    end
    function p.restart()
        clock, vclock, speed, paused, position, next_sound, active, due, heard_impact, settled, anchors, splash_overflow = 0, 0, 1, false, 0, 1, nil, {}, nil, {}, {}, {}
        stop_at_ms, pending_stop_at_ms = nil, nil
        return render(0)
    end
    function p.update(a, b)
        local dt = math.max(0, b or a) * 1000; real = real + dt
        if paused then due = {}; return frame end
        local previous = position == 0 and -1 or clock
        local step_ms = dt * speed
        local hit_stop = false
        if stop_at_ms ~= nil then
            if clock < stop_at_ms and clock + step_ms >= stop_at_ms then
                step_ms = stop_at_ms - clock
                clock = stop_at_ms
                vclock = vclock + step_ms
                hit_stop = true
            elseif clock >= stop_at_ms then
                -- Holding at boundary while a hitch-anchored knockback finishes cleanly
                vclock = vclock + step_ms
                hit_stop = true
            else
                clock = math.min(max_clock, clock + step_ms)
                vclock = vclock + step_ms
            end
        else
            clock = math.min(max_clock, clock + step_ms)
            vclock = vclock + step_ms
        end
        update_flight_anchors(plan.knockbacks, anchors, previous, clock, vclock, dt, hit_stop)
        play(false)
        local out = render(nil, previous)
        if hit_stop and not p.has_active_knockbacks() then
            paused, active, stop_at_ms, pending_stop_at_ms = true, nil, nil, nil
        end
        return out
    end
    return p
end
return M
