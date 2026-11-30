-- Battle view renderer, dual-biome split stage, parent-container pose driver,
-- and VFX/Popup/Playback controller (Direction B + Scheme A/C).
local common = require("turtle_ui_common")

local M = {}

local C_SHADOW_MEADOW = common.hex("#4A6E38", 110)
local C_SHADOW_MESA = common.hex("#7A4A33", 125)
local C_POP_LOSS = common.hex("#D92B44")
local C_POP_BUFF = common.hex("#2E9646")
local C_POP_SHIELD = common.hex("#2C7CC4")
local C_POP_STATE = common.hex("#6B4226")
local C_LV_BG = common.hex("#462512", 240)
local C_LV_GOLD = common.hex("#FFE084")

local function map_x(jx)
    if not jx then return 0 end
    local ax = math.abs(jx)
    local sgn = jx >= 0 and 1 or -1
    if ax < 50 then return jx * 1.6 end
    return sgn * (80 + (ax - 50) * 1.18)
end

local function show_stats(slot, on)
    common.set_img_vis(slot:GetChild("AtkRim"), on)
    common.set_img_vis(slot:GetChild("AtkFace"), on)
    common.set_img_vis(slot:GetChild("AtkVal"), on)
    common.set_img_vis(slot:GetChild("HpRim"), on)
    common.set_img_vis(slot:GetChild("HpFace"), on)
    common.set_img_vis(slot:GetChild("HpVal"), on)
end

local function format_event_banner(bvm, pet_index)
    local f = bvm.frame
    local ev = f and f.event
    if not ev then
        return string.format("第 %d 轮战斗开始！双方列阵迎战", bvm.round or 1)
    end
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
        local blk = ev.blocked or ev.absorbed or 0
        local dmg = ev.amount or ev.health_loss or 0
        if blk > 0 then
            return string.format("护盾抵挡 %d 点伤害，实际受到 %d 点伤害！", blk, dmg)
        end
        return string.format("命中目标，造成 %d 点伤害！", dmg)
    elseif t == "buff" then
        return string.format("%s 触发增益，友军属性提升！", uname(ev.source_id or ev.id))
    elseif t == "summon" then
        return string.format("召唤 %s 加入战局！", uname(ev.id))
    elseif t == "faint" then
        return string.format("%s 阵亡退场，触发亡语效果！", uname(ev.id))
    elseif t == "snipe" or t == "skill" then
        return string.format("%s 发动技能攻击！", uname(ev.source_id or ev.id))
    elseif t == "result" then
        return "战斗结束 · " .. (bvm.outcome_label or "")
    end
    return string.format("战斗进行中（第 %d / %d 拍）", bvm.commit_index or 0, bvm.total_commits or 0)
end

local function render_vfx(battle_front, frame)
    -- 1. Skill radial glows (106056)
    local glows = frame and frame.glows or {}
    for i = 1, 2 do
        local node = battle_front:GetChild("SkillGlow" .. i)
        local g = glows[i]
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

    -- 2. Comic clash starburst (100005 outer + 100004 inner)
    local impacts = frame and frame.impacts or {}
    local imp = impacts[1]
    local imp_out = battle_front:GetChild("ImpactOuter")
    local imp_in = battle_front:GetChild("ImpactInner")
    if imp then
        local ix = map_x(imp.x)
        local iy = common.COORDS.battle_y + 18
        local l1 = imp.layers and imp.layers[1]
        local w1 = l1 and (l1.w * 2.1) or 96
        local a1 = math.floor(math.max(0.25, math.min(1, (l1 and l1.alpha or 0.85) * 1.2)) * 255)
        common.set_img_vis(imp_out, true)
        common.set_img_vis(imp_in, true)
        imp_out:SetAnchoredPosition(ix, iy)
        imp_out:SetSizeDelta(w1, w1)
        imp_out.imageColor = common.hex("#FF7D2E", a1)
        imp_in:SetAnchoredPosition(ix, iy)
        imp_in:SetSizeDelta(w1 * 0.62, w1 * 0.62)
        imp_in.imageColor = common.hex("#FFFDF5", a1)
    else
        common.set_img_vis(imp_out, false)
        common.set_img_vis(imp_in, false)
    end

    -- 3. Projectile + trail
    local projs = frame and frame.projectiles or {}
    local proj = projs[1]
    local p_core = battle_front:GetChild("ProjCore")
    local p_trail = battle_front:GetChild("ProjTrail")
    if proj then
        common.set_img_vis(p_core, true)
        p_core:SetAnchoredPosition(map_x(proj.x), common.COORDS.battle_y + (proj.y or 44) - 24)
        p_core:SetSizeDelta(20, 20)
        if proj.trail then
            common.set_img_vis(p_trail, true)
            p_trail:SetAnchoredPosition(map_x(proj.trail.x), common.COORDS.battle_y + (proj.trail.y or 44) - 24)
            p_trail:SetSizeDelta(34, 10)
        else
            common.set_img_vis(p_trail, false)
        end
    else
        common.set_img_vis(p_core, false)
        common.set_img_vis(p_trail, false)
    end

    -- 4. Summon dust puffs
    local dusts = frame and frame.dusts or {}
    for i = 1, 3 do
        local node = battle_front:GetChild("Dust" .. i)
        local d = dusts[i]
        if d then
            common.set_img_vis(node, true)
            node:SetAnchoredPosition(map_x(d.x), common.COORDS.battle_y - 26 + ((d.y or 40) - 40))
            node:SetSizeDelta((d.w or 14) * 1.7, (d.h or 10) * 1.7)
            node.imageColor = common.hex(d.color or "#F5D8A3", math.floor(math.max(0, math.min(1, d.alpha or 0.8)) * 255))
        else
            common.set_img_vis(node, false)
        end
    end

    -- 5. Floating bold outlined popups (up to 4)
    local pops = frame and frame.popups or {}
    for i = 1, 4 do
        local node = battle_front:GetChild("Pop" .. i)
        local p = pops[i]
        if p and p.text and p.text ~= "" then
            common.set_img_vis(node, true)
            node:SetAnchoredPosition(map_x(p.x), common.COORDS.battle_y + (p.y or 96) + 24)
            node.text = p.text
            local bg_col = p.label == "loss" and C_POP_LOSS
                or p.label == "gain" and C_POP_BUFF
                or p.label == "shield" and C_POP_SHIELD
                or C_POP_STATE
            pcall(function() node.bgColor = bg_col end)
        else
            common.set_img_vis(node, false)
        end
    end
end

function M.render(stage, pool, vm, pet_index, idle_clock)
    local bvm = vm.battle
    if not bvm or not bvm.active then return end

    local bases = stage:GetChild("UnitBases")
    local team_front = stage:GetChild("TeamFront")
    local offer_front = stage:GetChild("OfferFront")
    local battle_front = stage:GetChild("BattleFront")

    common.set_vis(bases, true)
    common.set_vis(team_front, true)
    common.set_vis(offer_front, true)
    common.set_vis(battle_front, true)

    -- Hide shop-only food/reward bases & fronts
    for i = 1, 2 do
        common.set_img_vis(bases:GetChild("FoodFrame" .. i), false)
        common.set_img_vis(bases:GetChild("FoodPaper" .. i), false)
        common.set_vis(offer_front:GetChild("Food" .. i), false)
    end
    common.set_img_vis(bases:GetChild("RewardFrame"), false)
    common.set_img_vis(bases:GetChild("RewardPaper"), false)
    common.set_vis(offer_front:GetChild("Reward1"), false)

    local frame = bvm.frame
    local poses = frame and frame.poses or {}
    local by = common.COORDS.battle_y
    local t_idle = idle_clock or 0

    -- Apply subtle screen shake to Stage when enabled
    local shake = frame and frame.shake
    if shake and vm.settings and vm.settings.screen_shake ~= false then
        stage:SetAnchoredPosition(shake.x or 0, shake.y or 0)
    else
        stage:SetAnchoredPosition(0, 0)
    end

    pool.clear_all()

    -- 1. Render Player 5 battle units (left half, facing right)
    local p_units = bvm.board and bvm.board.player or {}
    for i = 1, 5 do
        local u = p_units[i]
        local bx = common.COORDS.battle_player_x[i]
        local pad = bases:GetChild("TeamPad" .. i)
        local card = team_front:GetChild("Team" .. i)
        if u then
            local pose = poses[u.uid] or {}
            local dx = (pose.dx or 0) * 1.25
            local dy = pose.dy or 0
            local breath = (dx == 0 and dy == 0) and (0.02 * math.sin(t_idle * 5 + i)) or 0
            pad:SetAnchoredPosition(bx + dx, by - 28)
            pad:SetSizeDelta(92, 22)
            pad.imageColor = C_SHADOW_MEADOW
            common.set_img_vis(pad, true)

            card:SetAnchoredPosition(bx + dx, by + dy)
            common.set_vis(card, true)
            card:GetChild("Hit"):SetActive(false)
            common.set_img_vis(card:GetChild("LvPill"), true)
            card:GetChild("LvPill").text = common.level_text(u.level, u.xp)
            show_stats(card, true)
            -- Mirror exact Player Team badge geometry so Left & Right are 100% symmetrical
            card:GetChild("AtkRim"):SetAnchoredPosition(-28, -44)
            card:GetChild("AtkRim"):SetSizeDelta(44, 46)
            card:GetChild("AtkFace"):SetAnchoredPosition(-28, -44)
            card:GetChild("AtkFace"):SetSizeDelta(38, 40)
            card:GetChild("AtkVal"):SetAnchoredPosition(-28, -43)
            card:GetChild("HpRim"):SetAnchoredPosition(28, -44)
            card:GetChild("HpRim"):SetSizeDelta(44, 42)
            card:GetChild("HpFace"):SetAnchoredPosition(28, -44)
            card:GetChild("HpFace"):SetSizeDelta(38, 36)
            card:GetChild("HpVal"):SetAnchoredPosition(28, -43)
            card:GetChild("AtkVal").text = tostring(u.attack or 0)
            card:GetChild("HpVal").text = tostring(u.health or 0)
            common.set_img_vis(card:GetChild("Name"), false)
            local perk_node = card:GetChild("PerkTag")
            if u.perk then
                common.set_img_vis(perk_node, true)
                perk_node.text = common.PERK_SHORT[u.perk] or u.perk_name or "装"
            else
                common.set_img_vis(perk_node, false)
            end
            pool.place("bp_" .. i, u.art_id, u.art_kind, bx, by + 10, {
                scale = 1.65,
                mirrored = false,
                dx = dx,
                dy = dy,
                scaleX = (pose.scaleX or 1) - breath * 0.6,
                scaleY = (pose.scaleY or 1) + breath,
                rotZ = pose.rotZ or 0,
                flash = pose.flashAlpha or 0,
                opacity = pose.alpha or 1,
            })
        else
            common.set_img_vis(pad, false)
            common.set_vis(card, false)
        end
    end

    -- 2. Render Enemy 5 battle units (right half, mirrored facing left via SetLocalScale(-sx, sy, 1))
    local e_units = bvm.board and bvm.board.enemy or {}
    for i = 1, 5 do
        local u = e_units[i]
        local bx = common.COORDS.battle_enemy_x[i]
        local pad = bases:GetChild("OfferFrame" .. i)
        local paper = bases:GetChild("OfferPaper" .. i)
        local card = offer_front:GetChild("Offer" .. i)
        common.set_img_vis(paper, false)
        if u then
            local pose = poses[u.uid] or {}
            local dx = (pose.dx or 0) * 1.25
            local dy = pose.dy or 0
            local breath = (dx == 0 and dy == 0) and (0.02 * math.sin(t_idle * 5 + i + 3)) or 0
            pad:SetImage(Enum.ImageSource.StaticReference, 100002)
            pad:SetAnchoredPosition(bx + dx, by - 28)
            pad:SetSizeDelta(92, 22)
            pad.imageColor = C_SHADOW_MESA
            common.set_img_vis(pad, true)

            card:SetAnchoredPosition(bx + dx, by + dy)
            common.set_vis(card, true)
            card:GetChild("Hit"):SetActive(false)
            common.set_img_vis(card:GetChild("FreezeIcon"), false)
            common.set_img_vis(card:GetChild("Name"), false)
            local tl = card:GetChild("TopLeft")
            local tr = card:GetChild("TopRight")
            tl:SetAnchoredPosition(0, 66)
            tl:SetSizeDelta(98, 34)
            pcall(function()
                tl.bgColor = C_LV_BG
                tl.fontColor = C_LV_GOLD
            end)
            common.set_img_vis(tl, true)
            tl.text = common.level_text(u.level, u.xp)
            if u.perk then
                common.set_img_vis(tr, true)
                tr.text = common.PERK_SHORT[u.perk] or u.perk_name or "装"
            else
                common.set_img_vis(tr, false)
            end
            show_stats(card, true)
            -- Mirror exact Player Team badge geometry so Left & Right are 100% symmetrical
            card:GetChild("AtkRim"):SetAnchoredPosition(-28, -44)
            card:GetChild("AtkRim"):SetSizeDelta(44, 46)
            card:GetChild("AtkFace"):SetAnchoredPosition(-28, -44)
            card:GetChild("AtkFace"):SetSizeDelta(38, 40)
            card:GetChild("AtkVal"):SetAnchoredPosition(-28, -43)
            card:GetChild("HpRim"):SetAnchoredPosition(28, -44)
            card:GetChild("HpRim"):SetSizeDelta(44, 42)
            card:GetChild("HpFace"):SetAnchoredPosition(28, -44)
            card:GetChild("HpFace"):SetSizeDelta(38, 36)
            card:GetChild("HpVal"):SetAnchoredPosition(28, -43)
            card:GetChild("AtkVal").text = tostring(u.attack or 0)
            card:GetChild("HpVal").text = tostring(u.health or 0)
            pool.place("be_" .. i, u.art_id, u.art_kind, bx, by + 10, {
                scale = 1.65,
                mirrored = true,
                dx = dx,
                dy = dy,
                scaleX = (pose.scaleX or 1) - breath * 0.6,
                scaleY = (pose.scaleY or 1) + breath,
                rotZ = pose.rotZ or 0,
                flash = pose.flashAlpha or 0,
                opacity = pose.alpha or 1,
            })
        else
            common.set_img_vis(pad, false)
            common.set_vis(card, false)
        end
    end

    -- 3. Playback bar labels, narrative banner, bottom team pills, and VFX
    battle_front:GetChild("BtnPauseLabel").text = bvm.paused and "继续" or "暂停"
    battle_front:GetChild("BtnSpeedLabel").text = tostring(bvm.speed or 1) .. "x"
    battle_front:GetChild("EventText").text = format_event_banner(bvm, pet_index)
    local h = vm.hud or {}
    battle_front:GetChild("PlayerTag").text = string.format("我方阵容 · 胜 %d · 命 %d", h.wins or 0, h.lives or 0)
    battle_front:GetChild("EnemyTag").text = "对手 · " .. tostring(bvm.opponent_label or "镜像战队")

    render_vfx(battle_front, frame)
end

return M
