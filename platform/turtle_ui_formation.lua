-- Shop team positions share the same input and UID addresses as the rules.
local common = require("turtle_ui_common")
local M = {}
local white = common.hex("#FFFFFF")
local ink = "#161716"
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
    if bucket == "team" and formal(vm) then height = height + 34 end
    pad:SetSizeDelta(width, height)
end

function M.arrow(card, available)
    local icon = common.opt_child(card, "PerkIcon")
    if not icon then return end
    if available then
        icon:SetImage(Enum.ImageSource.StaticReference, 100110)
        icon:SetAnchoredPosition(0, 99)
        icon:SetSizeDelta(45, 45)
        icon:SetLocalScale(1, -1, 1)
        icon.imageColor = white
    end
    common.set_img_vis(icon, available)
end

function M.drag_arrow(stage, shop, drag, i, candidate, mapped, rejected, is_server)
    local item = shop.team_slots[i]
    if is_server or not item or not item.empty then return end
    M.arrow(stage:GetChild("TeamFront"):GetChild("Team" .. i),
        drag.kind ~= "food" and candidate ~= nil and not rejected and mapped == i)
end

function M.restore_arrow(stage, vm, i)
    local item = vm.shop.team_slots[i]
    if formal(vm) and item and item.empty then
        M.arrow(stage:GetChild("TeamFront"):GetChild("Team" .. i), item.click_target == true)
    end
end

function M.lift(stage, pool, drag, item, is_server)
    if is_server or drag.kind == "food" then return end
    if not pool or not pool.render_subject or not pool.pose or not item or item.empty then return end
    if not drag.tag or drag.x == nil or drag.y == nil then return end
    local holder = common.opt_child(common.get_overlay_stage(stage), "ShopDetail")
    if not holder then return end
    local scale = drag.kind == "team" and 2.28 or 2.18
    -- The source stays beneath the badges. The lifted animal follows the cursor above them.
    pool.pose(drag.tag, {silhouette = true, flash = 1, flashColor = ink})
    pool.render_subject(holder, item.art_id, item.art_kind, {x = drag.x, y = drag.y + 14, scale = scale * 1.12})
    return true
end

local function render_perk(card, perk)
    local icon = opt(card, "PerkIcon")
    if not icon then return end
    local id = common.PERK_ICON_ID[perk]
    if id then
        icon:SetImage(Enum.ImageSource.StaticReference, id)
        icon:SetAnchoredPosition(-38, 32)
        icon:SetSizeDelta(26, 26)
        icon.imageColor = white
        pcall(icon.SetLocalScale, icon, 1, 1, 1)
    end
    ivis(icon, id ~= nil)
end

function M.render_team(bases, team_front, pool, vm, food_offset, overlay_open, pad_style, badges)
    local shop_vm = vm.shop
    local ty = common.COORDS.shop_team_y
    for i = 1, 5 do
        local x, slot_vm = common.COORDS.shop_team_x[i], shop_vm.team_slots[i]
        local pad, card = bases:GetChild("TeamPad" .. i), team_front:GetChild("Team" .. i)
        -- Restore the shop stone after other pages reuse the team underlays.
        if pad and pad.SetImage and Enum and Enum.ImageSource then
            local sprite = common.ICON_ID.circle
            if formal(vm) then sprite = common.ICON_ID.formation_stone end
            pad:SetImage(Enum.ImageSource.StaticReference, sprite)
        end
        local pad_col, pad_w, pad_h = pad_style(vm, shop_vm, "team", i, food_offset, 0)
        pad:SetAnchoredPosition(x, ty - 22); M.set_pad_size(pad, vm, "team", pad_w, pad_h); ivis(pad, true)
        pad.imageColor = pad_col
        card:SetAnchoredPosition(x, ty); vis(card, true); card:GetChild("Hit"):SetActive(true)
        if slot_vm and not slot_vm.empty then
            local lv = card:GetChild("LvPill")
            lv:SetAnchoredPosition(0, 62); lv:SetSizeDelta(104, 40)
            pcall(function() lv.bgColor = lv_bg; lv.fontColor = lv_gold end)
            ivis(lv, true)
            lv.text = common.level_text(slot_vm.level, slot_vm.xp)
            badges(card, true)
            common.set_stat_val(card:GetChild("AtkVal"), slot_vm.attack or 1)
            common.set_stat_val(card:GetChild("HpVal"), slot_vm.health or 1)
            render_perk(card, slot_vm.perk)
            pool.place("team_" .. i, slot_vm.art_id, slot_vm.art_kind, x, ty + 8, {scale = 2.28, mirrored = false})
        else
            ivis(card:GetChild("LvPill"), false)
            ivis(opt(card, "PerkIcon"), false)
            badges(card, false)
            if formal(vm) then
                M.arrow(card, not overlay_open and slot_vm and slot_vm.click_target == true)
            end
        end
    end
end

return M
