-- Deterministic shop micro-animation engine for Turtle Pack v4 (pure Lua 5.3/5.4).
-- Consumes `turtle_shop_controller` ui_feedback_events and samples per-slot spring poses.
local audio_catalog = require("autopets.audio_catalog")

local M = {}
local DURATIONS = {
    buy = 320, sell = 280, reroll = 240, freeze = 280, unfreeze = 240,
    feed = 360, merge = 400, level_up = 520, swap = 240, reward = 360, faint = 260, error = 260,
}
local SOUND_FOR_KIND = {
    buy = "buy", sell = "sell", reroll = "reroll", freeze = "freeze", unfreeze = "unfreeze",
    feed = "feed", merge = "merge", level_up = "level_up", swap = "swap", reward = "reward", faint = "faint", error = "error",
}
M.SOUND_PRIORITY = {}
for kind, key in pairs(SOUND_FOR_KIND) do
    M.SOUND_PRIORITY[kind] = audio_catalog.priority(key)
end

local function clamp(x, lo, hi) return x < lo and lo or (x > hi and hi or x) end
local function frac(t, d) return clamp(d > 0 and t / d or 1, 0, 1) end
local function lerp(a, b, u) return a + (b - a) * u end
local function ease_out(u) return 1 - (1 - u) ^ 3 end
local function smooth(u) return u * u * (3 - 2 * u) end

local function empty_pose()
    return {dx = 0, dy = 0, scaleX = 1, scaleY = 1, rotZ = 0, alpha = 1, flash = 0,
        glowColor = nil, glowAlpha = 0, ringScale = 0, ringAlpha = 0,
        popupText = nil, popupColor = nil, popupY = 0, popupAlpha = 0}
end

-- The toast uses cream lettering on this fill. Keep the bright accents on
-- the portraits, with deeper amber and slate for the transient message.
local function set_popup(p, text, color, u)
    if not text or text == "" then return end
    p.popupText, p.popupColor, p.popupY = text, color or "#482D0B", lerp(6, 34, ease_out(u))
    p.popupAlpha = u < .2 and (u / .2) or (u > .65 and clamp(1 - (u - .65) / .35, 0, 1) or 1)
end

local function sample_track(tr, age)
    local p, d = empty_pose(), tr.durMs
    if age < 0 or age >= d then return p end
    local u, k = frac(age, d), tr.kind
    if k == "buy" or k == "reward" then
        if age < 55 then
            local s = (age / 55) ^ 2
            p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(28, 6, s), lerp(.94, .90, s), lerp(1.06, 1.12, s), lerp(-5, -2, s)
        elseif age < 100 then
            local s = ease_out((age - 55) / 45)
            p.dy, p.scaleX, p.scaleY, p.rotZ, p.flash = lerp(6, -3, s), lerp(.90, 1.14, s), lerp(1.12, .86, s), lerp(-2, 3.5, s), (1 - s) * .36
        elseif age < 200 then
            local s = smooth((age - 100) / 100)
            p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(-3, 9, s), lerp(1.14, .92, s), lerp(.86, 1.10, s), lerp(3.5, -2.5, s)
        else
            local s = smooth((age - 200) / (d - 200))
            p.dy, p.scaleX, p.scaleY, p.rotZ = lerp(9, 0, s), lerp(.92, 1, s), lerp(1.10, 1, s), lerp(-2.5, 0, s)
        end
        -- The landing accent peaks on contact, then settles with the rebound.
        local landing = age < 95 and smooth(age / 95) or 1 - smooth((age - 95) / (d - 95))
        p.glowColor, p.glowAlpha = k == "reward" and "#FFD24C" or "#90F0BF", landing * .78
        p.flashColor = k == "reward" and "#FFF2A8" or "#B8FFDE"
        set_popup(p, tr.popupText, k == "reward" and "#994703" or "#185939", u)
    elseif k == "feed" then
        local half, amp = age < 180 and age / 180 or (age - 180) / 180, age < 180 and 1.0 or .68
        local bite = math.sin(half * math.pi)
        p.scaleX, p.scaleY = 1 + .15 * amp * bite, 1 - .14 * amp * bite
        p.dy, p.rotZ = 5 * amp * bite, 7 * amp * math.sin(half * math.pi * 2)
        p.flash, p.glowColor, p.glowAlpha = age < 80 and (1 - age / 80) * .30 or 0, "#6EE77A", (1 - u) * .68
        set_popup(p, tr.popupText or "+增益", "#236435", u)
    elseif k == "merge" or k == "level_up" then
        local peak = k == "level_up" and 1.26 or 1.18
        if age < 80 then
            local s = ease_out(age / 80)
            p.scaleX, p.scaleY, p.dy, p.rotZ = lerp(1, .86, s), lerp(1, .86, s), -3 * s, -5 * s
        elseif age < 220 then
            local s = ease_out((age - 80) / 140)
            p.scaleX, p.scaleY, p.dy = lerp(.86, peak, s), lerp(.86, peak, s), lerp(-3, 10, s)
            p.rotZ, p.flash = lerp(-5, 9, s) * math.cos(s * math.pi), (1 - s) * (k == "level_up" and .82 or .58)
        else
            local s = smooth((age - 220) / (d - 220))
            p.scaleX, p.scaleY, p.dy = lerp(peak, 1, s), lerp(peak, 1, s), lerp(10, 0, s)
            p.rotZ = 5 * (1 - s) * math.sin(s * math.pi * 2)
        end
        p.glowColor, p.glowAlpha = "#FFD24C", math.sin(clamp(u * 1.15, 0, 1) * math.pi) * (k == "level_up" and .95 or .75)
        p.ringScale, p.ringAlpha = lerp(.72, k == "level_up" and 1.78 or 1.48, ease_out(u)), (1 - u) * (k == "level_up" and .92 or .72)
        set_popup(p, tr.popupText or (k == "level_up" and "升级!" or "合并!"), "#984A03", u)
    elseif k == "freeze" or k == "unfreeze" then
        local dir = k == "freeze" and 1 or -1
        if age < 110 then
            local s = ease_out(age / 110)
            p.scaleX, p.scaleY, p.rotZ = lerp(1, 1 + .09 * dir, s), lerp(1, 1 + .09 * dir, s), 5 * dir * s
            p.flash = (1 - s) * (k == "freeze" and .55 or .30)
        else
            local s = smooth((age - 110) / (d - 110))
            p.scaleX, p.scaleY, p.rotZ = lerp(1 + .09 * dir, 1, s), lerp(1 + .09 * dir, 1, s), lerp(5 * dir, 0, s)
        end
        -- Ice settles onto the shelf. Releasing an offer gives it a short lift.
        p.dy = (k == "freeze" and -3 or 7) * math.sin(u * math.pi)
        p.flashColor = k == "freeze" and "#ACEBFF" or "#E9FAFF"
        p.glowColor, p.glowAlpha = k == "freeze" and "#7AD8FF" or "#4186AE", (1 - u) * (k == "freeze" and .85 or .55)
        set_popup(p, tr.popupText or (k == "freeze" and "冻结" or "解冻"), k == "freeze" and "#215B9A" or "#52637A", u)
    elseif k == "sell" then
        local eu = ease_out(u)
        p.dy, p.scaleX, p.scaleY, p.rotZ, p.alpha = lerp(0, 26, eu), lerp(1, .62, eu), lerp(1.06, .54, eu), lerp(0, 12, eu), 1 - u
        p.glowColor, p.glowAlpha = "#FFCF5A", (1 - u) * .55
        set_popup(p, tr.popupText or "+1 金币", "#86510A", u)
    elseif k == "reroll" then
        if age < 110 then
            local s = ease_out(age / 110)
            p.scaleX, p.scaleY, p.dy, p.rotZ, p.flash = lerp(.80, 1.06, s), lerp(.80, 1.06, s), lerp(-12, 6, s), lerp(-6, 2, s), (1 - s) * .38
        else
            local s = smooth((age - 110) / (d - 110))
            p.scaleX, p.scaleY, p.dy, p.rotZ = lerp(1.06, 1, s), lerp(1.06, 1, s), lerp(6, 0, s), lerp(2, 0, s)
        end
        p.glowColor, p.glowAlpha = "#FFE5A3", (1 - u) * .45
    elseif k == "swap" then
        local s, dir = ease_out(u), tr.dir or 1
        p.dx, p.dy, p.rotZ = lerp(dir * 34, 0, s), 10 * math.sin(u * math.pi), dir * 6 * (1 - s)
        p.scaleX, p.scaleY = 1 + .05 * math.sin(u * math.pi), 1 - .04 * math.sin(u * math.pi)
    elseif k == "faint" then
        if age < 52 then
            local s = ease_out(age / 52)
            p.dy, p.scaleX, p.scaleY, p.rotZ = 4 * s, lerp(1, 1.06, s), lerp(1, .92, s), -4 * s
        else
            local s = ease_out((age - 52) / (d - 52))
            p.dy, p.scaleX, p.scaleY, p.rotZ, p.alpha = lerp(4, -14, s), lerp(1.06, .60, s), lerp(.92, .56, s), lerp(-4, -18, s), 1 - s
        end
        p.glowColor, p.glowAlpha = "#A78BFA", (1 - u) * .55
        set_popup(p, tr.popupText or "阵亡!", "#6D28D9", u)
    elseif k == "error" then
        local damp = 1 - u
        local osc = math.sin(u * math.pi * 3) * damp
        p.dx, p.rotZ, p.glowColor, p.glowAlpha = 7 * osc, 3 * osc, "#E56B6F", damp * .45
        set_popup(p, tr.popupText or "无法操作", "#B62644", u)
    end
    return p
end

local function shelf_key(ev)
    local shelf = ev.shelf or ev.kind_shelf or "pet"
    if shelf ~= "pet" and shelf ~= "food" and shelf ~= "reward" then shelf = "pet" end
    return shelf .. ":" .. tostring(ev.offer_index or 1)
end

local function gold_popup(ev, fallback)
    local gd = ev.gold_delta
    if type(gd) == "number" and gd ~= 0 then
        return gd > 0 and string.format("+%d 金币", gd) or string.format("%d 金币", gd)
    end
    return fallback
end

function M.parse_slot_key(slot_key)
    if type(slot_key) ~= "string" then return nil, nil end
    if slot_key == "global" then return "global", nil end
    local bucket, idx = string.match(slot_key, "^([^:]+):(%d+)$")
    return bucket, idx and tonumber(idx) or nil
end

local function infer_shelf(ev, shop_vm, food_tags)
    local shelf = ev.shelf or ev.kind_shelf
    if shelf == "pet" or shelf == "food" or shelf == "reward" then return shelf end
    local idx, id = ev.offer_index, ev.item_id
    if id and type(food_tags) == "table" and food_tags[id] ~= nil then return "food" end
    if type(shop_vm) == "table" and idx then
        local fo = shop_vm.foods and shop_vm.foods[idx]
        if fo and not fo.empty and (not id or fo.id == id) then return "food" end
        local rw = shop_vm.rewards and shop_vm.rewards[idx]
        if rw and not rw.empty and (not id or rw.id == id) then return "reward" end
        local po = shop_vm.pets and shop_vm.pets[idx]
        if po and not po.empty and (not id or po.id == id) then return "pet" end
    end
    return "pet"
end

local function stocked_pets(vm)
    local slots = {}
    for i, pet in ipairs(vm and vm.pets or {}) do
        if not pet.empty then slots[#slots + 1] = "pet:" .. i end
    end
    local reward = vm and vm.rewards and vm.rewards[1]
    if reward and not reward.empty then slots[#slots + 1] = "reward:1" end
    return slots
end

local function resolve_feed(out, vm)
    if out.item_id == "canned_food" then
        out.shelf_targets = stocked_pets(vm)
    elseif not out.team_targets and not out.target_slot and not out.slot and type(vm) == "table" then
        if vm.team_slots then
            out.team_targets = {}
            for slot, unit in ipairs(vm.team_slots) do
                if not unit.empty then out.team_targets[#out.team_targets + 1] = slot end
            end
        else
            out.team_count = vm.team_size
        end
    end
end

function M.resolve_event(ev, shop_vm, food_offset, food_tags)
    if type(ev) ~= "table" or not ev.kind then return nil end
    local out = {}
    for k, v in pairs(ev) do out[k] = v end
    local k = out.kind
    local foff = tonumber(food_offset) or 0
    if k == "reroll" then
        if type(shop_vm) == "table" and out.frozen_pets == nil and out.frozen_foods == nil then
            local fp, ff = {}, {}
            for i = 1, 5 do
                local o = shop_vm.pets and shop_vm.pets[i]
                if not o or o.empty or o.frozen == true then fp[i] = true end
            end
            for i = 1, 2 do
                local o = shop_vm.foods and shop_vm.foods[foff + i]
                if not o or o.empty or o.frozen == true then ff[i] = true end
            end
            out.pet_slots, out.food_slots = 5, 2
            out.frozen_pets, out.frozen_foods = fp, ff
        end
    elseif k == "freeze" or k == "unfreeze" then
        local shelf = infer_shelf(out, shop_vm, food_tags)
        out.shelf = shelf
        if shelf == "food" and out.offer_index then
            local vis = out.offer_index - foff
            if vis < 1 or vis > 2 then out.skip_visual = true else out.offer_index = vis end
        elseif shelf == "reward" then
            out.offer_index = 1
        end
    elseif k == "feed" then
        if not out.popupText and not out.popup_text and out.item_id and type(food_tags) == "table" then
            out.popupText = food_tags[out.item_id]
        end
        resolve_feed(out, shop_vm)
    elseif k == "reward" then
        out.offer_index = 1
    elseif k == "error" and not out.target_slot and not out.slot and out.offer_index then
        local shelf = infer_shelf(out, shop_vm, food_tags)
        out.shelf = shelf
        if shelf == "food" then
            local vis = out.offer_index - foff
            if vis >= 1 and vis <= 2 then out.offer_index = vis else out.offer_index = nil end
        elseif shelf == "reward" then
            out.offer_index = 1
        end
    end
    return out
end

function M.sound_for_event(ev)
    if not ev then return nil end
    local key = ev.soundKey or SOUND_FOR_KIND[ev.kind]
    if not key then return nil end
    local cue = audio_catalog.get(key)
    return {
        soundKey = key,
        staticId = ev.staticId or (cue and cue.staticId or nil),
        priority = cue and cue.priority or audio_catalog.priority(key),
    }
end

function M.pick_sounds(evs)
    if type(evs) ~= "table" then return {} end
    local list = evs.kind and {evs} or evs
    local by_key, ordered = {}, {}
    for i = 1, #list do
        local snd = M.sound_for_event(list[i])
        if snd and snd.soundKey then
            local existing = by_key[snd.soundKey]
            if not existing then
                local item = {
                    soundKey = snd.soundKey,
                    staticId = snd.staticId,
                    priority = snd.priority or 0,
                    _order = #ordered + 1,
                }
                by_key[snd.soundKey] = item
                ordered[#ordered + 1] = item
            elseif (snd.priority or 0) > existing.priority then
                existing.priority = snd.priority or 0
                existing.staticId = snd.staticId or existing.staticId
            end
        end
    end
    table.sort(ordered, function(a, b)
        if a.priority ~= b.priority then return a.priority > b.priority end
        return a._order < b._order
    end)
    for i = 1, #ordered do ordered[i]._order = nil end
    return ordered
end

function M.pick_sound(evs)
    if type(evs) ~= "table" then return nil end
    local list, best, prio = evs.kind and {evs} or evs, nil, -1
    for i = 1, #list do
        local snd = M.sound_for_event(list[i])
        if snd and (snd.priority or 0) >= prio then best, prio = snd, snd.priority or 0 end
    end
    return best
end

function M.new(opts)
    opts = opts or {}
    local state = {
        clock = 0, tracks = {}, last_sound = nil, stagger_ms = opts.stagger_ms or 35,
        seen_seq = {}, ghosts = {},
    }
    local api = {}

    local function add_track(slot_key, kind, delay_ms, extra)
        local keep = {}
        for i = 1, #state.tracks do
            if state.tracks[i].slot ~= slot_key then keep[#keep + 1] = state.tracks[i] end
        end
        local tr = {slot = slot_key, kind = kind, startMs = state.clock + (delay_ms or 0),
            durMs = DURATIONS[kind] or 260, popupText = extra and extra.popupText or nil, dir = extra and extra.dir or nil}
        keep[#keep + 1] = tr
        state.tracks = keep
        if kind ~= "sell" and kind ~= "faint" then state.ghosts[slot_key] = nil end
        return tr
    end

    local function push_feed(ev)
        local txt = ev.popupText or ev.popup_text or "+增益"
        if ev.shelf_targets then
            for i, key in ipairs(ev.shelf_targets) do add_track(key, "feed", (i - 1) * 30, {popupText = txt}) end
        elseif ev.team_targets then
            for i, slot in ipairs(ev.team_targets) do add_track("team:" .. slot, "feed", (i - 1) * 30, {popupText = txt}) end
        elseif ev.target_slot or ev.slot then
            add_track("team:" .. tostring(ev.target_slot or ev.slot), "feed", 0, {popupText = txt})
        else
            for i = 1, (ev.team_count or 5) do add_track("team:" .. i, "feed", (i - 1) * 30, {popupText = txt}) end
        end
    end

    local function push_one(ev)
        if type(ev) ~= "table" or not ev.kind then return end
        local k, snd = ev.kind, M.sound_for_event(ev)
        if snd then state.last_sound = snd end
        if ev.skip_visual then return end
        if k == "buy" then
            add_track("team:" .. tostring(ev.target_slot or ev.slot or 1), k, 0, {popupText = gold_popup(ev, "购入")})
        elseif k == "sell" then
            local sk = "team:" .. tostring(ev.slot or ev.target_slot or 1)
            add_track(sk, k, 0, {popupText = gold_popup(ev, "+1 金币")})
            if ev.item_id and ev.item_id ~= "" then state.ghosts[sk] = {item_id = ev.item_id, kind = k} end
        elseif k == "feed" then
            push_feed(ev)
        elseif k == "merge" or k == "level_up" then
            local slot = ev.target_slot or ev.slot or 1
            add_track("team:" .. tostring(slot), k, 0, {popupText = ev.popupText or (k == "level_up" and "升级!" or "合并!")})
        elseif k == "freeze" or k == "unfreeze" then
            add_track(shelf_key(ev), k, 0, {popupText = k == "freeze" and "冻结" or "解冻"})
        elseif k == "reroll" then
            local fp, ff, step = ev.frozen_pets or {}, ev.frozen_foods or {}, 0
            for i = 1, (ev.pet_slots or 5) do
                if not fp[i] then add_track("pet:" .. i, k, step * state.stagger_ms); step = step + 1 end
            end
            for i = 1, (ev.food_slots or 2) do
                if not ff[i] then add_track("food:" .. i, k, step * state.stagger_ms); step = step + 1 end
            end
        elseif k == "swap" then
            local a, b = ev.slot or 1, ev.target_slot or 2
            local dir = b >= a and 1 or -1
            add_track("team:" .. tostring(a), k, 0, {dir = dir}); add_track("team:" .. tostring(b), k, 0, {dir = -dir})
        elseif k == "reward" then
            add_track("reward:" .. tostring(ev.offer_index or 1), k, 0, {popupText = "奖励!"})
        elseif k == "faint" then
            local sk = "team:" .. tostring(ev.slot or ev.target_slot or 1)
            add_track(sk, k, 0, {popupText = "阵亡!"})
            if ev.item_id and ev.item_id ~= "" then state.ghosts[sk] = {item_id = ev.item_id, kind = k} end
        elseif k == "error" then
            local sk = (ev.target_slot or ev.slot) and ("team:" .. tostring(ev.target_slot or ev.slot))
                or ev.offer_index and shelf_key(ev) or "global"
            add_track(sk, k, 0, {popupText = ev.popupText or ev.text or "无法操作"})
        end
    end

    local function prune(clear_food)
        -- add_track replaces the previous track at the same physical slot.
        -- Compact in place so each expired track also retires its own ghost.
        local tracks, kept = state.tracks, 0
        for i = 1, #tracks do
            local tr = tracks[i]
            if state.clock < tr.startMs + tr.durMs
                and not (clear_food and (tr.slot == "food:1" or tr.slot == "food:2")) then
                kept = kept + 1
                if kept ~= i then tracks[kept] = tr end
            else
                state.ghosts[tr.slot] = nil
            end
        end
        for i = #tracks, kept + 1, -1 do tracks[i] = nil end
    end

    function api.clear_food_tracks() prune(true) end

    function api.push(a, b)
        local evs = b ~= nil and b or a
        if type(evs) ~= "table" then return end
        if evs.kind then push_one(evs) else for i = 1, #evs do push_one(evs[i]) end end
    end
    function api.push_deduped(evs, shop_vm, food_offset, food_tags)
        if type(evs) ~= "table" then return nil, 0 end
        local list = evs.kind and {evs} or evs
        local best_snd, best_prio, count = nil, -1, 0
        for i = 1, #list do
            local raw = list[i]
            if type(raw) == "table" and raw.kind then
                local seq = raw.seq
                if seq == nil or not state.seen_seq[seq] then
                    if seq ~= nil then state.seen_seq[seq] = true end
                    local resolved = M.resolve_event(raw, shop_vm, food_offset, food_tags)
                    push_one(resolved)
                    count = count + 1
                    local snd = M.sound_for_event(resolved)
                    if snd and (snd.priority or 0) >= best_prio then
                        best_snd, best_prio = snd, snd.priority or 0
                    end
                end
            end
        end
        return best_snd, count
    end
    function api.ingest(a, b)
        local ctrl = b ~= nil and b or a
        if ctrl and type(ctrl.drain_feedback) == "function" then api.push(ctrl.drain_feedback(ctrl)) end
    end
    function api.advance(dt)
        state.clock = state.clock + math.max(0, tonumber(dt) or 0) * 1000
        prune()
    end
    function api.update(a, b)
        api.advance(b ~= nil and b or a)
        return api.sample()
    end
    function api.sample_slot(a, b, c)
        local bucket, idx = c ~= nil and b or a, c ~= nil and c or b
        local key, best = idx ~= nil and (tostring(bucket) .. ":" .. tostring(idx)) or tostring(bucket), nil
        for i = 1, #state.tracks do
            local tr = state.tracks[i]
            if tr.slot == key and state.clock >= tr.startMs and state.clock < tr.startMs + tr.durMs then best = tr end
        end
        return best and sample_track(best, state.clock - best.startMs) or empty_pose()
    end
    function api.sample()
        local slots = {}
        for i = 1, #state.tracks do
            local tr = state.tracks[i]
            if state.clock >= tr.startMs and state.clock < tr.startMs + tr.durMs then
                slots[tr.slot] = sample_track(tr, state.clock - tr.startMs)
            end
        end
        return {timeMs = state.clock, active = #state.tracks > 0, slots = slots, lastSound = state.last_sound}
    end
    function api.ghost_for(slot_key) return state.ghosts[slot_key] end
    function api.is_active() return #state.tracks > 0 end
    function api.clock_ms() return state.clock end
    function api.reset() state.clock, state.tracks, state.last_sound, state.seen_seq, state.ghosts = 0, {}, nil, {}, {} end
    return api
end

return M
