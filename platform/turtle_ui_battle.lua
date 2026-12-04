-- Battle view renderer, dual-biome split stage, faint ghost dissolve, splash arcs,
-- and borderless floating popup driver (Direction B).
local common = require("turtle_ui_common")

local M = {}

local T = common.THEME
local C_SHADOW_MEADOW = common.hex(T.pad_shadow, 110)
local C_SHADOW_MESA = common.hex(T.pad_mesa_shadow or "#7A4A33", 125)
local C_LV_BG = common.hex(T.lv_dark_bg or "#1A1410", 200)
local C_LV_GOLD = common.hex(T.lv_gold or "#FFD966")
local C_HUD_DARK = common.hex(T.float_dark or "#1A1410", 190)
local C_EVENT_DARK = common.hex(T.float_dark or "#1A1410", 192)
local C_COACH_BG = common.hex("#FFF3CC", 244)
local C_CREAM = common.hex(T.cream)
local C_CREAM_MUTED = common.hex("#CFC3B2")
local C_INK = common.hex(T.ink)
local C_WHITE = common.hex("#FFFFFF")

local POP_HEX = {
    loss = "#FF4D5E",
    gain = "#5CE676",
    shield = "#5AC8FF",
    debuff = "#D98CFF",
    state = "#FFE084",
}

local function map_x(jx)
    if not jx then return 0 end
    local ax = math.abs(jx)
    local sgn = jx >= 0 and 1 or -1
    if ax < 50 then return jx * 1.6 end
    return sgn * (80 + (ax - 50) * 1.18)
end

local function show_stats(slot, on)
    common.set_img_vis(common.opt_child(slot, "AtkFace"), on)
    common.set_img_vis(common.opt_child(slot, "AtkVal"), on)
    common.set_img_vis(common.opt_child(slot, "HpRim"), on)
    common.set_img_vis(common.opt_child(slot, "HpFace"), on)
    common.set_img_vis(common.opt_child(slot, "HpVal"), on)
end

local function sync_battle_badges(card)
    card:GetChild("AtkFace"):SetAnchoredPosition(-32, -48)
    card:GetChild("AtkFace"):SetSizeDelta(36, 36)
    card:GetChild("AtkVal"):SetAnchoredPosition(-32, -47)
    local hp_rim = common.opt_child(card, "HpRim")
    if hp_rim then
        hp_rim:SetAnchoredPosition(32, -48)
        hp_rim:SetSizeDelta(38, 36)
    end
    card:GetChild("HpFace"):SetAnchoredPosition(32, -48)
    card:GetChild("HpFace"):SetSizeDelta(36, 34)
    card:GetChild("HpVal"):SetAnchoredPosition(32, -47)
end

local RAD2DEG = 180 / math.pi

-- Wave 1 lightweight feedback: suppress noisy banners for plain melee attacks / plain damage / silent faints.
-- Let lunge motion, starburst, hit-flash, and borderless damage popups carry ordinary combat.
local function format_event_banner(bvm, pet_index)
    local f = bvm.frame
    local ev = (f and f.displayEvent) or (f and f.event)
    local meta = (f and f.displayMeta) or (f and f.eventMeta)
    if not ev then return nil end
    local function uname(id)
        if not id then return "小动物" end
        local entry = pet_index and pet_index.by_id and pet_index.by_id[id]
        return entry and entry.name or tostring(id)
    end
    local t = ev.type
    if t == "start" or t == "attack" then
        return nil
    elseif t == "damage" then
        local blk, dmg = ev.blocked or ev.absorbed or 0, ev.amount or ev.health_loss or 0
        if blk > 0 and dmg <= 0 then return string.format("护盾完全抵挡 %d 点伤害", blk) end
        if blk > 0 then return string.format("护盾抵挡 %d，受到 %d 点伤害", blk, dmg) end
        if ev.kind == "splash" then return string.format("%s 辣椒溅射 %d 点伤害", uname(ev.source_id), dmg) end
        return nil
    elseif t == "buff" then
        local da = ev.delta_attack or ev.attack_amount or ev.attack_delta or 0
        local dh = ev.delta_health or ev.health_amount or ev.health_delta or 0
        if da < 0 or (dh < 0 and da == 0) then
            return string.format("%s 受到削弱", uname(ev.id))
        end
        return string.format("%s 获得属性强化", uname(ev.id))
    elseif t == "summon" then
        return string.format("召唤 %s 入场", uname(ev.id))
    elseif t == "faint" then
        if meta and meta.hasEffect then
            return string.format("%s 退场触发亡语", uname(ev.id))
        end
        return nil
    elseif t == "snipe" then
        return string.format("%s 发动远程狙击", uname(ev.source_id or ev.id))
    elseif t == "skill" then
        if ev.copied then return string.format("老虎复制 %s 技能", uname(ev.id)) end
        return string.format("%s 发动技能", uname(ev.source_id or ev.id))
    elseif t == "shield" then
        return string.format("%s 护盾抵挡 %d 点伤害", uname(ev.id), ev.amount or 0)
    elseif t == "perk" then
        if ev.perk == nil and (ev.previous_perk == "melon" or ev.previous_perk == "coconut") then
            return string.format("%s 护盾破碎", uname(ev.id))
        end
        return string.format("%s 装备效果触发", uname(ev.id))
    elseif t == "knock_out" then
        if meta and meta.hasEffect then
            return string.format("%s 击倒触发效果", uname(ev.source_id or ev.id))
        end
        return nil
    elseif t == "swallow" then
        return string.format("%s 吞噬友军", uname(ev.source_id or ev.id))
    elseif t == "transform" then
        return string.format("%s 形态变化", uname(ev.id))
    elseif t == "result" then
        return "战斗结束 · " .. (bvm.outcome_label or "")
    end
    return nil
end

local function find_primary_lunge_trail(frame)
    local poses = frame and frame.poses
    if not poses then return nil end
    local best_prio, best_uid, best_trail = -1, nil, nil
    for uid, pose in pairs(poses) do
        if pose and pose.trail then
            local pr = pose.trail.priority or 0
            local suid = tostring(uid)
            if pr > best_prio or (pr == best_prio and (best_uid == nil or suid < best_uid)) then
                best_prio, best_uid, best_trail = pr, suid, pose.trail
            end
        end
    end
    return best_trail
end

local function set_rot_z(node, deg)
    if node and type(node.SetLocalRotation) == "function" then
        pcall(node.SetLocalRotation, node, 0, 0, deg or 0)
    end
end

local function render_vfx(battle_front, frame, reduce_flash)
    -- 1. Semantic radial glows (buff/debuff/shield/summon/transform/live causal skill — never empty-stage ghost gold)
    local glows = frame and frame.glows or {}
    for i = 1, 2 do
        local node, g = battle_front:GetChild("SkillGlow" .. i), glows[i]
        if g and (g.alpha or 0) > 0.02 then
            common.set_img_vis(node, true)
            node:SetAnchoredPosition(map_x(g.x), common.COORDS.battle_y + 12)
            local sc = g.scale or 1
            node:SetSizeDelta(110 * sc, 110 * sc)
            local ga = math.max(0, math.min(1, g.alpha or 0.55))
            if reduce_flash then ga = math.min(ga, 0.42) end
            node.imageColor = common.hex(g.color or "#5CE676", math.floor(ga * 255))
        else
            common.set_img_vis(node, false)
        end
    end

    -- 2. Differentiated comic clash starburst (priority selector across melee/snipe/splash/AoE + continuous spin)
    local imp = nil
    local impacts = frame and frame.impacts
    if impacts and #impacts > 0 then
        local best_score = -1
        for i = 1, #impacts do
            local cand = impacts[i]
            local l1c = cand.layers and cand.layers[1]
            local sc = (cand.heavy and 400 or 0) + (cand.lethal and 120 or 0) + ((cand.weight or 1) * 50)
                + (cand.hitstop and 30 or 0) + math.floor((l1c and l1c.alpha or 0) * 20)
            if sc > best_score then best_score, imp = sc, cand end
        end
    end
    local imp_out, imp_in = battle_front:GetChild("ImpactOuter"), battle_front:GetChild("ImpactInner")
    if imp then
        local ix, iy = map_x(imp.x), common.COORDS.battle_y + 18
        local l1 = imp.layers and imp.layers[1]
        local heavy = imp.heavy == true or (imp.weight or 1) >= 3
        local med = (not heavy) and ((imp.weight or 1) == 2 or imp.lethal == true)
        local w1 = (l1 and (l1.w * 2.12) or 96) * (heavy and 1.12 or (med and 1.05 or 1.0))
        local raw_a = math.max(0.20, math.min(1, l1 and l1.alpha or 0.85))
        if reduce_flash and not imp.reducedFlash then raw_a = math.min(raw_a * 0.42, 0.38) end
        local a1 = math.floor(raw_a * 255)
        local out_hex = (l1 and l1.color) or (heavy and "#FF4530" or (med and "#FF9A36" or "#FFD76B"))
        local in_hex = (reduce_flash or imp.reducedFlash) and "#FFE7B3" or "#FFFDF5"
        local prog = imp.progress or (imp.hitstop and 0.25 or 0.75)
        local spin = heavy and (28 - prog * 54) or (med and (18 - prog * 36) or (12 - prog * 24))
        common.set_img_vis(imp_out, true); common.set_img_vis(imp_in, true)
        imp_out:SetAnchoredPosition(ix, iy); imp_out:SetSizeDelta(w1, w1); imp_out.imageColor = common.hex(out_hex, a1)
        imp_in:SetAnchoredPosition(ix, iy); imp_in:SetSizeDelta(w1 * 0.62, w1 * 0.62); imp_in.imageColor = common.hex(in_hex, a1)
        set_rot_z(imp_out, spin)
        set_rot_z(imp_in, -spin * 1.15)
    else
        common.set_img_vis(imp_out, false); common.set_img_vis(imp_in, false)
        set_rot_z(imp_out, 0); set_rot_z(imp_in, 0)
    end

    -- 3. Ranged projectile (with directional rotZ) OR splash/buff/debuff directional arc OR sleek lunge motion streak
    local proj = frame and frame.projectiles and frame.projectiles[1]
    local arc = (not proj) and frame and frame.arcs and frame.arcs[1] or nil
    local lunge_t = (not proj) and (not arc) and find_primary_lunge_trail(frame) or nil
    local p_core, p_trail = battle_front:GetChild("ProjCore"), battle_front:GetChild("ProjTrail")
    if proj then
        common.set_img_vis(p_core, true)
        p_core:SetAnchoredPosition(map_x(proj.x), common.COORDS.battle_y + (proj.y or 44) - 24)
        p_core:SetSizeDelta(20, 20)
        p_core.imageColor = common.hex(proj.color or "#FF8C3B", 255)
        set_rot_z(p_core, proj.rotZ or 0)
        if proj.trail then
            common.set_img_vis(p_trail, true)
            p_trail:SetAnchoredPosition(map_x(proj.trail.x), common.COORDS.battle_y + (proj.trail.y or 44) - 24)
            p_trail:SetSizeDelta(36, 11)
            p_trail.imageColor = common.hex("#FFD65E", 215)
            set_rot_z(p_trail, proj.trail.rotZ or proj.rotZ or 0)
        else
            common.set_img_vis(p_trail, false)
            set_rot_z(p_trail, 0)
        end
    elseif arc and (arc.alpha or 1) > 0.05 then
        local u = math.max(0, math.min(1, arc.progress or 0))
        local u2 = math.max(0, u - 0.18)
        local fx, tx, ay0 = arc.fromX or 0, arc.toX or 0, arc.y or 44
        local peak = arc.kind == "buff" and 42 or (arc.kind == "debuff" and 36 or 56)
        local ax, ay = fx + (tx - fx) * u, ay0 + peak * u * (1 - u)
        local bx, by = fx + (tx - fx) * u2, ay0 + peak * u2 * (1 - u2)
        local arc_rot = math.atan(peak * (1 - 2 * u), (tx - fx)) * RAD2DEG
        local a = math.floor(math.max(0, math.min(1, arc.alpha or 1)) * 255)
        common.set_img_vis(p_core, true); common.set_img_vis(p_trail, true)
        p_core:SetAnchoredPosition(map_x(ax), common.COORDS.battle_y + ay - 24)
        p_core:SetSizeDelta(arc.kind == "splash" and 22 or 18, arc.kind == "splash" and 22 or 18)
        p_core.imageColor = common.hex(arc.core or "#FFD166", a)
        set_rot_z(p_core, arc_rot)
        p_trail:SetAnchoredPosition(map_x(bx), common.COORDS.battle_y + by - 24)
        p_trail:SetSizeDelta(38, 12); p_trail.imageColor = common.hex(arc.color or "#FF5A36", math.floor(a * 0.85))
        set_rot_z(p_trail, arc_rot)
    elseif lunge_t and (lunge_t.alpha or 0) > 0.05 then
        common.set_img_vis(p_core, false)
        common.set_img_vis(p_trail, true)
        p_trail:SetAnchoredPosition(map_x(lunge_t.x), common.COORDS.battle_y + (lunge_t.y or 44) - 34)
        p_trail:SetSizeDelta((lunge_t.w or 48) * 1.18, (lunge_t.h or 8) * 1.15)
        local ta = math.max(0, math.min(1, lunge_t.alpha or 0.48))
        if reduce_flash then ta = ta * 0.60 end
        p_trail.imageColor = common.hex(lunge_t.color or "#FFE07D", math.floor(ta * 255))
        set_rot_z(p_trail, 0)
    else
        common.set_img_vis(p_core, false); common.set_img_vis(p_trail, false)
        set_rot_z(p_core, 0); set_rot_z(p_trail, 0)
    end

    -- 4. Symmetric 2-puff summon dust & icy shield-shatter shards
    local dusts = frame and frame.dusts or {}
    for i = 1, 2 do
        local node, d = battle_front:GetChild("Dust" .. i), dusts[i]
        if d then
            common.set_img_vis(node, true)
            node:SetAnchoredPosition(map_x(d.x), common.COORDS.battle_y - 26 + ((d.y or 40) - 40))
            node:SetSizeDelta((d.w or 14) * 1.7, (d.h or 10) * 1.7)
            node.imageColor = common.hex(d.color or "#F5D8A3", math.floor(math.max(0, math.min(1, d.alpha or 0.8)) * 255))
        else
            common.set_img_vis(node, false)
        end
    end

    -- 5. Borderless bold-outline floating popups with floatY / scale / alpha (P1-2)
    local pops = frame and frame.popups or {}
    for i = 1, 4 do
        local node, p = battle_front:GetChild("Pop" .. i), pops[i]
        if p and p.text and p.text ~= "" and (p.alpha or 1) > 0.04 then
            common.set_img_vis(node, true)
            node:SetAnchoredPosition(map_x(p.x), common.COORDS.battle_y + (p.y or 96) + (p.floatY or 0) + 22)
            local sc = p.scale or 1
            pcall(node.SetLocalScale, node, sc, sc, 1)
            node.text = common.normalize_stat_text(p.text)
            local a = math.floor(math.max(0, math.min(1, p.alpha or 1)) * 255)
            local col = common.hex(POP_HEX[p.label] or POP_HEX.state, a)
            pcall(function() node.fontColor = col end)
        else
            common.set_img_vis(node, false)
        end
    end
end

local function render_life_count(stage, name, index, count, filled, x, width)
    local node = stage:GetChild(name)
    if count > 0 then
        node:SetAnchoredPosition(x + 12 + width / 2, -322); node:SetSizeDelta(width, 36)
        pcall(function() node.fontColor = filled and C_CREAM or C_CREAM_MUTED end)
        node.text = "x" .. tostring(count)
        common.set_life_heart(stage, index, filled, x, -322, 20)
    else
        common.set_life_heart(stage, index, nil)
    end
    common.set_img_vis(node, count > 0)
end

local function render_battle_huds(stage, battle_front, vm, bvm)
    local hsnap = bvm.hud_snapshot
    local phase_data = hsnap and (hsnap[bvm.hud_phase or "pre"] or hsnap.pre or hsnap.post) or nil
    local p = phase_data and phase_data.player or nil
    local e = phase_data and phase_data.enemy or nil
    local fallback_hud = vm.hud or {}

    local mode = (hsnap and hsnap.mode) or fallback_hud.mode or "arena"
    local p_round = (p and p.round) or (hsnap and hsnap.round) or bvm.round or 1
    local p_lives = p and p.lives
    if not p then p_lives = fallback_hud.lives or 0 end
    local p_max_lives = (p and p.max_lives) or fallback_hud.max_lives or 5
    local p_wins_unk = (p and p.wins_unknown == true) or (p == nil and fallback_hud.wins_unknown == true)
    local p_wins = (p and p.wins) or fallback_hud.wins or 0
    local p_max_wins = (p and p.max_wins) or fallback_hud.max_wins or 10
    local p_name = vm.team_name or (p and p.name) or "我方阵容"

    -- Reuse idle TopHud/GoldBg (behind BattleFront) as bottom-left translucent dark Player Battle HUD pill.
    local top_hud = common.opt_child(stage, "TopHud")
    if top_hud then
        local p_bg = common.opt_child(top_hud, "GoldBg")
        if p_bg then
            p_bg:SetAnchoredPosition(-372, -644); p_bg:SetSizeDelta(496, 46)
            p_bg.imageColor = C_HUD_DARK; common.set_img_vis(p_bg, true)
        end
        local r_ico = common.opt_child(top_hud, "RoundIcon")
        local r_val = common.opt_child(top_hud, "RoundVal")
        if r_ico then r_ico:SetAnchoredPosition(-596, -644); common.set_img_vis(r_ico, true) end
        if r_val then
            r_val:SetAnchoredPosition(-558, -644); r_val:SetSizeDelta(42, 34)
            r_val.text = tostring(p_round)
            pcall(function() r_val.fontColor = C_CREAM end)
            common.set_img_vis(r_val, true)
        end
        local w_ico = common.opt_child(top_hud, "WinsIcon")
        local w_val = common.opt_child(top_hud, "WinsVal")
        if not p_wins_unk then
            if w_ico then w_ico:SetAnchoredPosition(-524, -644); common.set_img_vis(w_ico, true) end
            if w_val then
                w_val:SetAnchoredPosition(-482, -644); w_val:SetSizeDelta(64, 34)
                w_val.text = mode == "arena" and string.format("%d/%d", p_wins, p_max_wins) or tostring(p_wins)
                pcall(function() w_val.fontColor = C_CREAM end)
                common.set_img_vis(w_val, true)
            end
        else
            common.set_img_vis(w_ico, false); common.set_img_vis(w_val, false)
        end
    end

    local capacity = math.max(p_max_lives, p_lives or 0)
    local grouped = p_lives ~= nil and capacity > common.LIFE_HEART_SLOTS
    local heart_x = p_wins_unk and -512 or -434
    if grouped then
        render_life_count(stage, "WinVal", 1, p_lives, true, heart_x, 42)
        render_life_count(stage, "Summary", 2, capacity - p_lives, false, heart_x + 66, 42)
        for i = 3, common.LIFE_HEART_SLOTS do common.set_life_heart(stage, i, nil) end
    else
        common.set_img_vis(stage:GetChild("WinVal"), false)
        common.set_img_vis(stage:GetChild("Summary"), false)
        for i = 1, common.LIFE_HEART_SLOTS do
            local filled
            if p_lives ~= nil and i <= capacity then filled = i <= p_lives end
            common.set_life_heart(stage, i, filled, heart_x + (i - 1) * 23, -322, 20)
        end
    end

    local p_tag = battle_front:GetChild("PlayerTag")
    p_tag:SetAnchoredPosition(-218, -322); p_tag:SetSizeDelta(176, 36)
    pcall(function() p_tag.fontColor = C_CREAM end)
    p_tag.text = p_name

    -- Bottom-right Enemy Battle HUD: strictly real fields per mode (zero fabricated stats in arena / friend_duel).
    local show_e_lives = e ~= nil and not e.lives_unknown and e.lives ~= nil
    local show_e_wins = e ~= nil and not e.wins_unknown and e.wins ~= nil
    local e_round = (e and e.round) or (hsnap and hsnap.round) or bvm.round or 1
    local e_name = (e and e.name) or bvm.opponent_label or "镜像战队"
    local e_bg_w = show_e_wins and 496 or (show_e_lives and 420 or 336)
    local e_bg_x = 620 - e_bg_w / 2
    if top_hud then
        local e_bg = common.opt_child(top_hud, "LivesBg")
        if e_bg then
            e_bg:SetAnchoredPosition(e_bg_x, -644); e_bg:SetSizeDelta(e_bg_w, 46)
            e_bg.imageColor = C_HUD_DARK; common.set_img_vis(e_bg, true)
        end
    end

    local e_tag = battle_front:GetChild("EnemyTag")
    local e_tag_w = 188
    e_tag:SetAnchoredPosition(e_bg_x - e_bg_w / 2 + 12 + e_tag_w / 2, -322)
    e_tag:SetSizeDelta(e_tag_w, 36)
    pcall(function() e_tag.fontColor = C_CREAM end)
    e_tag.text = e_name

    local eh_ico, eh_val = common.opt_child(battle_front, "EnemyHeartIcon"), common.opt_child(battle_front, "EnemyHeartVal")
    local ew_ico = common.opt_child(battle_front, "EnemyWinIcon")
    local er_ico = common.opt_child(battle_front, "EnemyRoundIcon")

    if eh_ico then
        common.set_img_vis(eh_ico, show_e_lives)
        if show_e_lives then
            eh_ico:SetAnchoredPosition(show_e_wins and 362 or 434, -322)
            common.apply_heart_sprite(eh_ico, true)
        end
    end
    if ew_ico then
        common.set_img_vis(ew_ico, show_e_wins)
        if show_e_wins then ew_ico:SetAnchoredPosition(432, -322) end
    end
    if er_ico then
        common.set_img_vis(er_ico, true)
        er_ico:SetAnchoredPosition((show_e_lives and show_e_wins) and 500 or (show_e_lives and 510 or 538), -322)
    end
    if eh_val then
        common.set_img_vis(eh_val, true)
        if show_e_lives and show_e_wins then
            eh_val:SetAnchoredPosition(496, -322)
            if eh_val.SetSizeDelta then eh_val:SetSizeDelta(236, 34) end
            local lv_s, wn_s = tostring(e.lives), tostring(e.wins)
            local gap1 = #lv_s >= 2 and "             " or "               "
            local gap2 = #wn_s >= 2 and "              " or "                "
            eh_val.text = lv_s .. gap1 .. wn_s .. gap2 .. tostring(e_round)
        elseif show_e_lives then
            eh_val:SetAnchoredPosition(532, -322)
            if eh_val.SetSizeDelta then eh_val:SetSizeDelta(164, 34) end
            local lv_s = tostring(e.lives)
            local gap = #lv_s >= 2 and "                " or "                  "
            eh_val.text = lv_s .. gap .. tostring(e_round)
        else
            eh_val:SetAnchoredPosition(584, -322)
            if eh_val.SetSizeDelta then eh_val:SetSizeDelta(60, 34) end
            eh_val.text = tostring(e_round)
        end
    end
end

local function apply_perk_icon(node, perk_id, x, y, shield_scale)
    if not node then return end
    local icon_id = perk_id and common.PERK_ICON_ID and common.PERK_ICON_ID[perk_id] or nil
    if icon_id then
        node:SetImage(Enum.ImageSource.StaticReference, icon_id)
        node:SetAnchoredPosition(x, y)
        node:SetSizeDelta(28, 28)
        node.imageColor = C_WHITE
        common.set_img_vis(node, true)
        local ps = shield_scale or 1
        pcall(node.SetLocalScale, node, ps, ps, 1)
    else
        common.set_img_vis(node, false)
        pcall(node.SetLocalScale, node, 1, 1, 1)
    end
end

-- Wave 2 + Wave 1 R3: 3 rotating battle right-half biomes (0 per-frame writes; cached by stage + biome_idx).
local BATTLE_BIOMES = {
    { -- Round 1, 4, 7...: Dusk Terracotta Canyon
        sky = common.hex("#C4806B"),
        sky_grad = common.hex("#FFE2C2", 115),
        peak_l = common.hex("#A6624D", 214),
        peak_r = common.hex("#965440", 204),
        hill = common.hex("#B67D66"),
        ground = common.hex("#D09976"),
        prop_id = common.ICON_ID.boulder,
        prop_col = common.hex("#8E5A44", 240),
        shadow = C_SHADOW_MESA,
    },
    { -- Round 2, 5, 8...: Twilight Pine Valley
        sky = common.hex("#6D93B0"),
        sky_grad = common.hex("#C8E4F8", 115),
        peak_l = common.hex("#53768C", 214),
        peak_r = common.hex("#47687D", 204),
        hill = common.hex("#5B8770"),
        ground = common.hex("#7AA384"),
        prop_id = common.ICON_ID.pine_tree,
        prop_col = common.hex("#3B6B54", 240),
        shadow = common.hex("#3D5E4A", 125),
    },
    { -- Round 3, 6, 9...: Amethyst Storybook Cavern
        sky = common.hex("#7A6B99"),
        sky_grad = common.hex("#CFC2EB", 115),
        peak_l = common.hex("#635482", 214),
        peak_r = common.hex("#574875", 204),
        hill = common.hex("#86759E"),
        ground = common.hex("#9B8CB3"),
        prop_id = common.ICON_ID.boulder,
        prop_col = common.hex("#655682", 240),
        shadow = common.hex("#4E3E68", 125),
    },
}

local overscan_stages = setmetatable({}, {__mode = "k"})
local last_biome_by_stage = setmetatable({}, {__mode = "k"})

local function ensure_shake_overscan(stage)
    if overscan_stages[stage] then return end
    overscan_stages[stage] = true
    local bg = common.opt_child(stage, "SceneBg")
    if not bg then return end
    -- Extend outer viewport edges by +36px so screen shake up to ±16px never exposes sky/border gaps,
    -- while preserving the exact x=0 center seam and y=144 horizon line (+0 extra controls).
    local mb = common.opt_child(bg, "MeadowBase")
    if mb then mb:SetAnchoredPosition(0, -126); mb:SetSizeDelta(1352, 540) end
    local rbg = common.opt_child(bg, "BattleRightBg")
    if rbg then
        local msky = common.opt_child(rbg, "MesaSkyTop")
        if msky then msky:SetAnchoredPosition(18, 228); msky:SetSizeDelta(676, 336) end
        local bgrad = common.opt_child(rbg, "BiomeSkyGrad")
        if bgrad then bgrad:SetAnchoredPosition(18, 228); bgrad:SetSizeDelta(676, 336) end
        local mgnd = common.opt_child(rbg, "MesaGround")
        if mgnd then mgnd:SetAnchoredPosition(18, -126); mgnd:SetSizeDelta(676, 540) end
        local seam = common.opt_child(rbg, "BiomeSeam")
        if seam then seam:SetAnchoredPosition(-318, 0); seam:SetSizeDelta(18, 792) end
    end
end

local function apply_battle_biome(stage, round)
    local idx = ((math.max(1, math.floor(tonumber(round) or 1)) - 1) % #BATTLE_BIOMES) + 1
    local biome = BATTLE_BIOMES[idx]
    if last_biome_by_stage[stage] == idx then return biome.shadow end
    last_biome_by_stage[stage] = idx
    local bg = common.opt_child(stage, "SceneBg")
    local rbg = bg and common.opt_child(bg, "BattleRightBg")
    if not rbg then return biome.shadow end
    local sky = common.opt_child(rbg, "MesaSkyTop")
    if sky then sky.imageColor = biome.sky end
    local bgrad = common.opt_child(rbg, "BiomeSkyGrad")
    if bgrad then bgrad.imageColor = biome.sky_grad end
    local pl = common.opt_child(rbg, "BiomePeakL")
    if pl then pl.imageColor = biome.peak_l end
    local pr = common.opt_child(rbg, "BiomePeakR")
    if pr then pr.imageColor = biome.peak_r end
    local hill = common.opt_child(rbg, "MesaHillNear")
    if hill then hill.imageColor = biome.hill end
    local gnd = common.opt_child(rbg, "MesaGround")
    if gnd then gnd.imageColor = biome.ground end
    local prop = common.opt_child(rbg, "BiomePropA")
    if prop then
        if prop.SetImage and Enum and Enum.ImageSource then
            prop:SetImage(Enum.ImageSource.StaticReference, biome.prop_id)
        end
        prop.imageColor = biome.prop_col
    end
    return biome.shadow
end

function M.render(stage, pool, vm, pet_index, idle_clock)
    local bvm = vm.battle
    if not bvm or not bvm.active then return end
    ensure_shake_overscan(stage)
    local enemy_shadow_col = apply_battle_biome(stage, (vm.hud and vm.hud.round) or bvm.round or 1)

    local bases, team_front = stage:GetChild("UnitBases"), stage:GetChild("TeamFront")
    local offer_front, battle_front = stage:GetChild("OfferFront"), stage:GetChild("BattleFront")
    common.set_vis(bases, true); common.set_vis(team_front, true)
    common.set_vis(offer_front, true); common.set_vis(battle_front, true)

    for i = 1, 2 do
        common.set_img_vis(bases:GetChild("FoodFrame" .. i), false)
        common.set_img_vis(common.opt_child(bases, "FoodPaper" .. i), false)
        common.set_vis(offer_front:GetChild("Food" .. i), false)
    end
    common.set_img_vis(bases:GetChild("RewardFrame"), false)
    common.set_img_vis(common.opt_child(bases, "RewardPaper"), false)
    common.set_vis(offer_front:GetChild("Reward1"), false)

    local frame = bvm.frame
    local poses = frame and frame.poses or {}
    local by, t_idle = common.COORDS.battle_y, idle_clock or 0
    local settings = vm.settings
    local reduce_flash = settings ~= nil and (settings.reduce_flash == true or (settings.reduce_flash == nil and settings.screen_shake == false))

    local shake = frame and frame.shake
    if shake and settings and settings.screen_shake ~= false then
        stage:SetAnchoredPosition(shake.x or 0, shake.y or 0)
    else
        stage:SetAnchoredPosition(0, 0)
    end

    local function pose_flash(pose)
        local fa = pose.flashAlpha or 0
        if pose.previousAlpha and pose.previousAlpha > 0.05 then
            fa = math.max(fa, pose.previousAlpha * 0.55)
        end
        if reduce_flash and fa > 0.35 then fa = 0.35 end
        return fa
    end

    local p_units = bvm.board and bvm.board.player or {}
    local e_units = bvm.board and bvm.board.enemy or {}
    local ghosts = frame and frame.ghosts or nil

    local function unit_tag(side, unit, slot_index)
        if unit and unit.uid ~= nil then
            return "bu_" .. side .. "_" .. tostring(unit.uid)
        end
        return (side == "enemy" and "be_slot_" or "bp_slot_") .. tostring(slot_index)
    end

    local live_uids, live_count = {}, 0
    local keep = {}
    for i = 1, 5 do
        local pu = p_units[i]
        if pu then
            local pose = pu.uid ~= nil and poses[pu.uid] or nil
            if not (pose and pose.offscreen) then
                live_count = live_count + 1
                if pu.uid ~= nil then live_uids[pu.uid] = true end
                keep[unit_tag("player", pu, i)] = (pose and pose.knockback == true) and "exit" or true
            end
        end
        local eu = e_units[i]
        if eu then
            local pose = eu.uid ~= nil and poses[eu.uid] or nil
            if not (pose and pose.offscreen) then
                live_count = live_count + 1
                if eu.uid ~= nil then live_uids[eu.uid] = true end
                keep[unit_tag("enemy", eu, i)] = (pose and pose.knockback == true) and "exit" or true
            end
        end
    end

    local ghost_list = {}
    if ghosts then
        for uid, old in pairs(ghosts) do
            local pose = poses[uid]
            if not live_uids[uid] and old and old.unit and pose and not pose.offscreen and (pose.alpha or 0) > 0.03 then
                ghost_list[#ghost_list + 1] = {uid = uid, old = old, pose = pose}
            end
        end
        table.sort(ghost_list, function(a, b)
            local la, lb = a.pose.launchMs or 0, b.pose.launchMs or 0
            if la ~= lb then return la > lb end
            local na, nb = tonumber(a.uid), tonumber(b.uid)
            if na and nb and na ~= nb then return na < nb end
            return tostring(a.uid) < tostring(b.uid)
        end)
    end

    local pool_cap = common.SLOT_CAPS and #common.SLOT_CAPS or 13
    local ghost_limit = math.min(#ghost_list, math.max(0, pool_cap - live_count))
    for i = 1, ghost_limit do
        local g = ghost_list[i]
        keep[unit_tag(g.old.side or "player", g.old.unit, g.old.slot or 1)] = "exit"
    end

    if pool.begin_frame then
        pool.begin_frame("battle", keep)
    else
        pool.clear_all()
    end

    -- 1 & 2. Render Player and Enemy battle units frontline-first (P1, E1, P2, E2 -> Slot1..4 FlashOverlay fast path)
    for i = 1, 5 do
        -- Player slot i (left half, facing right)
        do
            local u, bx = p_units[i], common.COORDS.battle_player_x[i]
            local pad, card = bases:GetChild("TeamPad" .. i), team_front:GetChild("Team" .. i)
            -- Restore circle shadow pad after Petpedia tab-plate reuse (100002 — NEVER set .imageType!)
            if pad and pad.SetImage and Enum and Enum.ImageSource then
                pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
            end
            local pose = u and (u.uid ~= nil and poses[u.uid] or {}) or nil
            if u and not pose.offscreen then
                local airborne = pose.knockback == true
                local dx, dy = (pose.dx or 0) * (airborne and 1.25 or 1.56), pose.dy or 0
                local breath = (not airborne and dx == 0 and dy == 0) and (0.02 * math.sin(t_idle * 5 + i)) or 0
                if airborne then
                    common.set_img_vis(pad, false)
                    common.set_vis(card, false)
                else
                    pad:SetAnchoredPosition(bx + dx, by - 36); pad:SetSizeDelta(100, 22)
                    pad.imageColor = C_SHADOW_MEADOW; common.set_img_vis(pad, true)

                    card:SetAnchoredPosition(bx + dx, by + dy); common.set_vis(card, true)
                    card:GetChild("Hit"):SetActive(false)
                    local lv = card:GetChild("LvPill")
                    lv:SetAnchoredPosition(0, 68); lv:SetSizeDelta(78, 34)
                    pcall(function() lv.bgColor = C_LV_BG; lv.fontColor = C_LV_GOLD end)
                    common.set_img_vis(lv, true)
                    lv.text = common.level_text(u.level, u.xp)
                    show_stats(card, true); sync_battle_badges(card)
                    card:GetChild("AtkVal").text, card:GetChild("HpVal").text = tostring(u.attack or 0), tostring(u.health or 0)
                    apply_perk_icon(common.opt_child(card, "PerkIcon"), u.perk, -42, 34, pose.shieldScale)
                end
                local shield_pulse = pose.shieldScale and (1 + (pose.shieldScale - 1) * 0.58) or 1
                pool.place(unit_tag("player", u, i), u.art_id, u.art_kind, bx, by + 10, {
                    scale = 2.15, mirrored = false, allow_exit_fallback = airborne, dx = dx, dy = dy,
                    scaleX = ((pose.scaleX or 1) - breath * 0.6) * shield_pulse,
                    scaleY = ((pose.scaleY or 1) + breath) * shield_pulse,
                    rotZ = pose.rotZ or 0, flash = pose_flash(pose), flashColor = pose.flashColor, opacity = pose.alpha or 1,
                })
            else
                common.set_img_vis(pad, false); common.set_vis(card, false)
            end
        end

        -- Enemy slot i (right half, mirrored facing left)
        do
            local u, bx = e_units[i], common.COORDS.battle_enemy_x[i]
            local pad, paper, card = bases:GetChild("OfferFrame" .. i), common.opt_child(bases, "OfferPaper" .. i), offer_front:GetChild("Offer" .. i)
            if paper then common.set_img_vis(paper, false) end
            local pose = u and (u.uid ~= nil and poses[u.uid] or {}) or nil
            if u and not pose.offscreen then
                local airborne = pose.knockback == true
                local dx, dy = (pose.dx or 0) * (airborne and 1.25 or 1.56), pose.dy or 0
                local breath = (not airborne and dx == 0 and dy == 0) and (0.02 * math.sin(t_idle * 5 + i + 3)) or 0
                if airborne then
                    common.set_img_vis(pad, false)
                    common.set_vis(card, false)
                else
                    pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
                    pad:SetAnchoredPosition(bx + dx, by - 36); pad:SetSizeDelta(100, 22)
                    pad.imageColor = enemy_shadow_col; common.set_img_vis(pad, true)

                    card:SetAnchoredPosition(bx + dx, by + dy); common.set_vis(card, true)
                    card:GetChild("Hit"):SetActive(false)
                    common.set_img_vis(common.opt_child(card, "CoinIcon"), false)
                    local tl, tr = card:GetChild("TopLeft"), card:GetChild("TopRight")
                    tl:SetAnchoredPosition(0, 68); tl:SetSizeDelta(78, 34)
                    pcall(function() tl.bgColor = C_LV_BG; tl.fontColor = C_LV_GOLD end)
                    common.set_img_vis(tl, true); tl.text = common.level_text(u.level, u.xp)
                    common.set_img_vis(tr, false)
                    -- Reuse battle-idle FreezeIcon on enemy shoulder for single-widget official food perk icon (0 extra widgets)
                    apply_perk_icon(common.opt_child(card, "FreezeIcon"), u.perk, 42, 34, pose.shieldScale)
                    show_stats(card, true); sync_battle_badges(card)
                    card:GetChild("AtkVal").text, card:GetChild("HpVal").text = tostring(u.attack or 0), tostring(u.health or 0)
                end
                local shield_pulse = pose.shieldScale and (1 + (pose.shieldScale - 1) * 0.58) or 1
                pool.place(unit_tag("enemy", u, i), u.art_id, u.art_kind, bx, by + 10, {
                    scale = 2.15, mirrored = true, allow_exit_fallback = airborne, dx = dx, dy = dy,
                    scaleX = ((pose.scaleX or 1) - breath * 0.6) * shield_pulse,
                    scaleY = ((pose.scaleY or 1) + breath) * shield_pulse,
                    rotZ = pose.rotZ or 0, flash = pose_flash(pose), flashColor = pose.flashColor, opacity = pose.alpha or 1,
                })
            else
                common.set_img_vis(pad, false); common.set_vis(card, false)
            end
        end
    end

    -- 3. Render faint / knockback / swallow departing ghosts in deterministic order using all spare PortraitPool slots
    for i = 1, ghost_limit do
        local g = ghost_list[i]
        local old, pose = g.old, g.pose
        local u = old.unit
        local side, slot_i = old.side or "player", old.slot or 1
        local bx = side == "enemy" and common.COORDS.battle_enemy_x[slot_i] or common.COORDS.battle_player_x[slot_i]
        if bx then
            local entry = pet_index and pet_index.by_id and pet_index.by_id[u.id]
            pool.place(unit_tag(side, u, slot_i), entry and entry.art_id or u.id, entry and entry.art_kind or nil, bx, by + 10, {
                scale = 2.15, mirrored = side == "enemy", allow_exit_fallback = true,
                dx = (pose.dx or 0) * 1.25, dy = pose.dy or 0,
                scaleX = pose.scaleX or 1, scaleY = pose.scaleY or 1,
                rotZ = pose.rotZ or 0, flash = pose_flash(pose), flashColor = pose.flashColor, opacity = pose.alpha or 1,
            })
        end
    end
    if pool.end_frame then pool.end_frame() end

    -- 4. Playback controls, lightweight EventText (+ battle coach), both-sides Battle HUD, and VFX
    local pause_ico = common.opt_child(battle_front, "BtnPauseIcon")
    if pause_ico then
        pause_ico:SetImage(Enum.ImageSource.StaticReference, bvm.paused and common.ICON_ID.play or common.ICON_ID.pause)
    else
        local pause_lbl = common.opt_child(battle_front, "BtnPauseLabel")
        if pause_lbl then pause_lbl.text = bvm.paused and "继续" or "暂停" end
    end
    battle_front:GetChild("BtnSpeedLabel").text = tostring(bvm.speed or 1) .. "x"

    local ev_node = battle_front:GetChild("EventText")
    local banner = format_event_banner(bvm, pet_index)
    local coach = vm.coach
    local coach_on = coach ~= nil and coach.active == true and coach.text and coach.text ~= ""
    if coach_on then
        ev_node.text = banner and (banner .. "\n" .. coach.text) or coach.text
        pcall(function() ev_node.bgColor = C_COACH_BG; ev_node.fontColor = C_INK end)
        common.set_img_vis(ev_node, true)
    elseif banner then
        ev_node.text = banner
        pcall(function() ev_node.bgColor = C_EVENT_DARK; ev_node.fontColor = C_CREAM end)
        common.set_img_vis(ev_node, true)
    else
        ev_node.text = ""
        common.set_img_vis(ev_node, false)
    end

    render_battle_huds(stage, battle_front, vm, bvm)
    render_vfx(battle_front, frame, reduce_flash)
end

return M
