-- Native shop tier and price markers, plus the handled HUD trophy shared with battle.
local common = require("turtle_ui_common")
local opt, ivis = common.opt_child, common.set_img_vis
local M = {}

function M.draw_win_cup(parent, name, x, y, visible)
    local handles, foot, bowl = opt(parent, name .. "Handles"), opt(parent, name .. "Foot"), opt(parent, name)
    if not handles or not foot or not bowl then return end
    handles:SetAnchoredPosition(x, y + 3); foot:SetAnchoredPosition(x, y - 7); bowl:SetAnchoredPosition(x, y + 9)
    if bowl.SetImage and Enum and Enum.ImageSource then bowl:SetImage(Enum.ImageSource.StaticReference, 100002) end
    bowl:SetSizeDelta(20, 26); bowl.imageColor = common.hex("#EFA312")
    ivis(handles, visible); ivis(foot, visible); ivis(bowl, visible)
end

-- The native text renderer supports solid dots and ideographic space. Each row is
-- centred in the same white square; the narrow dot artwork is distinct from level/XP.
local SHELF_DICE = {"●", "●　\n　●", "●　　\n●\n　　●", "●　●\n●　●", "●　●\n●\n●　●", "●　●\n●　●\n●　●"}

function M.price(lbl, coin_ico, cost, is_coach, die, tier, colors)
    local n = tonumber(cost)
    local is_free = n ~= nil and n <= 0
    if lbl then
        pcall(function() lbl.bgColor = is_coach and colors.price_coach or colors.price_bg; lbl.fontColor = colors.ink end)
        lbl.text = is_free and "免费" or string.format("%d ", n or 3)
        if die and n and n > 0 and n ~= 3 then lbl.text = string.format("%d币", n) end
        ivis(lbl, not die or n ~= 3)
    end
    if die then
        die:SetAnchoredPosition(-30, 54); die:SetSizeDelta(36, 36)
        die.fontSize, die.minimumFontSize, die.enableOutline = 8, 8, false
        die.bgColor, die.fontColor = colors.white, colors.ink
        die.text = SHELF_DICE[tonumber(tier)] or SHELF_DICE[1]
        ivis(die, true)
    end
    if coin_ico then ivis(coin_ico, not is_free) end
end

function M.pet_tags(card, offer, is_coach, shelf_sign, C)
    local tl, tr = card:GetChild("TopLeft"), card:GetChild("TopRight")
    tl:SetAnchoredPosition(-32, 58); tl:SetSizeDelta(36, 34)
    tr:SetAnchoredPosition(28, 58); tr:SetSizeDelta(48, 34)
    local t_txt, t_col = common.tier_badge_info(offer.tier)
    pcall(function() tl.bgColor = t_col; tl.fontColor = C.cream end)
    ivis(tl, true); tl.text = t_txt
    M.price(tr, opt(card, "CoinIcon"), offer.cost, is_coach, shelf_sign and tl, offer.tier, C)
end

return M
