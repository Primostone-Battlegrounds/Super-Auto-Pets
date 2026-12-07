-- Battle view renderer, dual-biome split stage, faint ghost dissolve, splash arcs,
-- and borderless floating popup driver (Direction B).
local common = require("turtle_ui_common")
local formation = require("turtle_ui_formation")
local markers = require("turtle_ui_markers")

-- BEGIN SOLO SINGLE ROOT
local corners = require("turtle_ui_battle_corners")
-- END SOLO SINGLE ROOT
local M = {}

local T = common.THEME
local opt, vis, ivis = common.opt_child, common.set_vis, common.set_img_vis
local C_SHADOW_MEADOW = common.hex(T.pad_shadow, 110)
local C_LV_BG = common.hex("#140E0A", 224)
local C_LV_GOLD = common.hex("#FFD954")
local C_HUD_DARK = common.hex(T.float_dark, 190)
local C_KEY_IDLE = common.hex(T.float_dark, 184)
local C_KEY_ACTIVE = common.hex(T.orange_flat)
local C_KEY_MANUAL = common.hex(T.battle_chrome_manual, 235)
local C_KEY_YELLOW = common.hex("#FFE234", 255)
local C_EVENT_DARK = common.hex(T.float_dark, 192)
local C_COACH_BG = common.hex("#FFE8A3", 244)
local C_CREAM = common.hex(T.cream)
local C_CREAM_MUTED = common.hex("#CFC3B2")
local C_INK = common.hex(T.ink)
local C_WHITE = common.hex("#FFFFFF")
local C_PERK_SHIELD = common.hex("#D6F6FF")

local POP_HEX = {
    loss = "#FF1C1C",
    gain = "#3CE865",
    shield = "#4CD4FF",
    debuff = "#E07AFF",
    state = "#FFE14D",
}

local function map_x(jx)
    if not jx then return 0 end
    local ax = math.abs(jx)
    local sgn = jx >= 0 and 1 or -1
    if ax <= 50 then return jx * 2.176 end
    return sgn * (108.8 + (ax - 50) * 1.024)
end

local function actor_dx(side, slot_i, pdx)
    if not pdx or pdx == 0 then return 0 end
    local jx = (side == "enemy" and 1 or -1) * (50 + 100 * (slot_i - 1))
    return map_x(jx + pdx) - map_x(jx)
end

local function clip_name(name, opening)
    return common.clip_text(name, opening and 16 or 10)
end

local function show_stats(slot, on)
    ivis(opt(slot, "AtkFace"), on)
    ivis(opt(slot, "AtkVal"), on)
    ivis(opt(slot, "HpRim"), on)
    ivis(opt(slot, "HpFace"), on)
    ivis(opt(slot, "HpVal"), on)
end

local function sync_battle_badges(card)
    card:GetChild("AtkFace"):SetAnchoredPosition(-32, -48)
    card:GetChild("AtkFace"):SetSizeDelta(40, 40)
    card:GetChild("AtkVal"):SetAnchoredPosition(-32, -47)
    local hp_rim = opt(card, "HpRim")
    if hp_rim then
        hp_rim:SetAnchoredPosition(32, -48)
        hp_rim:SetSizeDelta(42, 40)
    end
    card:GetChild("HpFace"):SetAnchoredPosition(32, -48)
    card:GetChild("HpFace"):SetSizeDelta(40, 38)
    card:GetChild("HpVal"):SetAnchoredPosition(32, -47)
end

local RAD2DEG = 180 / math.pi

-- Wave 2 R6: pure graphical combat presentation — suppress mechanical combat log prose completely.
-- EventText is reserved strictly for novice coach tips or genuine system prompts.
local function format_event_banner(bvm)
    if not bvm then return nil end
    if type(bvm.system_prompt) == "string" and bvm.system_prompt ~= "" then
        return bvm.system_prompt
    end
    local f = bvm.frame
    local ev = (f and f.displayEvent) or (f and f.event)
    if ev and type(ev.system_prompt) == "string" and ev.system_prompt ~= "" then
        return ev.system_prompt
    end
    return nil
end
M.format_event_banner = format_event_banner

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

local function render_vfx(battle_front, frame, reduce_flash, sx, sy)
    sx, sy = sx or 0, sy or 0
    local q_alpha = common.quantize_alpha
    -- 1. Soft radial skill/intent glows (SkillGlow1/2, strictly <= 2 concurrent, quantized alpha)
    local glows = frame and frame.glows or {}
    for i = 1, 2 do
        local node, g = battle_front:GetChild("SkillGlow" .. i), glows[i]
        if g and (g.alpha or 0) > 0.02 then
            ivis(node, true)
            node:SetAnchoredPosition(map_x(g.x) + sx, common.COORDS.battle_y + 8 + sy)
            local sc = g.scale or 1
            node:SetSizeDelta(176 * sc, 142 * sc)
            local ga = math.max(0, math.min(0.90, (g.alpha or 0.58) * 1.08))
            if reduce_flash then ga = math.min(ga, 0.42) end
            node.imageColor = common.hex(g.color or "#FFE85C", q_alpha(ga))
        else
            ivis(node, false)
        end
    end

    -- 2. Differentiated 4-layer SAP comic clash starburst + dark outline rim + diagonal hit slash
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
    local imp_rim = opt(battle_front, "ImpactRim")
    local imp_out, imp_in = battle_front:GetChild("ImpactOuter"), battle_front:GetChild("ImpactInner")
    local imp_slash = opt(battle_front, "ImpactSlash")
    if imp then
        local ix, iy = map_x(imp.x) + sx, common.COORDS.battle_y + 12 + sy
        local l1 = imp.layers and imp.layers[1]
        local heavy = imp.heavy == true or (imp.weight or 1) >= 3
        local med = (not heavy) and ((imp.weight or 1) == 2 or imp.lethal == true)
        local w1 = (l1 and (l1.w * 2.08) or 100) * (heavy and 1.15 or (med and 1.07 or 1.0))
        local raw_a = math.max(0.28, math.min(1, (l1 and l1.alpha or 0.90) * (reduce_flash and 1.0 or 1.24)))
        if reduce_flash and not imp.reducedFlash then raw_a = math.min(raw_a * 0.42, 0.38) end
        local a1 = q_alpha(raw_a)
        local rim_a = q_alpha(raw_a * (reduce_flash and 0.55 or 0.96))
        local out_hex = heavy and "#FF2E1F" or (med and "#FF8414" or "#FFD41A")
        local in_hex = (reduce_flash or imp.reducedFlash) and "#FFE7B3" or "#FFFFFF"
        local rim_hex = heavy and "#140404" or "#1C0804"
        local prog = imp.progress or (imp.hitstop and 0.25 or 0.75)
        local spin = heavy and (28 - prog * 54) or (med and (18 - prog * 36) or (12 - prog * 24))
        if imp_rim then
            ivis(imp_rim, true)
            imp_rim:SetAnchoredPosition(ix, iy); imp_rim:SetSizeDelta(w1 * 1.14, w1 * 1.14)
            imp_rim.imageColor = common.hex(rim_hex, rim_a)
            set_rot_z(imp_rim, spin)
        end
        ivis(imp_out, true); ivis(imp_in, true)
        imp_out:SetAnchoredPosition(ix, iy); imp_out:SetSizeDelta(w1, w1); imp_out.imageColor = common.hex(out_hex, a1)
        imp_in:SetAnchoredPosition(ix, iy); imp_in:SetSizeDelta(w1 * 0.70, w1 * 0.70); imp_in.imageColor = common.hex(in_hex, a1)
        set_rot_z(imp_out, spin)
        set_rot_z(imp_in, -spin * 1.15)
        if imp_slash then
            if prog < 0.78 then
                local sa = q_alpha(math.min(1, raw_a * math.max(0.25, 1.05 - prog * 0.75) * (reduce_flash and 0.45 or 1.0)))
                ivis(imp_slash, true)
                imp_slash:SetAnchoredPosition(ix, iy)
                imp_slash:SetSizeDelta(w1 * 0.78, heavy and 20 or 16)
                imp_slash.imageColor = common.hex("#FFF5CC", sa)
                set_rot_z(imp_slash, (imp.x or 0) < 0 and -36 or 36)
            else
                ivis(imp_slash, false)
                set_rot_z(imp_slash, 0)
            end
        end
    else
        ivis(imp_rim, false); ivis(imp_out, false); ivis(imp_in, false); ivis(imp_slash, false)
        set_rot_z(imp_rim, 0); set_rot_z(imp_out, 0); set_rot_z(imp_in, 0); set_rot_z(imp_slash, 0)
    end

    -- 3. Ranged projectile / splash or buff arc / lunge streak
    local proj = frame and frame.projectiles and frame.projectiles[1]
    local arc = (not proj) and frame and frame.arcs and frame.arcs[1] or nil
    local lunge_t = (not proj) and (not arc) and find_primary_lunge_trail(frame) or nil
    local p_core, p_trail = battle_front:GetChild("ProjCore"), battle_front:GetChild("ProjTrail")
    if proj then
        ivis(p_core, true)
        p_core:SetAnchoredPosition(map_x(proj.x) + sx, common.COORDS.battle_y + (proj.y or 44) - 24 + sy)
        p_core:SetSizeDelta(28, 28)
        p_core.imageColor = common.hex("#FFFFFF", 255)
        set_rot_z(p_core, proj.rotZ or 0)
        if proj.trail then
            ivis(p_trail, true)
            p_trail:SetAnchoredPosition(map_x(proj.trail.x) + sx, common.COORDS.battle_y + (proj.trail.y or 44) - 24 + sy)
            p_trail:SetSizeDelta(56, 16)
            p_trail.imageColor = common.hex("#FFE135", 248)
            set_rot_z(p_trail, proj.trail.rotZ or proj.rotZ or 0)
        else
            ivis(p_trail, false)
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
        local a = q_alpha(arc.alpha or 1)
        ivis(p_core, true); ivis(p_trail, true)
        p_core:SetAnchoredPosition(map_x(ax) + sx, common.COORDS.battle_y + ay - 24 + sy)
        p_core:SetSizeDelta(arc.kind == "splash" and 28 or 24, arc.kind == "splash" and 28 or 24)
        p_core.imageColor = common.hex(arc.core or "#FFE135", a)
        set_rot_z(p_core, arc_rot)
        p_trail:SetAnchoredPosition(map_x(bx) + sx, common.COORDS.battle_y + by - 24 + sy)
        p_trail:SetSizeDelta(48, 15); p_trail.imageColor = common.hex(arc.color or "#FF5A36", q_alpha((arc.alpha or 1) * 0.90))
        set_rot_z(p_trail, arc_rot)
    elseif lunge_t and (lunge_t.alpha or 0) > 0.05 then
        ivis(p_core, false)
        ivis(p_trail, true)
        p_trail:SetAnchoredPosition(map_x(lunge_t.x) + sx, common.COORDS.battle_y + (lunge_t.y or 44) - 34 + sy)
        p_trail:SetSizeDelta((lunge_t.w or 48) * 1.30, (lunge_t.h or 8) * 1.28)
        local ta = math.max(0, math.min(0.86, (lunge_t.alpha or 0.52) * 1.28))
        if reduce_flash then ta = ta * 0.58 end
        p_trail.imageColor = common.hex(lunge_t.color or "#FFE135", q_alpha(ta))
        set_rot_z(p_trail, 0)
    else
        ivis(p_core, false); ivis(p_trail, false)
        set_rot_z(p_core, 0); set_rot_z(p_trail, 0)
    end

    -- 4. Crisp pure-white cartoon smoke puffs, shield-shatter shards & golden KO/projectile star
    local dusts = frame and frame.dusts or {}
    local ko_dust = nil
    local poses = frame and frame.poses or nil
    for i = 1, 2 do
        local node, d = battle_front:GetChild("Dust" .. i), dusts[i]
        if d then
            ivis(node, true)
            node:SetAnchoredPosition(map_x(d.x) + sx, common.COORDS.battle_y - 38 + ((d.y or 40) - 40) + sy)
            node:SetSizeDelta((d.w or 16) * 1.90, (d.h or 12) * 1.85)
            node.imageColor = common.hex(d.color or "#FFFFFF", q_alpha(d.alpha or 0.88))
            if not ko_dust and d.uid and poses and poses[d.uid] and poses[d.uid].koStyle == "flyout" then
                ko_dust = d
            end
        else
            ivis(node, false)
        end
    end
    local faint_star = opt(battle_front, "FaintStar")
    if faint_star then
        if proj and proj.tail then
            ivis(faint_star, true)
            faint_star:SetAnchoredPosition(map_x(proj.tail.x) + sx, common.COORDS.battle_y + (proj.tail.y or 44) - 24 + sy)
            faint_star:SetSizeDelta(28, 28)
            faint_star.imageColor = common.hex("#FFE135", q_alpha(math.min(1, (proj.tail.alpha or 0.65) * 1.5)))
            set_rot_z(faint_star, (proj.rotZ or 0) * 1.5)
        elseif ko_dust and (ko_dust.alpha or 0) > 0.06 then
            local ka = math.min(1, (ko_dust.alpha or 0.85) * 1.25)
            if reduce_flash then ka = math.min(ka, 0.48) end
            local sz = math.max(52, math.min(76, (ko_dust.w or 34) * 1.48))
            local fx_off = (ko_dust.x or 0) < 0 and -22 or 22
            ivis(faint_star, true)
            faint_star:SetAnchoredPosition(map_x(ko_dust.x) + fx_off + sx, common.COORDS.battle_y - 16 + ((ko_dust.y or 40) - 40) + sy)
            faint_star:SetSizeDelta(sz, sz)
            faint_star.imageColor = common.hex("#FFE135", q_alpha(ka))
            set_rot_z(faint_star, ((ko_dust.x or 0) * 1.1) % 360)
        else
            ivis(faint_star, false)
            set_rot_z(faint_star, 0)
        end
    end

    -- 5. Borderless SAP 1080p bold-outline floating popups (720ms Group B lifetime)
    local pops = frame and frame.popups or {}
    for i = 1, 4 do
        local node, p = battle_front:GetChild("Pop" .. i), pops[i]
        if p and p.text and p.text ~= "" and (p.alpha or 1) > 0.04 then
            ivis(node, true)
            local px = map_x(p.x)
            local y = (p.y or 96) + (p.floatY or 0)
            -- BEGIN SOLO SINGLE ROOT
            -- Stack vertically ONLY when another active popup actually collides in native X (< 150px);
            -- opposite-side frontline clashes (218px apart) stay side-by-side at hero impact height!
            if p.lane then
                local crowded_x = false
                for j = 1, 4 do
                    if j ~= i then
                        local q = pops[j]
                        if q and q.text and q.text ~= "" and (q.alpha or 1) > 0.04 and math.abs(px - map_x(q.x)) < 150 then
                            crowded_x = true
                            break
                        end
                    end
                end
                if crowded_x then
                    y = p.lane == 98 and 92 or 176
                else
                    y = 104 + (p.floatY or 0) * 0.55
                end
            end
            -- END SOLO SINGLE ROOT
            node:SetAnchoredPosition(px + sx, common.COORDS.battle_y + y + 22 + sy)
            local sc = p.scale or 1
            pcall(node.SetLocalScale, node, sc, sc, 1)
            common.set_ui_text(node, common.normalize_stat_text(p.text), p.label == "loss" and "damage" or "gain")
            local alpha = q_alpha(p.alpha or 1)
            local col = common.hex(POP_HEX[p.label] or POP_HEX.state, alpha)
            pcall(function() node.fontColor = col end)
            -- BEGIN SOLO SINGLE ROOT
            pcall(function() node.enableOutline = true end)
            node.outlineColor = common.hex("#080000", alpha)
            -- END SOLO SINGLE ROOT
        else
            ivis(node, false)
        end
    end
end

local function units_by_slot(units)
    for i, unit in ipairs(units) do
        if unit.slot and unit.slot ~= i then
            local slots = {}
            for index, item in ipairs(units) do slots[item.slot or index] = item end
            return slots
        end
    end
    return units
end

local function render_life_count(stage, name, index, count, filled, x, width)
    local node = stage:GetChild(name)
    if count > 0 then
        node:SetAnchoredPosition(x + 12 + width / 2, -322); node:SetSizeDelta(width, 36)
        pcall(function() node.fontColor = filled and C_CREAM or C_CREAM_MUTED end)
        node.text = "x" .. tostring(count)
        common.set_life_heart(stage, index, filled, x, -322, common.LIFE_HEART_SIZE)
    else
        common.set_life_heart(stage, index, nil)
    end
    ivis(node, count > 0)
end

-- BEGIN SOLO SINGLE ROOT
local VS_PILL_GROUPS = {
    {"BtnCodex", -262, 274, 66},
    {"BtnStandings", 0, 92, 102},
    {"BtnSettings", 262, 274, 66},
}

-- Side names slide from their own edge; the centre mark enters between them.
local function opening_plate(bvm, index)
    if not bvm.intro_alpha then return 0, 0 end
    local phase = bvm.intro_entry or 0
    local progress = math.min(1, math.max(0, (phase - (index - 1) * 0.22) / 0.27))
    local anchor = VS_PILL_GROUPS[index][2]
    local alpha = bvm.intro_alpha
    if index ~= 1 then alpha = alpha * progress end
    return anchor * (1 + (1 - progress) * 0.32), common.quantize_alpha(alpha)
end

local plate_layers = {{"Rim", 0, "#FFFFFF"}, {"Lip", 6, "#080000"}, {"Bg", 14, "#FFFFFF"}}
local function render_vs_banner_pills(top_hud, bvm)
    if not top_hud then return end
    for index, group in ipairs(VS_PILL_GROUPS) do
        local x, alpha = opening_plate(bvm, index)
        for _, layer in ipairs(plate_layers) do
            local node = opt(top_hud, group[1] .. layer[1])
            if node then
                if alpha > 0 then
                    node:SetAnchoredPosition(x, -248)
                    node:SetSizeDelta(group[3] - layer[2], group[4] - layer[2])
                    node.imageColor = common.hex(layer[3], alpha)
                end
                vis(node, alpha > 0)
            end
        end
    end
end

local function title_size(name)
    local count = utf8 and utf8.len(name) or math.ceil(#name / 3)
    return math.min(25, math.floor(232 / math.max(count, 1)))
end

local function arrange_battle_tag(tag, bvm, enemy, name)
    local x = enemy and 232 or -218
    local width = enemy and 196 or 176
    local align = Enum and Enum.TextHorizontalAlignment
    if bvm.intro_alpha then
        local title_x, a = opening_plate(bvm, enemy and 3 or 1)
        ivis(tag, a > 0)
        tag:SetAnchoredPosition(title_x, 74)
        tag:SetSizeDelta(246, 52)
        tag.fontSize = title_size(name)
        tag.bgColor = common.rgba(0, 0, 0, 0)
        tag.fontColor = common.hex(enemy and T.battle_vs_right_ink or T.battle_vs_left_ink, a)
        pcall(function() tag.enableOutline = false end)
        if align then tag.horizontalAlignment = align.Middle end
    else
        ivis(tag, true)
        tag:SetAnchoredPosition(x, -322)
        tag:SetSizeDelta(width, 36)
        tag.fontSize, tag.bgColor, tag.fontColor = 16, common.rgba(0, 0, 0, 0), C_CREAM
        if align then tag.horizontalAlignment = enemy and align.Left or align.Right end
    end
end
-- END SOLO SINGLE ROOT

local function hud_snapshot(bvm)
    local hsnap = bvm.hud_snapshot
    local phase_data = hsnap and (hsnap[bvm.hud_phase or "pre"] or hsnap.pre or hsnap.post) or nil
    local p = phase_data and phase_data.player or nil
    local e = phase_data and phase_data.enemy or nil
    return hsnap, p, e
end

local function render_battle_huds(stage, battle_front, vm, bvm)
    local hsnap, p, e = hud_snapshot(bvm)
    -- BEGIN SOLO SINGLE ROOT
    if vm.solo_presentation then return corners.render(stage, battle_front, vm, bvm, p, e, arrange_battle_tag) end
    -- END SOLO SINGLE ROOT
    local fallback_hud = vm.hud or {}

    local mode = (hsnap and hsnap.mode) or fallback_hud.mode or "arena"
    local p_round = (p and p.round) or (hsnap and hsnap.round) or bvm.round or 1
    local p_lives = p and p.lives
    if not p then p_lives = fallback_hud.lives or 0 end
    local p_max_lives = (p and p.max_lives) or fallback_hud.max_lives or 5
    local p_wins_unk = (p and p.wins_unknown == true) or (p == nil and fallback_hud.wins_unknown == true)
    local p_wins = (p and p.wins) or fallback_hud.wins or 0
    local p_max_wins = (p and p.max_wins) or fallback_hud.max_wins or 10
    local p_name = clip_name(vm.team_name or (p and p.name) or "我方阵容", bvm.intro_alpha)

    -- Fixed bottom-left Player Battle HUD (-620..-124, Y=-322, H=46)
    local top_hud = opt(stage, "TopHud")
    local hud_l, hud_r = common.COORDS.battle_hud_left, common.COORDS.battle_hud_right
    if top_hud then
        local p_bg = opt(top_hud, "GoldBg")
        if p_bg then
            p_bg:SetAnchoredPosition(hud_l.x, -644); p_bg:SetSizeDelta(hud_l.w, common.COORDS.battle_hud_h)
            p_bg.imageColor = C_HUD_DARK; ivis(p_bg, true)
        end
        local r_ico, r_val = opt(top_hud, "RoundIcon"), opt(top_hud, "RoundVal")
        if r_ico then r_ico:SetAnchoredPosition(-596, -644); ivis(r_ico, true) end
        if r_val then
            r_val:SetAnchoredPosition(-558, -644); r_val:SetSizeDelta(42, 34)
            r_val.text = tostring(p_round)
            pcall(function() r_val.fontColor = C_CREAM end)
            ivis(r_val, true)
        end
        local w_ico, w_val = opt(top_hud, "WinsIcon"), opt(top_hud, "WinsVal")
        if not p_wins_unk then
            if w_ico then w_ico:SetAnchoredPosition(-524, -644); w_ico.imageColor = C_WHITE; ivis(w_ico, true) end
            if w_val then
                w_val:SetAnchoredPosition(-482, -644); w_val:SetSizeDelta(64, 34)
                w_val.text = mode == "arena" and string.format("%d/%d", p_wins, p_max_wins) or tostring(p_wins)
                pcall(function() w_val.fontColor = C_CREAM end)
                ivis(w_val, true)
            end
        else
            ivis(w_ico, false); ivis(w_val, false)
        end
        markers.draw_win_cup(top_hud, "WinsIcon", -524, -644, not p_wins_unk)
    end

    local capacity = math.max(p_max_lives, p_lives or 0)
    local grouped = p_lives ~= nil and capacity > common.LIFE_HEART_SLOTS
    local heart_x = p_wins_unk and -512 or -434
    if grouped then
        render_life_count(stage, "WinVal", 1, p_lives, true, heart_x, 42)
        render_life_count(stage, "Summary", 2, capacity - p_lives, false, heart_x + 66, 42)
        for i = 3, common.LIFE_HEART_SLOTS do common.set_life_heart(stage, i, nil) end
    else
        ivis(stage:GetChild("WinVal"), false)
        ivis(stage:GetChild("Summary"), false)
        for i = 1, common.LIFE_HEART_SLOTS do
            local filled
            if p_lives ~= nil and i <= capacity then filled = i <= p_lives end
            common.set_life_heart(stage, i, filled, heart_x + (i - 1) * common.LIFE_HEART_PITCH, -322, common.LIFE_HEART_SIZE)
        end
    end

    local p_tag = battle_front:GetChild("PlayerTag")
    -- BEGIN LEGACY OVERLAY
    p_tag:SetAnchoredPosition(-218, -322); p_tag:SetSizeDelta(176, 36)
    pcall(function() p_tag.fontColor = C_CREAM end)
    -- END LEGACY OVERLAY
    -- BEGIN SOLO SINGLE ROOT
    arrange_battle_tag(p_tag, bvm, false, p_name)
    -- END SOLO SINGLE ROOT
    p_tag.text = p_name

    -- Fixed bottom-right Enemy Battle HUD (+124..+620, Y=-322, H=46; independent aligned columns)
    local show_e_lives = e ~= nil and not e.lives_unknown and e.lives ~= nil
    local show_e_wins = e ~= nil and not e.wins_unknown and e.wins ~= nil
    local e_round = (e and e.round) or (hsnap and hsnap.round) or bvm.round or 1
    local e_name = clip_name((e and e.name) or bvm.opponent_label or "镜像战队", bvm.intro_alpha)
    if top_hud then
        local e_bg = opt(top_hud, "LivesBg")
        if e_bg then
            e_bg:SetAnchoredPosition(hud_r.x, -644); e_bg:SetSizeDelta(hud_r.w, common.COORDS.battle_hud_h)
            e_bg.imageColor = C_HUD_DARK; ivis(e_bg, true)
        end
    end

    local e_tag = battle_front:GetChild("EnemyTag")
    -- BEGIN LEGACY OVERLAY
    e_tag:SetAnchoredPosition(232, -322); e_tag:SetSizeDelta(196, 36)
    pcall(function() e_tag.fontColor = C_CREAM end)
    -- END LEGACY OVERLAY
    -- BEGIN SOLO SINGLE ROOT
    arrange_battle_tag(e_tag, bvm, true, e_name)
    -- END SOLO SINGLE ROOT
    e_tag.text = e_name

    local eh_ico, eh_val = opt(battle_front, "EnemyHeartIcon"), opt(battle_front, "EnemyHeartVal")
    local ew_ico, ew_val = opt(battle_front, "EnemyWinIcon"), opt(battle_front, "EnemyWinVal")
    local er_ico, er_val = opt(battle_front, "EnemyRoundIcon"), opt(battle_front, "EnemyRoundVal")

    if eh_ico then
        ivis(eh_ico, show_e_lives)
        if show_e_lives then eh_ico:SetAnchoredPosition(358, -322); common.apply_heart_sprite(eh_ico, true) end
    end
    if ew_ico then
        ivis(ew_ico, show_e_wins)
        if show_e_wins then ew_ico:SetAnchoredPosition(444, -322) end
    end
    markers.draw_win_cup(battle_front, "EnemyWinIcon", 444, -322, show_e_wins)
    if er_ico then
        ivis(er_ico, true); er_ico:SetAnchoredPosition(538, -322)
    end
    if ew_val and er_val then
        if eh_val then
            ivis(eh_val, show_e_lives)
            if show_e_lives then
                eh_val:SetAnchoredPosition(394, -322)
                if eh_val.SetSizeDelta then eh_val:SetSizeDelta(44, 34) end
                eh_val.text = tostring(e.lives)
            end
        end
        ivis(ew_val, show_e_wins)
        if show_e_wins then
            ew_val:SetAnchoredPosition(482, -322)
            if ew_val.SetSizeDelta then ew_val:SetSizeDelta(50, 34) end
            ew_val.text = tostring(e.wins)
        end
        ivis(er_val, true)
        er_val:SetAnchoredPosition(578, -322)
        if er_val.SetSizeDelta then er_val:SetSizeDelta(54, 34) end
        er_val.text = tostring(e_round)
    elseif eh_val then
        ivis(eh_val, true)
        eh_val:SetAnchoredPosition(578, -322)
        if eh_val.SetSizeDelta then eh_val:SetSizeDelta(54, 34) end
        eh_val.text = tostring(e_round)
    end
end

local function apply_perk_icon(node, perk_id, x, y, shield_scale)
    if not node then return end
    local icon_id = perk_id and common.PERK_ICON_ID and common.PERK_ICON_ID[perk_id] or nil
    if icon_id then
        local defending = shield_scale and shield_scale > 1.03
        node:SetImage(Enum.ImageSource.StaticReference, icon_id)
        node:SetAnchoredPosition(x, y)
        node:SetSizeDelta(32, 32)
        node.imageColor = defending and C_PERK_SHIELD or C_WHITE
        ivis(node, true)
        local ps = defending and (shield_scale * 1.08) or (shield_scale or 1)
        pcall(node.SetLocalScale, node, ps, ps, 1)
    else
        ivis(node, false)
        pcall(node.SetLocalScale, node, 1, 1, 1)
    end
end

-- World-space containers shaken during combat while keeping Stage, TopHud, 5-key playback,
-- BattleMenu, bottom HUD, and Group 2 Overlays 100% stationary!
local WORLD_SHAKE_LAYERS = {"SceneBg", "UnitBases", "PortraitPool", "TeamFront", "OfferFront"}

local function apply_world_shake(stage, sx, sy)
    if not stage then return end
    stage:SetAnchoredPosition(0, 0)
    for i = 1, #WORLD_SHAKE_LAYERS do
        local layer = opt(stage, WORLD_SHAKE_LAYERS[i])
        if layer then layer:SetAnchoredPosition(sx, sy) end
    end
end

function M.reset_world_shake(stage)
    apply_world_shake(stage, 0, 0)
end

local function set_key_bg(bf, name, col)
    local n = opt(bf, name)
    if n then n.imageColor = col end
end

function M.render(stage, pool, vm, pet_index, idle_clock, allow_inspect)
    local bvm = vm.battle
    if not bvm or not bvm.active then return end
    common.set_battle_front_mode(stage, "battle")

    local bases, team_front = stage:GetChild("UnitBases"), stage:GetChild("TeamFront")
    local offer_front, battle_front = stage:GetChild("OfferFront"), stage:GetChild("BattleFront")
    vis(bases, true); vis(team_front, true)
    vis(offer_front, true); vis(battle_front, true)

    for i = 1, 2 do
        ivis(bases:GetChild("FoodFrame" .. i), false)
        ivis(opt(bases, "FoodPaper" .. i), false)
        vis(offer_front:GetChild("Food" .. i), false)
    end
    ivis(bases:GetChild("RewardFrame"), false)
    ivis(opt(bases, "RewardPaper"), false)
    vis(offer_front:GetChild("Reward1"), false)

    local frame = bvm.frame
    local poses = frame and frame.poses or {}
    local by, t_idle = common.COORDS.battle_y, idle_clock or 0
    local settings = vm.settings
    local reduce_flash = settings ~= nil and (settings.reduce_flash == true or (settings.reduce_flash == nil and settings.screen_shake == false))

    local shake = frame and frame.shake
    local shake_x, shake_y = 0, 0
    if shake and settings and settings.screen_shake ~= false then
        shake_x, shake_y = shake.x or 0, shake.y or 0
    end
    apply_world_shake(stage, shake_x, shake_y)

    local function pose_flash(pose)
        local fa = pose.flashAlpha or 0
        if pose.previousAlpha and pose.previousAlpha > 0.05 then
            fa = math.max(fa, pose.previousAlpha * 0.55)
        end
        if reduce_flash and fa > 0.35 then fa = 0.35 end
        return fa
    end

    local p_units = units_by_slot(bvm.board and bvm.board.player or {})
    local e_units = units_by_slot(bvm.board and bvm.board.enemy or {})
    local ghosts = frame and frame.ghosts or nil

    local function unit_tag(side, unit, slot_index)
        if unit and unit.uid ~= nil then
            return "bu_" .. side .. "_" .. tostring(unit.uid)
        end
        return (side == "enemy" and "be_slot_" or "bp_slot_") .. tostring(slot_index)
    end

    local live_uids, live_count, keep = {}, 0, {}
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

    if pool.begin_frame then pool.begin_frame("battle", keep) else pool.clear_all() end

    -- 1 & 2. Render Player & Enemy actors frontline-first (P1, E1, P2, E2 -> Slot1..4 FlashOverlay fast path)
    for i = 1, 5 do
        for s_idx = 1, 2 do
            local is_enemy = s_idx == 2
            local side = is_enemy and "enemy" or "player"
            local u = (is_enemy and e_units or p_units)[i]
            local bx = is_enemy and common.COORDS.battle_enemy_x[i] or common.COORDS.battle_player_x[i]
            local pad = bases:GetChild((is_enemy and "OfferFrame" or "TeamPad") .. i)
            local card = is_enemy and offer_front:GetChild("Offer" .. i) or team_front:GetChild("Team" .. i)
            if is_enemy then
                local paper = opt(bases, "OfferPaper" .. i)
                if paper then ivis(paper, false) end
            elseif pad and pad.SetImage and Enum and Enum.ImageSource then
                pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
            end
            local pose = u and (u.uid ~= nil and poses[u.uid] or {}) or nil
            if u and not pose.offscreen then
                local airborne = pose.knockback == true
                local hl = (not airborne) and pose.highlighted == true
                local dx = actor_dx(side, i, pose.dx)
                local dy = (pose.dy or 0) + (hl and 7 or 0)
                local breath = (not airborne and dx == 0 and dy == 0) and (0.02 * math.sin(t_idle * 5 + i + (is_enemy and 3 or 0))) or 0
                if airborne then
                    ivis(pad, false)
                    vis(card, false)
                else
                    if is_enemy and pad.SetImage and Enum and Enum.ImageSource then
                        pad:SetImage(Enum.ImageSource.StaticReference, common.ICON_ID.circle)
                    end
                    pad:SetAnchoredPosition(bx + dx, by - 48); pad:SetSizeDelta(94, 24)
                    pad.imageColor = C_SHADOW_MEADOW; ivis(pad, true)

                    card:SetAnchoredPosition(bx + dx, by + dy); vis(card, true)
                    local hit = card:GetChild("Hit")
                    -- BEGIN SOLO SINGLE ROOT
                    if allow_inspect then
                        hit:SetAnchoredPosition(-dx, -dy)
                        hit:SetSizeDelta(96, 124)
                    end
                    -- END SOLO SINGLE ROOT
                    hit:SetActive(allow_inspect == true and (u.health or 0) > 0)
                    local lv = is_enemy and card:GetChild("TopLeft") or card:GetChild("LvPill")
                    lv.fontSize, lv.minimumFontSize = 16, 16
                    formation.draw_level(lv, u, vm, 64, 94, 34, C_LV_BG, C_LV_GOLD)
                    if is_enemy then
                        ivis(opt(card, "CoinIcon"), false)
                        ivis(card:GetChild("TopRight"), false)
                        apply_perk_icon(opt(card, "FreezeIcon"), u.perk, 40, 34, pose.shieldScale)
                    else
                        apply_perk_icon(opt(card, "PerkIcon"), u.perk, -40, 34, pose.shieldScale)
                    end
                    show_stats(card, true); sync_battle_badges(card)
                    common.set_stat_val(card:GetChild("AtkVal"), u.attack or 0)
                    common.set_stat_val(card:GetChild("HpVal"), u.health or 0)
                end
                local shield_pulse = pose.shieldScale and (1 + (pose.shieldScale - 1) * 0.58) or 1
                local hl_sc = hl and 1.07 or 1
                pool.place(unit_tag(side, u, i), u.art_id, u.art_kind, bx, by + 8, {
                    scale = 2.15, mirrored = is_enemy, allow_exit_fallback = airborne, dx = dx, dy = dy,
                    scaleX = ((pose.scaleX or 1) - breath * 0.6) * shield_pulse * hl_sc,
                    scaleY = ((pose.scaleY or 1) + breath) * shield_pulse * hl_sc,
                    rotZ = pose.rotZ or 0, flash = pose_flash(pose), flashColor = pose.flashColor, opacity = pose.alpha or 1,
                })
            else
                ivis(pad, false); vis(card, false)
            end
        end
    end

    -- 3. Continuous KO flyout / faint departing ghosts (exact actor_dx -> ZERO snap-back from impact pose!)
    for i = 1, ghost_limit do
        local g = ghost_list[i]
        local old, pose = g.old, g.pose
        local u, side, slot_i = old.unit, old.side or "player", old.slot or 1
        local bx = side == "enemy" and common.COORDS.battle_enemy_x[slot_i] or common.COORDS.battle_player_x[slot_i]
        if bx then
            local entry = pet_index and pet_index.by_id and pet_index.by_id[u.id]
            pool.place(unit_tag(side, u, slot_i), entry and entry.art_id or u.id, entry and entry.art_kind or nil, bx, by + 8, {
                scale = 2.15, mirrored = side == "enemy", allow_exit_fallback = true,
                dx = actor_dx(side, slot_i, pose.dx), dy = pose.dy or 0,
                scaleX = pose.scaleX or 1, scaleY = pose.scaleY or 1,
                rotZ = pose.rotZ or 0, flash = pose_flash(pose), flashColor = pose.flashColor, opacity = pose.alpha or 1,
            })
        end
    end
    if pool.end_frame then pool.end_frame() end

    -- BEGIN SOLO SINGLE ROOT
    if opt(battle_front, "BtnPrevMark") then
        require("turtle_ui_playback").render(battle_front, bvm, vm.battle_menu_open or vm.active_overlay)
    else
    -- END SOLO SINGLE ROOT
    -- 4. 5-Key Playback Bar (REWIND / PAUSE-PLAY / AUTOPLAY / SPEED / SKIP)
    local is_paused = bvm.paused == true
    local auto_on = bvm.auto_play ~= false
    local sp = bvm.speed or 1
    set_key_bg(battle_front, "BtnPrevBg", C_KEY_IDLE)
    set_key_bg(battle_front, "BtnPauseBg", is_paused and C_KEY_ACTIVE or C_KEY_IDLE)
    set_key_bg(battle_front, "BtnNextBg", auto_on and C_KEY_IDLE or C_KEY_MANUAL)
    set_key_bg(battle_front, "BtnSpeedBg", sp > 1 and C_KEY_ACTIVE or C_KEY_IDLE)
    set_key_bg(battle_front, "BtnSkipBg", C_KEY_IDLE)

    local play_icon, manual_icon = common.ICON_ID.play, common.ICON_ID.battle_step
    local play_text, manual_text = "继续", "手动步"
    -- BEGIN SOLO SINGLE ROOT
    manual_icon, manual_text = common.ICON_ID.battle_repeat, "自动关"
    if not auto_on then play_icon, play_text = common.ICON_ID.battle_step, "步进" end
    -- END SOLO SINGLE ROOT
    local pause_ico = opt(battle_front, "BtnPauseIcon")
    if pause_ico then
        local icon = is_paused and play_icon or common.ICON_ID.pause
        if pause_ico.imageId ~= icon then pause_ico:SetImage(Enum.ImageSource.StaticReference, icon) end
    end
    local pause_lbl = opt(battle_front, "BtnPauseLabel")
    common.set_ui_text(pause_lbl, is_paused and play_text or "暂停", "button")
    local next_ico = opt(battle_front, "BtnNextIcon")
    if next_ico then
        local icon = auto_on and common.ICON_ID.battle_repeat or manual_icon
        if next_ico.imageId ~= icon then next_ico:SetImage(Enum.ImageSource.StaticReference, icon) end
        next_ico.imageColor = auto_on and C_CREAM or C_KEY_YELLOW
    end
    local next_lbl = opt(battle_front, "BtnNextLabel")
    if next_lbl then
        common.set_ui_text(next_lbl, auto_on and "自动开" or manual_text, "button")
        pcall(function() next_lbl.fontColor = auto_on and C_CREAM or C_KEY_YELLOW end)
    end
    local speed_lbl = battle_front:GetChild("BtnSpeedLabel")
    common.set_ui_text(speed_lbl, tostring(sp) .. "x 速", "button")
    -- BEGIN SOLO SINGLE ROOT
    if pause_lbl then pause_lbl.fontColor = is_paused and C_INK or C_CREAM end
    speed_lbl.fontColor = sp > 1 and C_INK or C_CREAM
    end
    -- END SOLO SINGLE ROOT

    local ev_node = battle_front:GetChild("EventText")
    local banner = format_event_banner(bvm)
    local coach = vm.coach
    local coach_on = coach ~= nil and coach.active == true and coach.text and coach.text ~= ""
    if coach_on then
        ev_node.text = banner and (banner .. "\n" .. coach.text) or coach.text
        pcall(function() ev_node.bgColor = C_COACH_BG; ev_node.fontColor = C_INK end)
        ivis(ev_node, true)
    elseif banner then
        ev_node.text = banner
        pcall(function() ev_node.bgColor = C_EVENT_DARK; ev_node.fontColor = C_CREAM end)
        ivis(ev_node, true)
    else
        ev_node.text = ""
        ivis(ev_node, false)
    end

    render_battle_huds(stage, battle_front, vm, bvm)
    render_vfx(battle_front, frame, reduce_flash, shake_x, shake_y)
    -- BEGIN SOLO SINGLE ROOT
    render_vs_banner_pills(opt(stage, "TopHud"), bvm)
    local versus = opt(battle_front, "Pop4")
    if versus and bvm.intro_alpha then
        local _, alpha = opening_plate(bvm, 2)
        versus:SetAnchoredPosition(0, 74)
        pcall(versus.SetLocalScale, versus, 1, 1, 1)
        common.set_ui_text(versus, "VS", "damage")
        pcall(function() versus.fontSize = 46; versus.enableOutline = false end)
        versus.outlineColor = common.hex("#080000", alpha)
        versus.fontColor = common.hex("#080000", alpha)
        ivis(versus, alpha > 0)
    end
    -- END SOLO SINGLE ROOT
end

return M
