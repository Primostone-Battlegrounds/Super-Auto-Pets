-- Battle view renderer, dual-biome split stage, faint ghost dissolve, splash arcs,
-- and borderless floating popup driver (Direction B).
local common = require("turtle_ui_common")

local M = {}

local C_SHADOW_MEADOW = common.hex("#4A6E38", 110)
local C_SHADOW_MESA = common.hex("#7A4A33", 125)
local C_LV_BG = common.hex("#2B150A", 112)
local C_LV_GOLD = common.hex("#FFF5CC")
local C_PERK_BG = common.hex("#4E7A38", 240)
local C_PERK_TXT = common.hex("#FFFDF5")
local C_LIFE_COUNT = common.hex("#FFFDF5")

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

local function format_event_banner(bvm, pet_index)
    local f = bvm.frame
    local ev = f and f.event
    if not ev then return string.format("第 %d 轮战斗开始！双方列阵迎战", bvm.round or 1) end
    local function uname(id)
        if not id then return "小动物" end
        local entry = pet_index and pet_index.by_id and pet_index.by_id[id]
        return entry and entry.name or tostring(id)
    end
    local t = ev.type
    if t == "start" then
        return string.format("第 %d 轮 · 战斗开始！前排准备冲锋", bvm.round or 1)
    elseif t == "attack" then
        return string.format("%s 冲锋交锋！双方前排激烈碰撞", uname(ev.id or ev.source_id))
    elseif t == "damage" then
        local blk, dmg = ev.blocked or ev.absorbed or 0, ev.amount or ev.health_loss or 0
        if blk > 0 then return string.format("护盾抵挡 %d 点伤害，实际受到 %d 点伤害！", blk, dmg) end
        return string.format("命中目标，造成 %d 点伤害！", dmg)
    elseif t == "buff" then
        return string.format("%s 触发增益，属性发生变化！", uname(ev.source_id or ev.id))
    elseif t == "summon" then
        return string.format("召唤 %s 加入战局！", uname(ev.id))
    elseif t == "faint" then
        return string.format("%s 阵亡退场，触发亡语效果！", uname(ev.id))
    elseif t == "snipe" or t == "skill" then
        return string.format("%s 发动技能攻击！", uname(ev.source_id or ev.id))
    elseif t == "shield" then
        return string.format("%s 触发护盾，抵挡 %d 点伤害！", uname(ev.id), ev.amount or 0)
    elseif t == "perk" then
        return string.format("%s 装备效果触发！", uname(ev.id))
    elseif t == "knock_out" then
        return string.format("%s 击倒对手，触发连击效果！", uname(ev.source_id or ev.id))
    elseif t == "swallow" then
        return string.format("%s 吞噬了前方友军！", uname(ev.source_id or ev.id))
    elseif t == "transform" then
        return string.format("%s 发生形态变化！", uname(ev.id))
    elseif t == "result" then
        return "战斗结束 · " .. (bvm.outcome_label or "")
    end
    return string.format("战斗进行中（第 %d / %d 步）", bvm.commit_index or 0, bvm.total_commits or 0)
end

local function render_vfx(battle_front, frame)
    -- 1. Skill radial glows
    local glows = frame and frame.glows or {}
    for i = 1, 2 do
        local node, g = battle_front:GetChild("SkillGlow" .. i), glows[i]
        if g then
            common.set_img_vis(node, true)
            node:SetAnchoredPosition(map_x(g.x), common.COORDS.battle_y + 12)
            local sc = g.scale or 1
            node:SetSizeDelta(110 * sc, 110 * sc)
            node.imageColor = common.hex(g.color or "#FFE08A", math.floor(math.max(0, math.min(1, g.alpha or 0.6)) * 255))
        else
            common.set_img_vis(node, false)
        end
    end

    -- 2. Comic clash starburst
    local imp = frame and frame.impacts and frame.impacts[1]
    local imp_out, imp_in = battle_front:GetChild("ImpactOuter"), battle_front:GetChild("ImpactInner")
    if imp then
        local ix, iy = map_x(imp.x), common.COORDS.battle_y + 18
        local l1 = imp.layers and imp.layers[1]
        local w1 = l1 and (l1.w * 2.1) or 96
        local a1 = math.floor(math.max(0.25, math.min(1, (l1 and l1.alpha or 0.85) * 1.2)) * 255)
        common.set_img_vis(imp_out, true); common.set_img_vis(imp_in, true)
        imp_out:SetAnchoredPosition(ix, iy); imp_out:SetSizeDelta(w1, w1); imp_out.imageColor = common.hex("#FF7D2E", a1)
        imp_in:SetAnchoredPosition(ix, iy); imp_in:SetSizeDelta(w1 * 0.62, w1 * 0.62); imp_in.imageColor = common.hex("#FFFDF5", a1)
    else
        common.set_img_vis(imp_out, false); common.set_img_vis(imp_in, false)
    end

    -- 3. Projectile OR P1-2 chili/splash fire arc
    local proj = frame and frame.projectiles and frame.projectiles[1]
    local arc = (not proj) and frame and frame.arcs and frame.arcs[1] or nil
    local p_core, p_trail = battle_front:GetChild("ProjCore"), battle_front:GetChild("ProjTrail")
    if proj then
        common.set_img_vis(p_core, true)
        p_core:SetAnchoredPosition(map_x(proj.x), common.COORDS.battle_y + (proj.y or 44) - 24)
        p_core:SetSizeDelta(20, 20)
        p_core.imageColor = common.hex(proj.color or "#FF7D2E", 255)
        if proj.trail then
            common.set_img_vis(p_trail, true)
            p_trail:SetAnchoredPosition(map_x(proj.trail.x), common.COORDS.battle_y + (proj.trail.y or 44) - 24)
            p_trail:SetSizeDelta(34, 10)
            p_trail.imageColor = common.hex("#FFD65E", 200)
        else
            common.set_img_vis(p_trail, false)
        end
    elseif arc and (arc.alpha or 1) > 0.05 then
        local u = math.max(0, math.min(1, arc.progress or 0))
        local u2 = math.max(0, u - 0.18)
        local fx, tx, ay0 = arc.fromX or 0, arc.toX or 0, arc.y or 44
        local ax, ay = fx + (tx - fx) * u, ay0 + 56 * u * (1 - u)
        local bx, by = fx + (tx - fx) * u2, ay0 + 56 * u2 * (1 - u2)
        local a = math.floor(math.max(0, math.min(1, arc.alpha or 1)) * 255)
        common.set_img_vis(p_core, true); common.set_img_vis(p_trail, true)
        p_core:SetAnchoredPosition(map_x(ax), common.COORDS.battle_y + ay - 24)
        p_core:SetSizeDelta(22, 22); p_core.imageColor = common.hex(arc.core or "#FFD166", a)
        p_trail:SetAnchoredPosition(map_x(bx), common.COORDS.battle_y + by - 24)
        p_trail:SetSizeDelta(38, 12); p_trail.imageColor = common.hex(arc.color or "#FF5A36", math.floor(a * 0.85))
    else
        common.set_img_vis(p_core, false); common.set_img_vis(p_trail, false)
    end

    -- 4. Summon dust puffs (2 puffs)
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
            node.text = p.text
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
        node:SetAnchoredPosition(x + 15 + width / 2, -322); node:SetSizeDelta(width, 39)
        node.fontColor = C_LIFE_COUNT
        node.text = "x" .. tostring(count)
        common.set_life_heart(stage, index, filled, x, -322, 22)
    else
        common.set_life_heart(stage, index, nil)
    end
    common.set_img_vis(node, count > 0)
end

local function render_player_tag(stage, tag, hud, team_name)
    local lives = hud.lives or 0
    local capacity = math.max(hud.max_lives or 0, lives)
    local grouped = capacity > common.LIFE_HEART_SLOTS
    -- Reserve room for the six-character name and the win count before the first heart.
    local extra_width = team_name and 88 or 0
    local width = (grouped and 656 or 284) + extra_width
    local heart_x = -446 + extra_width
    tag:SetAnchoredPosition(-602 + width / 2, -322); tag:SetSizeDelta(width, 38)
    local wins_text = hud.wins_unknown and "—" or tostring(hud.wins or 0)
    tag.text = string.format(" %s · 胜 %s", team_name or "我方阵容", wins_text)

    if grouped then
        render_life_count(stage, "WinVal", 1, lives, true, heart_x, 230)
        render_life_count(stage, "Summary", 2, capacity - lives, false, -183 + extra_width, 220)
        for i = 3, common.LIFE_HEART_SLOTS do common.set_life_heart(stage, i, nil) end
        return
    end

    common.set_img_vis(stage:GetChild("WinVal"), false)
    common.set_img_vis(stage:GetChild("Summary"), false)
    for i = 1, common.LIFE_HEART_SLOTS do
        local filled
        if i <= capacity then filled = i <= lives end
        common.set_life_heart(stage, i, filled, heart_x + (i - 1) * 27, -322, 22)
    end
end

function M.render(stage, pool, vm, pet_index, idle_clock)
    local bvm = vm.battle
    if not bvm or not bvm.active then return end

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

    local shake = frame and frame.shake
    if shake and vm.settings and vm.settings.screen_shake ~= false then
        stage:SetAnchoredPosition(shake.x or 0, shake.y or 0)
    else
        stage:SetAnchoredPosition(0, 0)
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

    -- 1. Render Player 5 battle units (left half, facing right)
    for i = 1, 5 do
        local u, bx = p_units[i], common.COORDS.battle_player_x[i]
        local pad, card = bases:GetChild("TeamPad" .. i), team_front:GetChild("Team" .. i)
        local pose = u and (u.uid ~= nil and poses[u.uid] or {}) or nil
        if u and not pose.offscreen then
            local dx, dy = (pose.dx or 0) * 1.25, pose.dy or 0
            local airborne = pose.knockback == true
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
                lv:SetAnchoredPosition(0, 74); lv:SetSizeDelta(86, 34)
                common.set_img_vis(lv, true)
                lv.text = common.level_text(u.level, u.xp)
                show_stats(card, true); sync_battle_badges(card)
                card:GetChild("AtkVal").text, card:GetChild("HpVal").text = tostring(u.attack or 0), tostring(u.health or 0)
                common.set_img_vis(card:GetChild("Name"), false)
                local perk_node = card:GetChild("PerkTag")
                perk_node:SetAnchoredPosition(-42, 38)
                common.set_img_vis(perk_node, u.perk ~= nil)
                if u.perk then perk_node.text = common.PERK_SHORT[u.perk] or u.perk_name or "装" end
            end
            pool.place(unit_tag("player", u, i), u.art_id, u.art_kind, bx, by + 10, {
                scale = 2.15, mirrored = false, allow_exit_fallback = airborne, dx = dx, dy = dy,
                scaleX = (pose.scaleX or 1) - breath * 0.6, scaleY = (pose.scaleY or 1) + breath,
                rotZ = pose.rotZ or 0, flash = pose.flashAlpha or 0, opacity = pose.alpha or 1,
            })
        else
            common.set_img_vis(pad, false); common.set_vis(card, false)
        end
    end

    -- 2. Render Enemy 5 battle units (right half, mirrored facing left)
    for i = 1, 5 do
        local u, bx = e_units[i], common.COORDS.battle_enemy_x[i]
        local pad, paper, card = bases:GetChild("OfferFrame" .. i), common.opt_child(bases, "OfferPaper" .. i), offer_front:GetChild("Offer" .. i)
        if paper then common.set_img_vis(paper, false) end
        local pose = u and (u.uid ~= nil and poses[u.uid] or {}) or nil
        if u and not pose.offscreen then
            local dx, dy = (pose.dx or 0) * 1.25, pose.dy or 0
            local airborne = pose.knockback == true
            local breath = (not airborne and dx == 0 and dy == 0) and (0.02 * math.sin(t_idle * 5 + i + 3)) or 0
            if airborne then
                common.set_img_vis(pad, false)
                common.set_vis(card, false)
            else
                pad:SetImage(Enum.ImageSource.StaticReference, 100002)
                pad:SetAnchoredPosition(bx + dx, by - 36); pad:SetSizeDelta(100, 22)
                pad.imageColor = C_SHADOW_MESA; common.set_img_vis(pad, true)

                card:SetAnchoredPosition(bx + dx, by + dy); common.set_vis(card, true)
                card:GetChild("Hit"):SetActive(false)
                common.set_img_vis(card:GetChild("FreezeIcon"), false)
                common.set_img_vis(common.opt_child(card, "CoinIcon"), false)
                common.set_img_vis(card:GetChild("Name"), false)
                local tl, tr = card:GetChild("TopLeft"), card:GetChild("TopRight")
                tl:SetAnchoredPosition(0, 74); tl:SetSizeDelta(86, 34)
                pcall(function() tl.bgColor = C_LV_BG; tl.fontColor = C_LV_GOLD end)
                common.set_img_vis(tl, true); tl.text = common.level_text(u.level, u.xp)
                if u.perk then
                    tr:SetAnchoredPosition(42, 38); tr:SetSizeDelta(46, 34)
                    pcall(function() tr.bgColor = C_PERK_BG; tr.fontColor = C_PERK_TXT end)
                    common.set_img_vis(tr, true); tr.text = common.PERK_SHORT[u.perk] or u.perk_name or "装"
                else
                    common.set_img_vis(tr, false)
                end
                show_stats(card, true); sync_battle_badges(card)
                card:GetChild("AtkVal").text, card:GetChild("HpVal").text = tostring(u.attack or 0), tostring(u.health or 0)
            end
            pool.place(unit_tag("enemy", u, i), u.art_id, u.art_kind, bx, by + 10, {
                scale = 2.15, mirrored = true, allow_exit_fallback = airborne, dx = dx, dy = dy,
                scaleX = (pose.scaleX or 1) - breath * 0.6, scaleY = (pose.scaleY or 1) + breath,
                rotZ = pose.rotZ or 0, flash = pose.flashAlpha or 0, opacity = pose.alpha or 1,
            })
        else
            common.set_img_vis(pad, false); common.set_vis(card, false)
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
                rotZ = pose.rotZ or 0, flash = pose.flashAlpha or 0, opacity = pose.alpha or 1,
            })
        end
    end
    if pool.end_frame then pool.end_frame() end

    -- 4. Playback bar, narrative banner, bottom team pills, and VFX
    battle_front:GetChild("BtnPauseLabel").text = bvm.paused and "继续" or "暂停"
    battle_front:GetChild("BtnSpeedLabel").text = tostring(bvm.speed or 1) .. "x"
    battle_front:GetChild("EventText").text = format_event_banner(bvm, pet_index)
    render_player_tag(stage, battle_front:GetChild("PlayerTag"), vm.hud or {}, vm.team_name)
    battle_front:GetChild("EnemyTag").text = "对手 · " .. tostring(bvm.opponent_label or "镜像战队")

    render_vfx(battle_front, frame)
end

return M
