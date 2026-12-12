-- Shop team positions share the same input and UID addresses as the rules.
local common = require("turtle_ui_common")
-- BEGIN SOLO SINGLE ROOT
local petpedia = require("turtle_petpedia")
-- END SOLO SINGLE ROOT
local M = {}
local white = common.hex("#FFFFFF")
local ink = "#161716"
local stone = common.hex("#CACAB3")
local plain = common.hex(common.THEME.pad_stone)
local focus = common.hex(common.THEME.pad_selected)
local lv_bg = common.hex(common.THEME.lv_dark_bg, 210)
local lv_gold = common.hex(common.THEME.lv_gold)
local opt, vis, ivis = common.opt_child, common.set_vis, common.set_img_vis
local function formal(vm)
    -- BEGIN SOLO SINGLE ROOT
    if vm and vm.hud and vm.hud.authority ~= "server" then return true end
    -- END SOLO SINGLE ROOT
    return false
end

function M.set_pad_size(pad, vm, bucket, width, height)
    if formal(vm) and bucket ~= "team" then
        -- Even the largest coach pulse leaves space between adjacent offers.
        width, height = 90 + (width - 116) * 0.55, 38 + (height - 22) * 0.65
    elseif formal(vm) then
        width, height = 88 + (width - 116) * 0.25, 50 + (height - 22) * 0.5
        if pad.imageColor == plain then
            pad.imageColor = stone
        end
    end
    pad:SetSizeDelta(width, height)
end

function M.pad_sprite(vm)
    return formal(vm) and common.ICON_ID.formation_stone or common.ICON_ID.circle
end

local aim_ticks = {{"West", -36, 0}, {"East", 36, 0}, {"North", 0, 36}, {"South", 0, -36}}
function M.place_food_lock_ticks(bf, x, y)
    for _, tick in ipairs(aim_ticks) do
        local mark = opt(bf, "AimTick" .. tick[1])
        if mark then
            if x then mark:SetAnchoredPosition(x + tick[2], y + tick[3]) end
            ivis(mark, x ~= nil)
        end
    end
end

function M.arrow(card, available, focused)
    local icon = common.opt_child(card, "PerkIcon")
    if not icon then return end
    if available then
        icon:SetImage(Enum.ImageSource.StaticReference, 100110)
        local size = focused and 52 or 45
        icon:SetAnchoredPosition(0, focused and 116 or 130)
        icon:SetSizeDelta(size, size)
        icon:SetLocalScale(1, -1, 1)
        icon.imageColor = focused and focus or white
    end
    common.set_img_vis(icon, available)
end

function M.drag_arrow(stage, shop, drag, i, candidate, mapped, rejected, is_server)
    local item = shop.team_slots[i]
    if is_server or not item or not item.empty then return end
    M.arrow(stage:GetChild("TeamFront"):GetChild("Team" .. i),
        drag.kind ~= "food" and candidate ~= nil and not rejected and mapped == i,
        drag.target_kind == "team" and drag.target_idx == i)
end

function M.keep_drag_selection(slot, drag, index)
    return slot and slot.selected and (drag.kind ~= "team" or drag.index ~= index)
end

function M.restore_arrow(stage, vm, i)
    local item = vm.shop.team_slots[i]
    if formal(vm) and item and item.empty then
        M.arrow(stage:GetChild("TeamFront"):GetChild("Team" .. i), item.click_target == true)
    end
end

-- All thirteen portrait slots can be occupied by five allies, seven offers and a reward.
-- The aiming marks are idle throughout an animal drag. Trace its own outer shapes there
-- while both detailed colour portraits occupy the dedicated card slots.
local function source_outline(layers)
    local outline, first = {}, layers[1]
    for _, part in ipairs(layers) do
        if part[6] == first[6] and part[7] == first[7] and part[8] == first[8] then
            outline[#outline + 1] = part
        end
    end
    table.sort(outline, function(a, b) return a[4] * a[5] > b[4] * b[5] end)
    return outline
end

local function draw_shadow_parts(parent, roles, outline, first, drag, scale)
    for i, role in ipairs(roles) do
        local node, part = opt(parent, role), outline[first + i]
        if node and part then
            node:SetImage(Enum.ImageSource.StaticReference, part[1])
            node:SetAnchoredPosition(drag.base_x + part[2] * scale, drag.base_y + part[3] * scale)
            node:SetSizeDelta(part[4] * scale, part[5] * scale)
            node:SetLocalRotation(part[14] or 0, part[15] or 0, part[9] or 0)
            node:SetLocalScale(part[11] or 1, part[12] or 1, 1)
            node.imageColor = common.hex(ink)
        end
        ivis(node, part ~= nil)
    end
end

local function paint_source_outline(stage, pool, drag, item, scale)
    local parts = pool.lookup(item.art_id, item.art_kind)
    drag.outline = drag.outline or source_outline(parts)
    common.set_battle_front_mode(stage, "shop_aim")
    local marks = stage:GetChild("BattleFront")
    local unit = scale * 44 / (parts.canvas or 44)
    draw_shadow_parts(marks, common.AIM_RETICLE_NAMES, drag.outline, 0, drag, unit)
    draw_shadow_parts(marks, common.AIM_DOT_NAMES, drag.outline, #common.AIM_RETICLE_NAMES, drag, unit)
end

local function free_animal_slot(pool)
    if not pool.get_key("reward_1") then return true end
    for i = 1, 5 do
        if not pool.get_key("team_" .. i) or not pool.get_key("pet_" .. i) then return true end
    end
    return false
end

local function lift_related(stage, pool, drag, item, scale)
    local shadow = "drag_source_shadow"
    if drag.kind ~= "team" then
        if not drag.outline and not pool.get_key(shadow) and free_animal_slot(pool) then
            pool.place(shadow, item.art_id, item.art_kind, drag.base_x, drag.base_y, {scale = scale})
        end
        if pool.get_key(shadow) then
            pool.pose(shadow, {silhouette = true, flash = 1, flashColor = ink})
        else
            paint_source_outline(stage, pool, drag, item, scale)
        end
    end
    pool.pose(drag.tag, {dx = drag.x - drag.base_x, dy = drag.y + 14 - drag.base_y,
        scaleX = 1.12, scaleY = 1.12, flash = 0, opacity = 1, visible = true})
    return true
end

local function has_lift_portrait(pool, item)
    return pool and pool.render_subject and pool.pose and item and not item.empty
end

function M.lift(stage, pool, drag, item, is_server, related)
    if is_server or drag.kind == "food" then return end
    if not has_lift_portrait(pool, item) then return end
    if not drag.tag or drag.x == nil or drag.y == nil then return end
    local holder = common.opt_child(common.get_overlay_stage(stage), "ShopDetail")
    if not holder then return end
    local scale = drag.kind == "team" and 2.28 or 2.18
    if related then return lift_related(stage, pool, drag, item, scale) end
    if drag.kind == "team" then
        pool.pose(drag.tag, {visible = false})
    else
        pool.pose(drag.tag, {silhouette = true, flash = 1, flashColor = ink})
    end
    pool.render_subject(holder, item.art_id, item.art_kind, {x = drag.x, y = drag.y + 14, scale = scale * 1.12})
    return true
end

-- BEGIN SOLO SINGLE ROOT
local COMPENDIUM_FOOD_SCALE = 1.35
function M.render_catalog_foods(stage, pool, foods, x, y, preview_holder)
    for i = 1, math.min(2, #foods) do
        local entry = foods[i].entry
        pool.place("codex_card:" .. petpedia.compendiumEntryId(entry), entry.art_id, entry.art_kind,
            x[i], y, {scale = COMPENDIUM_FOOD_SCALE, strict = true})
    end
    local third, fourth = foods[3], foods[4]
    -- With the catalog open, shop and battle tooltip portraits are unused.
    if third then
        assert(preview_holder, "catalog food row requires TooltipPreview holder")
        local function layers(item)
            local entry = item.entry
            return assert(pool.lookup(entry.art_id, entry.art_kind), "missing catalog portrait: " .. entry.id)
        end
        pool.render_preview_strip(layers(third), fourth and layers(fourth), x[3], x[4], y, COMPENDIUM_FOOD_SCALE)
    end
    local fifth = foods[5] and foods[5].entry
    local subject = fifth and assert(opt(common.get_overlay_stage(stage), "ShopDetail"), "catalog food row requires ShopDetail")
    pool.render_subject(subject, fifth and fifth.art_id, fifth and fifth.art_kind,
        {x = x[5], y = y, scale = COMPENDIUM_FOOD_SCALE})
end
-- END SOLO SINGLE ROOT

local function render_perk(card, perk, pool)
    local icon = opt(card, "PerkIcon")
    if not icon then return end
    local id = common.perk_badge(perk, pool)
    if id then
        icon:SetImage(Enum.ImageSource.StaticReference, id)
        icon:SetAnchoredPosition(-38, 32)
        icon:SetSizeDelta(26, 26)
        icon.imageColor = white
        pcall(icon.SetLocalScale, icon, 1, 1, 1)
    end
    ivis(icon, id ~= nil)
end

-- The smaller white Lv and larger gold digit sit above a 2- or 3-part experience gauge.
local level_faces = {}
for level = 1, 3 do
    local count = level == 1 and 2 or 3
    level_faces[level] = {}
    for progress = 0, count do
        local sections = {}
        for i = 1, count do
            local colour = i <= progress and "#FFBE42" or "#A66212"
            sections[i] = "<color=" .. colour .. ">▀</color>"
        end
        level_faces[level][progress] = string.format(
            '<b><size=14>Lv</size><size=23><color=#FFC347>%d</color></size>\n<size=%d>%s</size></b>',
            level, count == 2 and 15 or 11, table.concat(sections, " "))
    end
end

function M.draw_level(node, unit, vm, y, width, height, bg, fg)
    local level, xp = unit.level or 1, unit.xp or 0
    if formal(vm) then
        local progress = level == 3 and 3 or (level == 2 and xp - 2 or xp)
        node:SetAnchoredPosition(-26, y + 8)
        node:SetSizeDelta(60, 62)
        node.bgColor, node.fontColor = common.rgba(0, 0, 0, 0), white
        node.enableOutline, node.outlineColor = true, common.hex("#171410")
        node.fontSize, node.minimumFontSize = 16, 16
        node.text = level_faces[level][math.max(0, math.min(level == 1 and 2 or 3, progress))]
    else
        node:SetAnchoredPosition(0, y)
        node:SetSizeDelta(width, height)
        if bg then node.bgColor, node.fontColor = bg, fg end
        node.text = common.level_text(level, xp)
    end
    ivis(node, true)
end

function M.render_team_badges(card, slot, vm, badges, pool)
    local occupied = slot ~= nil and not slot.empty
    local lv = card:GetChild("LvPill")
    badges(card, occupied)
    render_perk(card, occupied and slot.perk, pool)
    if occupied then
        M.draw_level(lv, slot, vm, 62, 104, 40, lv_bg, lv_gold)
        common.set_stat_val(card:GetChild("AtkVal"), slot.attack or 1)
        common.set_stat_val(card:GetChild("HpVal"), slot.health or 1)
    else
        ivis(lv, false)
    end
end

function M.render_drag_badges(stage, vm, drag, badges, restore, pool)
    if not drag or drag.kind ~= "team" then return end
    local card = stage:GetChild("TeamFront"):GetChild("Team" .. drag.index)
    M.render_team_badges(card, restore and vm.shop.team_slots[drag.index] or nil, vm, badges, pool)
end

function M.render_team(bases, team_front, pool, vm, food_offset, overlay_open, pad_style, badges)
    local shop_vm = vm.shop
    local ty = common.COORDS.shop_team_y
    for i = 1, 5 do
        local x, slot_vm = common.COORDS.shop_team_x[i], shop_vm.team_slots[i]
        local pad, card = bases:GetChild("TeamPad" .. i), team_front:GetChild("Team" .. i)
        -- Restore the shop stone after other pages reuse the team underlays.
        if pad and pad.SetImage and Enum and Enum.ImageSource then
            pad:SetImage(Enum.ImageSource.StaticReference, M.pad_sprite(vm))
        end
        local pad_col, pad_w, pad_h = pad_style(vm, shop_vm, "team", i, food_offset, 0)
        pad.imageColor = pad_col
        pad:SetAnchoredPosition(x, ty - 22)
        M.set_pad_size(pad, vm, "team", pad_w, pad_h)
        ivis(pad, true)
        card:SetAnchoredPosition(x, ty); vis(card, true); card:GetChild("Hit"):SetActive(true)
        M.render_team_badges(card, slot_vm, vm, badges, pool)
        if slot_vm and not slot_vm.empty then
            pool.place("team_" .. i, slot_vm.art_id, slot_vm.art_kind, x, ty + 8, {scale = 2.28, mirrored = false})
        elseif formal(vm) then
            M.arrow(card, not overlay_open and slot_vm and slot_vm.click_target == true)
        end
    end
end

return M
